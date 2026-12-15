// PC에서 돌리는 dryer_state·report_queue 단위 테스트 (하드웨어 불필요)
//   gcc -std=c11 -Wall -Wextra -Werror -I../../main ../../main/dryer_state.c ../../main/report_queue.c
//       test_dryer_state.c -lm -o test && ./test
// 인자로 "json"을 주면 서버 검증용 예시 JSON을 한 줄씩 출력한다.
#include <math.h>
#include <stdio.h>
#include <string.h>

#include "dryer_state.h"
#include "report_queue.h"

static int failures;
#define CHECK(cond) do { if (!(cond)) { printf("FAIL %s:%d: %s\n", __FILE__, __LINE__, #cond); failures++; } } while (0)

enum { START = 10000, GRACE = 10000, STOP = 60000, STEP = 2000, FAIL = 3 };

static dryer_tracker_t fresh(void)
{
    dryer_tracker_t t;
    dryer_tracker_init(&t, START, GRACE, STOP, FAIL);
    return t;
}

// 같은 입력을 duration_ms 동안 STEP 간격으로 넣는다. 마지막 시각을 돌려준다.
static int64_t feed(dryer_tracker_t *t, int64_t from, int64_t duration_ms, bool cur, bool vib, bool ok)
{
    int64_t now = from;
    for (; now <= from + duration_ms; now += STEP) {
        dryer_tracker_update(t, cur, vib, ok, now);
    }
    return now - STEP;
}

static void test_starts_idle(void)
{
    dryer_tracker_t t = fresh();
    CHECK(t.state == DRYER_NOT_USED);
    CHECK(dryer_tracker_update(&t, false, false, true, 0) == DRYER_NOT_USED);
    CHECK(!t.pending);
}

static void test_needs_both_signals_for_start_confirm_time(void)
{
    dryer_tracker_t t = fresh();
    // 전류만, 진동만으로는 시작하지 않는다.
    feed(&t, 0, 30000, true, false, true);
    CHECK(t.state == DRYER_NOT_USED && !t.pending);
    feed(&t, 40000, 30000, false, true, true);
    CHECK(t.state == DRYER_NOT_USED && !t.pending);

    t = fresh();
    CHECK(dryer_tracker_update(&t, true, true, true, 0) == DRYER_NOT_USED);
    CHECK(t.pending);  // 확인 중에는 보고하지 않는다.
    CHECK(dryer_tracker_update(&t, true, true, true, START - 1) == DRYER_NOT_USED);
    CHECK(dryer_tracker_update(&t, true, true, true, START) == DRYER_USED);
    CHECK(!t.pending);
}

static void test_short_blip_does_not_start(void)
{
    dryer_tracker_t t = fresh();
    feed(&t, 0, START - STEP, true, true, true);
    CHECK(dryer_tracker_update(&t, true, false, true, START) == DRYER_NOT_USED);
    CHECK(!t.pending);
    // 다시 감지되면 처음부터 다시 센다.
    CHECK(dryer_tracker_update(&t, true, true, true, START + STEP) == DRYER_NOT_USED && t.pending);
}

static int64_t start_run(dryer_tracker_t *t)
{
    int64_t end = feed(t, 0, START, true, true, true);
    CHECK(t->state == DRYER_USED);
    return end;
}

static void test_brief_gap_stays_used_but_is_not_reported(void)
{
    dryer_tracker_t t = fresh();
    int64_t now = start_run(&t);
    CHECK(dryer_tracker_update(&t, false, false, true, now + STEP) == DRYER_USED);
    CHECK(t.pending);  // used인데 감지 값이 없으면 서버가 422를 주므로 미룬다.
    CHECK(dryer_tracker_update(&t, true, true, true, now + 2 * STEP) == DRYER_USED);
    CHECK(!t.pending);
}

