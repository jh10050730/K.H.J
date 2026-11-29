// K.H.J 기숙사 건조기 모니터
// 전류(SCT-013-030) + 진동(ADXL345)으로 사용 상태를 판정하고 백엔드에 PATCH로 보고한다.
// 설정: idf.py menuconfig → "K.H.J Dryer Monitor"

#include <stdbool.h>
#include <stdio.h>

#include "adxl345.h"
#include "current_sensor.h"
#include "dryer_state.h"
#include "esp_log.h"
#include "esp_timer.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "nvs_flash.h"
#include "reporter.h"
#include "sdkconfig.h"
#include "wifi.h"

static const char *TAG = "DRYER";

#define VIBRATION_SAMPLES 100   // 10 ms 간격 → 약 1초
#define VIBRATION_PERIOD_MS 10
#define LOOP_PERIOD_MS 2000     // 측정 한 번(진동 1초 + 전류 0.2초) 주기

static int64_t now_ms(void)
{
    return esp_timer_get_time() / 1000;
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
} vibration_t;

static vibration_t measure_vibration(void)
{
    static float samples[VIBRATION_SAMPLES][3];
    vibration_t v = {0};
    for (int i = 0; i < VIBRATION_SAMPLES; i++) {
        if (adxl345_read_g(samples[i]) != ESP_OK) {
            return v;  // ok = false
        }
        vTaskDelay(pdMS_TO_TICKS(VIBRATION_PERIOD_MS));
    }
    for (int k = 0; k < 3; k++) {
        v.before[k] = samples[0][k];
        v.after[k] = samples[VIBRATION_SAMPLES - 1][k];
    }
    v.mg = dryer_vibration_mg((const float (*)[3])samples, VIBRATION_SAMPLES);
    v.ok = true;
    return v;
}

void app_main(void)
{
    init_nvs();

    bool network_ready = CONFIG_KHJ_WIFI_SSID[0] && CONFIG_KHJ_DEVICE_KEY[0];
    if (!network_ready) {
        ESP_LOGE(TAG, "menuconfig에서 Wi-Fi SSID와 Device key를 설정해야 서버로 보냅니다. 지금은 측정만 합니다.");
    } else {
        wifi_start(CONFIG_KHJ_WIFI_SSID, CONFIG_KHJ_WIFI_PASSWORD);
    }

    ESP_ERROR_CHECK(current_sensor_init(CONFIG_KHJ_CURRENT_ADC_CHANNEL));
    if (adxl345_init(CONFIG_KHJ_I2C_SDA_GPIO, CONFIG_KHJ_I2C_SCL_GPIO) != ESP_OK) {
        ESP_LOGE(TAG, "ADXL345를 찾지 못했습니다. 배선(SDA %d, SCL %d)을 확인하세요.",
                 CONFIG_KHJ_I2C_SDA_GPIO, CONFIG_KHJ_I2C_SCL_GPIO);
    }

    dryer_tracker_t tracker;
    dryer_tracker_init(&tracker, CONFIG_KHJ_START_CONFIRM_SEC * 1000U,
                       CONFIG_KHJ_PAUSE_GRACE_SEC * 1000U, CONFIG_KHJ_STOP_CONFIRM_SEC * 1000U);

    int64_t last_sent_ms = 0;
    int last_sent_state = -1;
    char json[384];

    while (1) {
        int64_t started = now_ms();

        vibration_t vib = measure_vibration();
        if (!vib.ok) {
            // 센서가 빠졌거나 처음에 못 찾았으면 다음 측정 전에 다시 연결해 본다.
            adxl345_init(CONFIG_KHJ_I2C_SDA_GPIO, CONFIG_KHJ_I2C_SCL_GPIO);
        }
        double amps = 0.0;
        bool current_ok = current_sensor_read_amps(&amps) == ESP_OK;

        bool current_on = current_ok && amps * 1000.0 >= CONFIG_KHJ_CURRENT_THRESHOLD_MA;
        bool vibration_on = vib.ok && vib.mg >= CONFIG_KHJ_VIBRATION_THRESHOLD_MG;
        const char *sensor_error = !vib.ok ? "가속도 센서(ADXL345) 응답 없음"
                                   : !current_ok ? "전류 센서 ADC 읽기 실패" : NULL;

        dryer_state_t state = dryer_tracker_update(&tracker, current_on, vibration_on,
                                                   sensor_error == NULL, started);
        ESP_LOGI(TAG, "전류 %.3f A(%s) | 진동 %.1f mg(%s) | 상태 %s%s", amps, current_on ? "감지" : "-",
                 vib.mg, vibration_on ? "감지" : "-", dryer_state_name(state), tracker.pending ? " (확인 중)" : "");

        bool changed = (int)state != last_sent_state;
        bool heartbeat_due = started - last_sent_ms >= CONFIG_KHJ_REPORT_INTERVAL_SEC * 1000LL;
        if (network_ready && !tracker.pending && (changed || heartbeat_due) && wifi_is_connected()) {
            dryer_report_t report = {
                .state = state,
                .current_on = current_on,
                .vibration_on = vibration_on,
                .v_before = {vib.before[0], vib.before[1], vib.before[2]},
                .v_after = {vib.after[0], vib.after[1], vib.after[2]},
                .current_a = amps,
                .sensor_error = sensor_error,
            };
            int status = 0;
            if (dryer_build_report_json(json, sizeof(json), &report) > 0
                && reporter_send(CONFIG_KHJ_SERVER_URL, CONFIG_KHJ_DEVICE_ID, CONFIG_KHJ_DEVICE_KEY,
                                 json, &status) == ESP_OK
                && status == 200) {
                last_sent_ms = started;
                last_sent_state = (int)state;
            }
            // 실패하면 last_sent를 바꾸지 않으므로 다음 측정에서 다시 보낸다.
        }

        int64_t elapsed = now_ms() - started;
        if (elapsed < LOOP_PERIOD_MS) {
            vTaskDelay(pdMS_TO_TICKS(LOOP_PERIOD_MS - elapsed));
        }
    }
}
