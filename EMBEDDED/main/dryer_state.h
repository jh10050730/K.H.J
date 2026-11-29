// 건조기 사용 판정과 서버 전송 JSON 생성. ESP-IDF에 의존하지 않아 PC에서도 테스트할 수 있다.
#pragma once

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

typedef enum {
    DRYER_NOT_USED = 0,
    DRYER_USED,
    DRYER_PAUSED,
    DRYER_ERROR,
} dryer_state_t;

typedef struct {
    dryer_state_t state;
    bool pending;              // 상태가 바뀌는 중(확인 시간 대기). 이때는 보고하지 않는다.
    int64_t detect_since_ms;   // 전류+진동이 계속 감지되기 시작한 시각 (-1: 없음)
    int64_t quiet_since_ms;    // 가동 중 감지가 끊기기 시작한 시각 (-1: 없음)
    uint32_t start_confirm_ms;
    uint32_t pause_grace_ms;
    uint32_t stop_confirm_ms;
} dryer_tracker_t;

void dryer_tracker_init(dryer_tracker_t *t, uint32_t start_confirm_ms,
                        uint32_t pause_grace_ms, uint32_t stop_confirm_ms);

// 측정 한 번마다 호출한다. 판정된 상태를 돌려준다.
//  - 센서 오류                       → error (즉시)
//  - 전류+진동이 start_confirm 동안 계속 → used
//  - 가동 중 감지가 pause_grace 동안 끊김 → paused
//  - 가동 중 감지가 stop_confirm 동안 끊김 → not_used (완료/중단은 서버가 가동 시간으로 판정)
dryer_state_t dryer_tracker_update(dryer_tracker_t *t, bool current_on, bool vibration_on,
                                   bool sensor_ok, int64_t now_ms);

const char *dryer_state_name(dryer_state_t state);

// 가속도 크기(√(x²+y²+z²))의 표준편차를 mg 단위로 돌려준다. 진동 세기로 쓴다.
double dryer_vibration_mg(const float (*xyz)[3], size_t count);

typedef struct {
    dryer_state_t state;
    bool current_on;
    bool vibration_on;
    float v_before[3];   // 측정 구간 첫 가속도 (g)
    float v_after[3];    // 측정 구간 마지막 가속도 (g)
    double current_a;    // RMS 전류 (A)
    const char *sensor_error;  // NULL이면 보내지 않는다
} dryer_report_t;

// PATCH /api/v1/state/{device_id} 본문(JSON)을 만든다.
// 성공하면 쓴 길이, 버퍼가 모자라거나 값이 잘못되면 -1.
int dryer_build_report_json(char *buf, size_t size, const dryer_report_t *report);