static void test_gap_becomes_paused_then_run_ends(void)
{
    dryer_tracker_t t = fresh();
    int64_t now = start_run(&t);
    int64_t quiet_start = now + STEP;
    CHECK(dryer_tracker_update(&t, false, true, true, quiet_start) == DRYER_USED);
    CHECK(dryer_tracker_update(&t, false, true, true, quiet_start + GRACE) == DRYER_PAUSED);
    CHECK(!t.pending);
    CHECK(dryer_tracker_update(&t, false, false, true, quiet_start + STOP - 1) == DRYER_PAUSED);
    CHECK(dryer_tracker_update(&t, false, false, true, quiet_start + STOP) == DRYER_NOT_USED);
    CHECK(!t.pending);
}

static void test_paused_resumes_immediately(void)
{
    dryer_tracker_t t = fresh();
    int64_t now = start_run(&t);
    feed(&t, now + STEP, GRACE, false, false, true);
    CHECK(t.state == DRYER_PAUSED);
    CHECK(dryer_tracker_update(&t, true, true, true, now + GRACE + 2 * STEP) == DRYER_USED);
    // 다시 끊기면 유예 시간을 처음부터 센다.
    CHECK(dryer_tracker_update(&t, false, false, true, now + GRACE + 3 * STEP) == DRYER_USED && t.pending);
}

static void test_sensor_error_after_retries_and_recovery(void)
{
    dryer_tracker_t t = fresh();
    int64_t now = start_run(&t);
    // 제한 횟수 전까지는 이전 상태를 유지하고 보고를 미룬다(재시도).
    for (int i = 1; i < FAIL; i++) {
        CHECK(dryer_tracker_update(&t, true, true, false, now + i * STEP) == DRYER_USED);
        CHECK(t.pending && t.fail_count == (uint32_t)i);
    }
    CHECK(dryer_tracker_update(&t, true, true, false, now + FAIL * STEP) == DRYER_ERROR);
    CHECK(!t.pending);
    CHECK(dryer_tracker_update(&t, true, true, false, now + (FAIL + 1) * STEP) == DRYER_ERROR);
    // 회복 후 감지가 없으면 대기, 감지되면 다시 확인 시간을 거쳐 used.
    CHECK(dryer_tracker_update(&t, false, false, true, now + (FAIL + 2) * STEP) == DRYER_NOT_USED);
    CHECK(t.fail_count == 0);

    t = fresh();
    for (int i = 0; i < FAIL; i++) dryer_tracker_update(&t, false, false, false, i * STEP);
    CHECK(t.state == DRYER_ERROR);
    int64_t back = FAIL * STEP;
    CHECK(dryer_tracker_update(&t, true, true, true, back) == DRYER_NOT_USED && t.pending);
    CHECK(dryer_tracker_update(&t, true, true, true, back + START) == DRYER_USED);
}

static void test_isolated_failures_do_not_accumulate(void)
{
    dryer_tracker_t t = fresh();
    int64_t now = start_run(&t);
    for (int i = 1; i <= 20; i++) {
        bool ok = (i % 2) == 0;  // 실패와 성공이 번갈아 오면 연속 실패가 아니다.
        CHECK(dryer_tracker_update(&t, true, true, ok, now + i * STEP) == DRYER_USED);
    }
    CHECK(t.fail_count == 0 && !t.pending);
}

static void test_stop_never_shorter_than_grace(void)
{
    dryer_tracker_t t;
    dryer_tracker_init(&t, 0, 20000, 5000, 0);
    CHECK(t.stop_confirm_ms == 20000);
    CHECK(t.fail_limit == 1);  // 0은 1로 본다: 한 번 실패하면 바로 error
    CHECK(dryer_tracker_update(&t, true, true, true, 0) == DRYER_USED);  // start_confirm 0: 즉시
    CHECK(dryer_tracker_update(&t, true, true, false, STEP) == DRYER_ERROR);
}

