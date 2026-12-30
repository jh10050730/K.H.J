// 시연용 버튼(보드의 BOOT 버튼)과 상태 LED.
#pragma once

#include <stdint.h>

typedef enum {
    DEMO_BUTTON_NONE = 0,
    DEMO_BUTTON_SHORT,  // 짧게 누름: 시작/정지
    DEMO_BUTTON_LONG,   // 2초 누름: 센서 판정으로 돌아가기
} demo_button_event_t;

typedef enum {
    DEMO_LED_OFF = 0,   // 사용 안 함
    DEMO_LED_ON,        // 작동 중
    DEMO_LED_SLOW,      // 일시 정지
    DEMO_LED_FAST,      // 센서 오류
} demo_led_t;

// GPIO 번호가 음수면 그 기능은 끈다.
void demo_io_init(int button_gpio, int led_gpio);

// 버튼 이벤트를 하나 꺼낸다. 없으면 wait_ms까지 기다린다(버튼이 꺼져 있으면 그냥 기다린다).
demo_button_event_t demo_button_take(uint32_t wait_ms);

void demo_led_set(demo_led_t mode);
