// K.H.J 기숙사 건조기 모니터
// 전류(SCT-013-030) + 진동(MPU6050 또는 ADXL345)으로 사용 상태를 판정하고 백엔드에 PATCH로 보고한다.
// 설정: idf.py menuconfig → "K.H.J Dryer Monitor"

#include <stdbool.h>
#include <stdio.h>
#include <time.h>

#include "accel.h"
#include "current_sensor.h"
#include "demo_io.h"
#include "dryer_state.h"
#include "esp_log.h"
#include "esp_netif_sntp.h"
#include "esp_timer.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "nvs_flash.h"
#include "report_queue.h"
#include "reporter.h"
#include "sdkconfig.h"
#include "wifi.h"

static const char *TAG = "DRYER";

#define VIBRATION_SAMPLES 50    // 10 ms 간격 → 약 0.5초
#define VIBRATION_PERIOD_MS 10
#define LOOP_PERIOD_MS 1000     // 측정 한 번(진동 0.5초 + 전류 0.2초) 주기
#define MAX_SENDS_PER_LOOP 8    // 밀린 보고를 한 번에 보내는 최대 개수
// SCT-013-030(30A/1V)을 3.3V ADC로 읽으면 약 35A가 측정 한계다. 그보다 크면 배선 이상으로 본다.
#define CURRENT_MAX_A 35.0

#ifdef CONFIG_KHJ_CURRENT_SENSOR_ENABLED
#define CURRENT_SENSOR_ENABLED true
#else
#define CURRENT_SENSOR_ENABLED false  // 진동만으로 판정 (전류 센서 배선이 불안정할 때 시연용)
#endif
#define CLOCK_VALID_AFTER 1735689600  // 2025-01-01. 이보다 이르면 아직 시각 동기화 전이다.

static report_queue_t s_queue;

static demo_led_t led_for(dryer_state_t state)
{
    switch (state) {
    case DRYER_USED: return DEMO_LED_ON;
    case DRYER_PAUSED: return DEMO_LED_SLOW;
    case DRYER_ERROR: return DEMO_LED_FAST;
    case DRYER_NOT_USED:
    default: return DEMO_LED_OFF;
    }
}

static const char *manual_name(dryer_manual_t manual)
{
    switch (manual) {
    case DRYER_MANUAL_RUN: return " [버튼: 시작]";
    case DRYER_MANUAL_STOP: return " [버튼: 정지]";
    case DRYER_MANUAL_NONE:
    default: return "";
    }
}

static int64_t now_ms(void)
{
    return esp_timer_get_time() / 1000;
}

static int64_t utc_now_or_zero(void)
{
    time_t now = time(NULL);
    return now >= CLOCK_VALID_AFTER ? (int64_t)now : 0;
}

static void init_nvs(void)
{
    esp_err_t err = nvs_flash_init();
    if (err == ESP_ERR_NVS_NO_FREE_PAGES || err == ESP_ERR_NVS_NEW_VERSION_FOUND) {
        ESP_ERROR_CHECK(nvs_flash_erase());
        err = nvs_flash_init();
    }
    ESP_ERROR_CHECK(err);
}

typedef struct {
    bool ok;
    float before[3];
    float after[3];
    double mg;
    size_t outliers;
} vibration_t;

static vibration_t measure_vibration(void)
{
    static float samples[VIBRATION_SAMPLES][3];
    vibration_t v = {0};
    for (int i = 0; i < VIBRATION_SAMPLES; i++) {
        if (accel_read_g(samples[i]) != ESP_OK) {
            return v;  // ok = false
        }
        vTaskDelay(pdMS_TO_TICKS(VIBRATION_PERIOD_MS));
    }
    for (int k = 0; k < 3; k++) {
        v.before[k] = samples[0][k];
        v.after[k] = samples[VIBRATION_SAMPLES - 1][k];
    }
    v.mg = dryer_vibration_mg((const float (*)[3])samples, VIBRATION_SAMPLES, &v.outliers);
    v.ok = true;
    return v;
}

// 대기열의 보고를 오래된 것부터 보낸다. 서버가 받은 것만 대기열에서 뺀다.
static void flush_queue(int64_t *last_sent_ms, int64_t loop_started_ms)
{
    static char json[448];
    for (int i = 0; i < MAX_SENDS_PER_LOOP; i++) {
        const dryer_report_t *report = report_queue_peek(&s_queue);
        if (report == NULL) {
            return;
        }
        if (dryer_build_report_json(json, sizeof(json), report) < 0) {
            ESP_LOGE(TAG, "보고 JSON을 만들 수 없어 버립니다 (상태 %s)", dryer_state_name(report->state));
            report_queue_pop(&s_queue);
            continue;
        }
        int status = 0;
        if (reporter_send(CONFIG_KHJ_SERVER_URL, CONFIG_KHJ_DEVICE_ID, CONFIG_KHJ_DEVICE_KEY,
                          json, &status) != ESP_OK) {
            return;  // 네트워크 오류: 보관해 두고 다음 측정에서 다시 보낸다.
        }
        if (status == 200) {
            ESP_LOGI(TAG, "서버에 보냄: %s (HTTP 200)", dryer_state_name(report->state));
            report_queue_pop(&s_queue);
            *last_sent_ms = loop_started_ms;
        } else if (status == 400 || status == 422) {
            report_queue_pop(&s_queue);  // 서버가 내용을 거부: 다시 보내도 같은 결과다.
        } else {
            return;  // 401(키)·404(등록)·5xx: 설정이나 서버를 고친 뒤 다시 보낼 수 있게 보관한다.
        }
    }
}