static void test_vibration_strength(void)
{
    float still[50][3];
    for (int i = 0; i < 50; i++) { still[i][0] = 0; still[i][1] = 0; still[i][2] = 1.0f; }
    size_t dropped = 99;
    CHECK(dryer_vibration_mg((const float (*)[3])still, 50, &dropped) < 0.001);
    CHECK(dropped == 0);

    float shaking[50][3];
    for (int i = 0; i < 50; i++) { shaking[i][0] = 0; shaking[i][1] = 0; shaking[i][2] = (i % 2) ? 1.1f : 0.9f; }
    double mg = dryer_vibration_mg((const float (*)[3])shaking, 50, &dropped);
    CHECK(fabs(mg - 100.0) < 0.5);  // ±0.1 g 진동 → 표준편차 100 mg
    CHECK(dropped == 0);            // 실제 진동은 이상값으로 빼지 않는다.
    CHECK(dryer_vibration_mg(NULL, 0, &dropped) == 0.0 && dropped == 0);
    CHECK(dryer_vibration_mg((const float (*)[3])still, 50, NULL) < 0.001);
}

static void test_vibration_ignores_single_spikes(void)
{
    // 정지 상태에서 한 번 툭 친 값(3 g)은 진동으로 보지 않는다.
    float still[100][3];
    for (int i = 0; i < 100; i++) { still[i][0] = 0.01f; still[i][1] = -0.02f; still[i][2] = 1.0f; }
    still[40][2] = 3.0f;
    size_t dropped = 0;
    CHECK(dryer_vibration_mg((const float (*)[3])still, 100, &dropped) < 1.0);
    CHECK(dropped == 1);

    // 사인파 진동(진폭 0.05 g) + 튐 2개: 튐만 빠지고 진동 세기는 그대로(≈ 0.05/√2 g = 35 mg).
    float wave[100][3];
    for (int i = 0; i < 100; i++) {
        wave[i][0] = 0; wave[i][1] = 0; wave[i][2] = 1.0f + 0.05f * (float)sin(i * 0.7);
    }
    wave[10][2] = 2.5f;
    wave[70][2] = -1.5f;
    double mg = dryer_vibration_mg((const float (*)[3])wave, 100, &dropped);
    CHECK(dropped == 2);
    CHECK(mg > 30.0 && mg < 40.0);

    // 측정 한도보다 많이 넘겨도 앞부분만 쓴다(버퍼 넘침 없음).
    static float many[DRYER_MAX_VIBRATION_SAMPLES + 50][3];
    for (int i = 0; i < DRYER_MAX_VIBRATION_SAMPLES + 50; i++) { many[i][0] = 0; many[i][1] = 0; many[i][2] = 1.0f; }
    CHECK(dryer_vibration_mg((const float (*)[3])many, DRYER_MAX_VIBRATION_SAMPLES + 50, NULL) < 0.001);
}

static void test_current_range(void)
{
    CHECK(dryer_current_valid(0.0, 35.0));
    CHECK(dryer_current_valid(12.5, 35.0));
    CHECK(dryer_current_valid(35.0, 35.0));
    CHECK(!dryer_current_valid(35.01, 35.0));
    CHECK(!dryer_current_valid(-0.1, 35.0));
    CHECK(!dryer_current_valid(NAN, 35.0));
    CHECK(!dryer_current_valid(INFINITY, 35.0));
}

