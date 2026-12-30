// 건조기 사용 판정, 이상값 처리, 서버 전송 JSON 생성.
// ESP-IDF에 의존하지 않아 PC에서도 테스트할 수 있다(test/host).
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
    bool pending;              // 상태가 바뀌는 중(확인 시간 대기, 센서 재시도 중). 이때는 보고하지 않는다.
    int64_t detect_since_ms;   // 전류+진동이 계속 감지되기 시작한 시각 (-1: 없음)
    int64_t quiet_since_ms;    // 가동 중 감지가 끊기기 시작한 시각 (-1: 없음)
    uint32_t start_confirm_ms;
    uint32_t pause_grace_ms;
    uint32_t stop_confirm_ms;
    uint32_t fail_limit;       // 센서 읽기가 이 횟수만큼 연속 실패하면 error
    uint32_t fail_count;       // 지금까지 연속 실패 횟수
} dryer_tracker_t;

void dryer_tracker_init(dryer_tracker_t *t, uint32_t start_confirm_ms, uint32_t pause_grace_ms,
                        uint32_t stop_confirm_ms, uint32_t fail_limit);

// 측정 한 번마다 호출한다. 판정된 상태를 돌려준다.
//  - 센서 읽기 실패가 fail_limit번 연속 → error (그 전에는 이전 상태 유지 + pending)
//  - 전류+진동이 start_confirm 동안 계속 → used
//  - 가동 중 감지가 pause_grace 동안 끊김 → paused
//  - 가동 중 감지가 stop_confirm 동안 끊김 → not_used (완료/중단은 서버가 가동 시간으로 판정)
dryer_state_t dryer_tracker_update(dryer_tracker_t *t, bool current_on, bool vibration_on,
                                   bool sensor_ok, int64_t now_ms);

const char *dryer_state_name(dryer_state_t state);

// 시연용 버튼(수동 조작). 센서 판정 위에 덮어쓴다.
typedef enum {
    DRYER_MANUAL_NONE = 0,  // 센서로 판정
    DRYER_MANUAL_RUN,       // 버튼으로 시작: 다시 누를 때까지 used (센서가 없어도)
    DRYER_MANUAL_STOP,      // 버튼으로 정지: 센서도 not_used가 되면 센서 판정으로 돌아간다
} dryer_manual_t;

// 버튼을 짧게 눌렀을 때의 다음 수동 모드: 지금 보고 중인 상태가 가동(used/paused)이면 STOP, 아니면 RUN.
dryer_manual_t dryer_manual_press(dryer_state_t shown);

// 수동 모드를 반영한 보고 상태. STOP이 풀리면 *manual을 NONE으로 바꾼다.
dryer_state_t dryer_manual_apply(dryer_manual_t *manual, dryer_state_t sensor_state);

// 진동 세기: 가속도 크기(√(x²+y²+z²))의 표준편차(mg).
// 순간적으로 튄 값(중앙값에서 크게 벗어난 샘플, Hampel 방식)은 빼고 계산하며,
// 뺀 개수를 *outliers에 돌려준다(NULL 가능). 최대 DRYER_MAX_VIBRATION_SAMPLES개까지 사용한다.
#define DRYER_MAX_VIBRATION_SAMPLES 256
double dryer_vibration_mg(const float (*xyz)[3], size_t count, size_t *outliers);

// 전류값이 센서로 측정 가능한 범위(0 ~ max_amps, 유한값)인지. 벗어나면 이상값으로 본다.
bool dryer_current_valid(double amps, double max_amps);

typedef struct {
    dryer_state_t state;
    bool current_on;
    bool vibration_on;
    float v_before[3];   // 측정 구간 첫 가속도 (g)
    float v_after[3];    // 측정 구간 마지막 가속도 (g)
    double current_a;    // RMS 전류 (A)
    const char *sensor_error;  // NULL이면 보내지 않는다. 정적 문자열이어야 한다(대기열에 보관됨).
    int64_t measured_at;       // 측정 시각(UTC, 유닉스 초). 0 이하면 보내지 않는다(서버 수신 시각 사용).
} dryer_report_t;

// 유닉스 초를 "YYYY-MM-DDTHH:MM:SSZ"로 쓴다. 성공하면 20, 실패하면 -1.
int dryer_format_utc(char *buf, size_t size, int64_t unix_seconds);

// PATCH /api/v1/state/{device_id} 본문(JSON)을 만든다.
// 성공하면 쓴 길이, 버퍼가 모자라거나 값이 잘못되면 -1.
int dryer_build_report_json(char *buf, size_t size, const dryer_report_t *report);
