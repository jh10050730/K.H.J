// 시연용 버튼과 상태 LED. 버튼은 20ms마다 읽어 떨림을 거르고, 짧게/길게 누름을 대기열로 넘긴다.
#include "demo_io.h"

#include <stdbool.h>

#include "driver/gpio.h"
#include "esp_log.h"
#include "freertos/FreeRTOS.h"
#include "freertos/queue.h"
#include "freertos/task.h"

static const char *TAG = "DEMO_IO";

#define POLL_MS 20
#define DEBOUNCE_MS 60
#define LONG_PRESS_MS 2000

static QueueHandle_t s_events;
static int s_button_gpio = -1;
static int s_led_gpio = -1;
static volatile demo_led_t s_led_mode = DEMO_LED_OFF;

static void send_event(demo_button_event_t event)
{
    if (xQueueSend(s_events, &event, 0) != pdTRUE) {
        ESP_LOGW(TAG, "버튼 입력이 밀려 하나를 버렸습니다.");
    }
}

static void button_task(void *arg)
{
    (void)arg;
    bool last_raw = false;
    bool pressed = false;
    bool long_sent = false;
    uint32_t stable_ms = 0;
    uint32_t held_ms = 0;
    for (;;) {
        bool raw = gpio_get_level(s_button_gpio) == 0;  // 누르면 GND(0)
        if (raw != last_raw) {
            last_raw = raw;
            stable_ms = 0;
        } else if (stable_ms < DEBOUNCE_MS) {
            stable_ms += POLL_MS;
        }
        if (stable_ms >= DEBOUNCE_MS) {
            if (raw && !pressed) {
                pressed = true;
                long_sent = false;
                held_ms = 0;
            } else if (raw) {
                held_ms += POLL_MS;
                if (!long_sent && held_ms >= LONG_PRESS_MS) {
                    send_event(DEMO_BUTTON_LONG);
                    long_sent = true;
                }
            } else if (pressed) {
                pressed = false;
                if (!long_sent) {
                    send_event(DEMO_BUTTON_SHORT);
                }
            }
        }
        vTaskDelay(pdMS_TO_TICKS(POLL_MS));
    }
}

static void led_task(void *arg)
{
    (void)arg;
    uint32_t tick = 0;
    for (;;) {
        bool on;
        switch (s_led_mode) {
        case DEMO_LED_ON: on = true; break;
        case DEMO_LED_SLOW: on = (tick / 5) % 2 == 0; break;  // 0.5초 켜고 0.5초 끔
        case DEMO_LED_FAST: on = tick % 2 == 0; break;        // 0.1초 간격
        case DEMO_LED_OFF:
        default: on = false; break;
        }
        gpio_set_level(s_led_gpio, on ? 1 : 0);
        tick++;
        vTaskDelay(pdMS_TO_TICKS(100));
    }
}

void demo_io_init(int button_gpio, int led_gpio)
{
    if (button_gpio >= 0) {
        gpio_config_t config = {
            .pin_bit_mask = 1ULL << button_gpio,
            .mode = GPIO_MODE_INPUT,
            .pull_up_en = GPIO_PULLUP_ENABLE,
        };
        s_events = xQueueCreate(8, sizeof(demo_button_event_t));
        if (s_events != NULL && gpio_config(&config) == ESP_OK) {
            s_button_gpio = button_gpio;
            xTaskCreate(button_task, "demo_button", 2048, NULL, 5, NULL);
            ESP_LOGI(TAG, "시연 버튼 GPIO%d: 짧게 누르면 시작/정지, 2초 누르면 센서 판정으로", button_gpio);
        } else {
            ESP_LOGE(TAG, "시연 버튼 GPIO%d를 준비하지 못했습니다.", button_gpio);
        }
    }
    if (led_gpio >= 0) {
        gpio_config_t config = {
            .pin_bit_mask = 1ULL << led_gpio,
            .mode = GPIO_MODE_OUTPUT,
        };
        if (gpio_config(&config) == ESP_OK) {
            s_led_gpio = led_gpio;
            xTaskCreate(led_task, "status_led", 2048, NULL, 3, NULL);
        } else {
            ESP_LOGE(TAG, "상태 LED GPIO%d를 준비하지 못했습니다.", led_gpio);
        }
    }
}

demo_button_event_t demo_button_take(uint32_t wait_ms)
{
    if (s_button_gpio < 0) {
        if (wait_ms) {
            vTaskDelay(pdMS_TO_TICKS(wait_ms));
        }
        return DEMO_BUTTON_NONE;
    }
    demo_button_event_t event = DEMO_BUTTON_NONE;
    if (xQueueReceive(s_events, &event, pdMS_TO_TICKS(wait_ms)) != pdTRUE) {
        return DEMO_BUTTON_NONE;
    }
    return event;
}

void demo_led_set(demo_led_t mode)
{
    s_led_mode = mode;
}