static void test_format_utc(void)
{
    char buf[32];
    CHECK(dryer_format_utc(buf, sizeof(buf), 86399) == 20 && strcmp(buf, "1970-01-01T23:59:59Z") == 0);
    CHECK(dryer_format_utc(buf, sizeof(buf), 951782400) == 20 && strcmp(buf, "2000-02-29T00:00:00Z") == 0);
    CHECK(dryer_format_utc(buf, sizeof(buf), 1709164800) == 20 && strcmp(buf, "2024-02-29T00:00:00Z") == 0);
    CHECK(dryer_format_utc(buf, sizeof(buf), 1798761599) == 20 && strcmp(buf, "2026-12-31T23:59:59Z") == 0);
    CHECK(dryer_format_utc(buf, sizeof(buf), 253402300799) == 20 && strcmp(buf, "9999-12-31T23:59:59Z") == 0);
    CHECK(dryer_format_utc(buf, sizeof(buf), 253402300800) == -1);
    CHECK(dryer_format_utc(buf, sizeof(buf), 0) == -1);
    CHECK(dryer_format_utc(buf, sizeof(buf), -5) == -1);
    CHECK(dryer_format_utc(buf, 20, 86399) == -1);  // 널 문자 자리가 없다
}

static dryer_report_t sample_report(dryer_state_t state, bool cur, bool vib)
{
    dryer_report_t r = {
        .state = state, .current_on = cur, .vibration_on = vib,
        .v_before = {0.01f, -0.02f, 0.98f}, .v_after = {0.03f, 0.0f, 1.01f},
        .current_a = 1.666, .sensor_error = NULL,
    };
    return r;
}

static void test_json_matches_api_spec(void)
{
    char buf[384];
    dryer_report_t r = sample_report(DRYER_USED, true, true);
    int n = dryer_build_report_json(buf, sizeof(buf), &r);
    CHECK(n > 0 && (size_t)n == strlen(buf));
    CHECK(strcmp(buf, "{\"state\":\"used\",\"Vibration\":true,\"Current\":true,"
                      "\"V_Data_before\":[0.0100,-0.0200,0.9800],\"V_Data_After\":[0.0300,0.0000,1.0100],"
                      "\"C_Data\":\"1.666\"}") == 0);

    r.state = DRYER_ERROR;
    r.sensor_error = "센서 \"A\"\\오류\n";
    CHECK(dryer_build_report_json(buf, sizeof(buf), &r) > 0);
    CHECK(strstr(buf, "\"state\":\"error\"") != NULL);
    CHECK(strstr(buf, "\"sensor_error\":\"센서 \\\"A\\\"\\\\오류\\u000a\"}") != NULL);

    r = sample_report(DRYER_NOT_USED, false, false);
    r.current_a = -0.5;  // 음수 전류는 0으로 보낸다(서버는 음수를 거부).
    CHECK(dryer_build_report_json(buf, sizeof(buf), &r) > 0 && strstr(buf, "\"C_Data\":\"0.000\""));
    CHECK(strstr(buf, "measured_at") == NULL);  // 시각을 모르면 보내지 않는다.

    r = sample_report(DRYER_USED, true, true);
    r.measured_at = 1798761599;
    CHECK(dryer_build_report_json(buf, sizeof(buf), &r) > 0);
    CHECK(strstr(buf, "\"C_Data\":\"1.666\",\"measured_at\":\"2026-12-31T23:59:59Z\"}") != NULL);
    r.sensor_error = "e";
    CHECK(dryer_build_report_json(buf, sizeof(buf), &r) > 0);
    CHECK(strstr(buf, "\"measured_at\":\"2026-12-31T23:59:59Z\",\"sensor_error\":\"e\"}") != NULL);
    r.measured_at = 253402300800;  // 형식으로 쓸 수 없는 시각
    CHECK(dryer_build_report_json(buf, sizeof(buf), &r) == -1);
}

static dryer_report_t queued(dryer_state_t state, int64_t at)
{
    dryer_report_t r = sample_report(state, state == DRYER_USED, state == DRYER_USED);
    r.measured_at = at;
    return r;
}