void app_main(void)
{
    init_nvs();
    report_queue_init(&s_queue);

    bool network_ready = CONFIG_KHJ_WIFI_SSID[0] && CONFIG_KHJ_DEVICE_KEY[0];
    if (!network_ready) {
        ESP_LOGE(TAG, "menuconfig에서 Wi-Fi SSID와 Device key를 설정해야 서버로 보냅니다. 지금은 측정만 합니다.");
    } else {
        static const char *const ssids[] = {CONFIG_KHJ_WIFI_SSID, CONFIG_KHJ_WIFI_SSID2, CONFIG_KHJ_WIFI_SSID3,
                                            CONFIG_KHJ_WIFI_SSID4};
        static const char *const passwords[] = {CONFIG_KHJ_WIFI_PASSWORD, CONFIG_KHJ_WIFI_PASSWORD2,
                                                CONFIG_KHJ_WIFI_PASSWORD3, CONFIG_KHJ_WIFI_PASSWORD4};
        wifi_start(ssids, passwords, 4);
        // 측정 시각(measured_at)을 붙이기 위한 시각 동기화. 실패해도 보고는 계속한다(서버 수신 시각 사용).
        esp_sntp_config_t sntp_config = ESP_NETIF_SNTP_DEFAULT_CONFIG(CONFIG_KHJ_NTP_SERVER);
        if (esp_netif_sntp_init(&sntp_config) != ESP_OK) {
            ESP_LOGW(TAG, "SNTP를 시작하지 못했습니다. 측정 시각 없이 보고합니다.");
        }
    }

    demo_io_init(CONFIG_KHJ_DEMO_BUTTON_GPIO, CONFIG_KHJ_STATUS_LED_GPIO);
    if (CURRENT_SENSOR_ENABLED) {
        ESP_ERROR_CHECK(current_sensor_init(CONFIG_KHJ_CURRENT_ADC_CHANNEL));
    } else {
        ESP_LOGW(TAG, "전류 센서를 쓰지 않습니다: 진동만으로 사용 여부를 판정합니다.");
    }
    if (accel_init(CONFIG_KHJ_I2C_SDA_GPIO, CONFIG_KHJ_I2C_SCL_GPIO) != ESP_OK) {
        ESP_LOGE(TAG, "가속도 센서(MPU6050/ADXL345)를 찾지 못했습니다. 배선(SDA %d, SCL %d)을 확인하세요.",
                 CONFIG_KHJ_I2C_SDA_GPIO, CONFIG_KHJ_I2C_SCL_GPIO);
    }

    dryer_tracker_t tracker;
    dryer_tracker_init(&tracker, CONFIG_KHJ_START_CONFIRM_SEC * 1000U, CONFIG_KHJ_PAUSE_GRACE_SEC * 1000U,
                       CONFIG_KHJ_STOP_CONFIRM_SEC * 1000U, CONFIG_KHJ_SENSOR_RETRY_COUNT);

    int64_t last_sent_ms = 0;
    int last_queued_state = -1;
    uint32_t reported_drops = 0;
    bool clock_logged = false;
    dryer_manual_t manual = DRYER_MANUAL_NONE;     // 시연 버튼으로 덮어쓴 상태
    dryer_state_t shown = DRYER_NOT_USED;          // 마지막으로 보고(판정)한 상태
    demo_button_event_t woke_by = DEMO_BUTTON_NONE;  // 대기 중에 눌린 버튼

    while (1) {
        int64_t started = now_ms();

        vibration_t vib = measure_vibration();
        if (!vib.ok) {
            // 센서가 빠졌거나 처음에 못 찾았으면 다음 측정 전에 다시 초기화해 본다.
            accel_init(CONFIG_KHJ_I2C_SDA_GPIO, CONFIG_KHJ_I2C_SCL_GPIO);
        }
        bool vibration_on = vib.ok && vib.mg >= CONFIG_KHJ_VIBRATION_THRESHOLD_MG;
        double amps = 0.0;
        bool current_read = true;
        bool current_ok = true;
        bool current_on = vibration_on;  // 전류 센서를 쓰지 않으면 진동만으로 판정한다
        if (CURRENT_SENSOR_ENABLED) {
            current_read = current_sensor_read_amps(&amps) == ESP_OK;
            current_ok = current_read && dryer_current_valid(amps, CURRENT_MAX_A);
            current_on = current_ok && amps * 1000.0 >= CONFIG_KHJ_CURRENT_THRESHOLD_MA;
        }
        const char *sensor_error = !vib.ok ? "가속도 센서(MPU6050/ADXL345) 응답 없음"
                                   : !current_read ? "전류 센서 ADC 읽기 실패"
                                   : !current_ok ? "전류값이 측정 범위를 벗어남 (배선 확인)" : NULL;

        dryer_state_t sensor_state = dryer_tracker_update(&tracker, current_on, vibration_on,
                                                          sensor_error == NULL, started);

        // 시연 버튼: 짧게 누르면 가동 중이면 정지, 멈춰 있으면 시작. 2초 누르면 센서 판정으로 돌아간다.
        demo_button_event_t event = woke_by != DEMO_BUTTON_NONE ? woke_by : demo_button_take(0);
        woke_by = DEMO_BUTTON_NONE;
        while (event != DEMO_BUTTON_NONE) {
            if (event == DEMO_BUTTON_SHORT) {
                manual = dryer_manual_press(shown);
                shown = manual == DRYER_MANUAL_RUN ? DRYER_USED : DRYER_NOT_USED;
                ESP_LOGI(TAG, "버튼: %s", manual == DRYER_MANUAL_RUN ? "작동 시작" : "작동 정지");
            } else {
                manual = DRYER_MANUAL_NONE;
                shown = sensor_state;
                ESP_LOGI(TAG, "버튼(길게): 센서 판정으로 돌아갑니다.");
            }
            event = demo_button_take(0);
        }
        dryer_state_t state = dryer_manual_apply(&manual, sensor_state);
        shown = state;
        demo_led_set(led_for(state));

        char current_text[32];
        if (CURRENT_SENSOR_ENABLED) {
            snprintf(current_text, sizeof(current_text), "%.3f A(%s)", amps, current_on ? "감지" : "-");
        } else {
            snprintf(current_text, sizeof(current_text), "꺼짐");
        }
        ESP_LOGI(TAG, "전류 %s | 진동 %.1f mg(%s%s) | 상태 %s%s%s", current_text,
                 vib.mg, vibration_on ? "감지" : "-", vib.outliers ? ", 튐 값 제외" : "",
                 dryer_state_name(state), manual_name(manual),
                 tracker.pending ? (tracker.fail_count ? " (센서 재시도 중)" : " (확인 중)") : "");
        if (sensor_error && tracker.pending && manual == DRYER_MANUAL_NONE) {
            ESP_LOGW(TAG, "%s: 재시도 %u/%u", sensor_error, (unsigned)tracker.fail_count,
                     (unsigned)tracker.fail_limit);
        }

        int64_t measured_at = utc_now_or_zero();
        if (measured_at && !clock_logged) {
            ESP_LOGI(TAG, "시각 동기화 완료: 보고에 측정 시각을 붙입니다.");
            clock_logged = true;
        }

        // 센서가 바뀌는 중(확인 시간)이면 보고를 미룬다. 버튼으로 정한 상태는 바로 보고한다.
        if (!tracker.pending || manual != DRYER_MANUAL_NONE) {
            dryer_report_t report = {
                .state = state,
                .current_on = current_on,
                .vibration_on = vibration_on,
                .v_before = {vib.before[0], vib.before[1], vib.before[2]},
                .v_after = {vib.after[0], vib.after[1], vib.after[2]},
                .current_a = current_ok ? amps : 0.0,
                .sensor_error = state == DRYER_ERROR ? sensor_error : NULL,
                .measured_at = measured_at,
            };
            bool heartbeat_due = started - last_sent_ms >= CONFIG_KHJ_REPORT_INTERVAL_SEC * 1000LL;
            if ((int)state != last_queued_state) {
                // 상태 변경은 대기열에 넣어 유실되지 않게 한다. 측정 시각을 모르면 최신 상태 하나만 둔다.
                report_queue_push(&s_queue, &report, measured_at == 0);
                last_queued_state = (int)state;
            } else if (heartbeat_due && report_queue_count(&s_queue) == 0) {
                report_queue_push(&s_queue, &report, false);  // 상태 유지 보고(서버 온라인 판정용)
            }
        }
        if (s_queue.dropped != reported_drops) {
            ESP_LOGW(TAG, "대기열이 가득 차 오래된 보고 %u건을 버렸습니다.", (unsigned)(s_queue.dropped - reported_drops));
            reported_drops = s_queue.dropped;
        }

        if (network_ready && wifi_is_connected()) {
            flush_queue(&last_sent_ms, started);
        }

        // 다음 측정까지 기다리되, 버튼을 누르면 바로 다음 측정으로 넘어간다.
        int64_t elapsed = now_ms() - started;
        if (elapsed < LOOP_PERIOD_MS) {
            woke_by = demo_button_take((uint32_t)(LOOP_PERIOD_MS - elapsed));
        }
    }
}