static void test_queue_keeps_order_until_sent(void)
{
    static report_queue_t q;
    report_queue_init(&q);
    CHECK(report_queue_peek(&q) == NULL && report_queue_count(&q) == 0);
    report_queue_pop(&q);  // 빈 대기열에서 빼도 문제없다.

    dryer_report_t a = queued(DRYER_USED, 1000), b = queued(DRYER_PAUSED, 2000), c = queued(DRYER_NOT_USED, 3000);
    report_queue_push(&q, &a, false);
    report_queue_push(&q, &b, false);
    report_queue_push(&q, &c, false);
    CHECK(report_queue_count(&q) == 3);
    // 보내기 전(실패 포함)에는 그대로 남아 있고, 오래된 것부터 나온다.
    CHECK(report_queue_peek(&q)->measured_at == 1000);
    CHECK(report_queue_peek(&q)->measured_at == 1000);
    report_queue_pop(&q);
    CHECK(report_queue_peek(&q)->state == DRYER_PAUSED);
    report_queue_pop(&q);
    CHECK(report_queue_peek(&q)->measured_at == 3000);
    report_queue_pop(&q);
    CHECK(report_queue_peek(&q) == NULL && q.dropped == 0);
}

static void test_queue_drops_oldest_when_full(void)
{
    static report_queue_t q;
    report_queue_init(&q);
    for (int i = 1; i <= REPORT_QUEUE_CAPACITY + 5; i++) {
        dryer_report_t r = queued(DRYER_PAUSED, i);
        report_queue_push(&q, &r, false);
    }
    CHECK(report_queue_count(&q) == REPORT_QUEUE_CAPACITY);
    CHECK(q.dropped == 5);
    CHECK(report_queue_peek(&q)->measured_at == 6);  // 1~5가 버려졌다.
    int64_t expect = 6;
    bool ordered = true;
    while (report_queue_peek(&q)) {
        ordered = ordered && report_queue_peek(&q)->measured_at == expect++;
        report_queue_pop(&q);
    }
    CHECK(ordered && expect == REPORT_QUEUE_CAPACITY + 6);
}

static void test_queue_latest_only_without_clock(void)
{
    static report_queue_t q;
    report_queue_init(&q);
    dryer_report_t a = queued(DRYER_USED, 0), b = queued(DRYER_NOT_USED, 0);
    report_queue_push(&q, &a, true);
    report_queue_push(&q, &b, true);
    CHECK(report_queue_count(&q) == 1 && report_queue_peek(&q)->state == DRYER_NOT_USED);
    CHECK(q.dropped == 0);  // 의도적으로 교체한 것은 '버림'으로 세지 않는다.
}

static void test_json_rejects_bad_values_and_small_buffers(void)
{
    char buf[384];
    dryer_report_t r = sample_report(DRYER_USED, true, true);
    r.v_after[1] = NAN;
    CHECK(dryer_build_report_json(buf, sizeof(buf), &r) == -1);
    r = sample_report(DRYER_USED, true, true);
    r.current_a = INFINITY;
    CHECK(dryer_build_report_json(buf, sizeof(buf), &r) == -1);
    r = sample_report(DRYER_USED, true, true);
    CHECK(dryer_build_report_json(buf, 20, &r) == -1);
    r.sensor_error = "x";
    int full = dryer_build_report_json(buf, sizeof(buf), &r);
    for (size_t size = 1; size <= (size_t)full; size++) {
        CHECK(dryer_build_report_json(buf, size, &r) == -1);  // 잘린 JSON을 만들지 않는다.
    }
    CHECK(dryer_build_report_json(buf, (size_t)full + 1, &r) == full);
}

static void print_examples(void)
{
    // 펌웨어가 실제로 보낼 수 있는 조합: pending이 아닐 때의 (상태, 전류, 진동)
    struct { dryer_state_t s; bool c, v; const char *err; } cases[] = {
        {DRYER_USED, true, true, NULL}, {DRYER_PAUSED, false, true, NULL}, {DRYER_PAUSED, true, false, NULL},
        {DRYER_PAUSED, false, false, NULL}, {DRYER_NOT_USED, false, false, NULL}, {DRYER_NOT_USED, true, false, NULL},
        {DRYER_NOT_USED, false, true, NULL}, {DRYER_ERROR, false, false, "가속도 센서(MPU6050/ADXL345) 응답 없음"},
        {DRYER_ERROR, true, false, "전류 센서 ADC 읽기 실패"},
        {DRYER_ERROR, false, false, "전류값이 측정 범위를 벗어남 (배선 확인)"},
    };
    char buf[448];
    for (size_t i = 0; i < sizeof(cases) / sizeof(cases[0]); i++) {
        dryer_report_t r = sample_report(cases[i].s, cases[i].c, cases[i].v);
        r.sensor_error = cases[i].err;
        r.measured_at = (i % 2) ? 1798761599 : 0;  // 시각이 있는 경우와 없는 경우를 모두 보낸다.
        if (dryer_build_report_json(buf, sizeof(buf), &r) > 0) puts(buf);
    }
}

static void test_manual_button_overrides_sensors(void)
{
    // 멈춰 있을 때 누르면 시작, 가동 중일 때 누르면 정지.
    CHECK(dryer_manual_press(DRYER_NOT_USED) == DRYER_MANUAL_RUN);
    CHECK(dryer_manual_press(DRYER_ERROR) == DRYER_MANUAL_RUN);
    CHECK(dryer_manual_press(DRYER_USED) == DRYER_MANUAL_STOP);
    CHECK(dryer_manual_press(DRYER_PAUSED) == DRYER_MANUAL_STOP);

    // 시작: 센서가 없거나(오류) 조용해도 used로 보고한다.
    dryer_manual_t m = DRYER_MANUAL_RUN;
    CHECK(dryer_manual_apply(&m, DRYER_ERROR) == DRYER_USED);
    CHECK(dryer_manual_apply(&m, DRYER_NOT_USED) == DRYER_USED);
    CHECK(m == DRYER_MANUAL_RUN);

    // 정지: 센서가 아직 가동 중이면 정지를 유지하고, 센서도 멈추면 자동 판정으로 돌아간다.
    m = DRYER_MANUAL_STOP;
    CHECK(dryer_manual_apply(&m, DRYER_USED) == DRYER_NOT_USED);
    CHECK(dryer_manual_apply(&m, DRYER_PAUSED) == DRYER_NOT_USED);
    CHECK(dryer_manual_apply(&m, DRYER_ERROR) == DRYER_NOT_USED);
    CHECK(m == DRYER_MANUAL_STOP);
    CHECK(dryer_manual_apply(&m, DRYER_NOT_USED) == DRYER_NOT_USED);
    CHECK(m == DRYER_MANUAL_NONE);
    CHECK(dryer_manual_apply(&m, DRYER_USED) == DRYER_USED);  // 이제 센서대로
}

int main(int argc, char **argv)
{
    if (argc > 1 && strcmp(argv[1], "json") == 0) {
        print_examples();
        return 0;
    }
    test_starts_idle();
    test_needs_both_signals_for_start_confirm_time();
    test_short_blip_does_not_start();
    test_brief_gap_stays_used_but_is_not_reported();
    test_gap_becomes_paused_then_run_ends();
    test_paused_resumes_immediately();
    test_sensor_error_after_retries_and_recovery();
    test_isolated_failures_do_not_accumulate();
    test_stop_never_shorter_than_grace();
    test_vibration_strength();
    test_vibration_ignores_single_spikes();
    test_current_range();
    test_format_utc();
    test_json_matches_api_spec();
    test_json_rejects_bad_values_and_small_buffers();
    test_queue_keeps_order_until_sent();
    test_queue_drops_oldest_when_full();
    test_queue_latest_only_without_clock();
    test_manual_button_overrides_sensors();
    if (failures) {
        printf("%d check(s) failed\n", failures);
        return 1;
    }
    puts("all dryer_state tests passed");
    return 0;
}
