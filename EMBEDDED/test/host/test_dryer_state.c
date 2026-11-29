// PC에서 돌리는 dryer_state 단위 테스트 (하드웨어 불필요)
//   gcc -std=c11 -Wall -Wextra -Werror -I../../main ../../main/dryer_state.c test_dryer_state.c -lm -o test && ./test
// 인자로 "json"을 주면 서버 검증용 예시 JSON을 한 줄씩 출력한다.
#include <math.h>
#include <stdio.h>
#include <string.h>

#include "dryer_state.h"

static int failures;
#define CHECK(cond) do { if (!(cond)) { printf("FAIL %s:%d: %s\n", __FILE__, __LINE__, #cond); failures++; } } while (0)

enum { START = 10000, GRACE = 10000, STOP = 60000, STEP = 2000 };

static dryer_tracker_t fresh(void)
{
    dryer_tracker_t t;
    dryer_tracker_init(&t, START, GRACE, STOP);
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

static void test_sensor_error_and_recovery(void)
{
    dryer_tracker_t t = fresh();
    int64_t now = start_run(&t);
    CHECK(dryer_tracker_update(&t, true, true, false, now + STEP) == DRYER_ERROR);
    CHECK(!t.pending);
    // 회복 후 감지가 없으면 대기, 감지되면 다시 확인 시간을 거쳐 used.
    CHECK(dryer_tracker_update(&t, false, false, true, now + 2 * STEP) == DRYER_NOT_USED);
    t = fresh();
    dryer_tracker_update(&t, false, false, false, 0);
    CHECK(dryer_tracker_update(&t, true, true, true, STEP) == DRYER_NOT_USED && t.pending);
    CHECK(dryer_tracker_update(&t, true, true, true, STEP + START) == DRYER_USED);
}

static void test_stop_never_shorter_than_grace(void)
{
    dryer_tracker_t t;
    dryer_tracker_init(&t, 0, 20000, 5000);
    CHECK(t.stop_confirm_ms == 20000);
    CHECK(dryer_tracker_update(&t, true, true, true, 0) == DRYER_USED);  // start_confirm 0: 즉시
}

static void test_vibration_strength(void)
{
    float still[50][3];
    for (int i = 0; i < 50; i++) { still[i][0] = 0; still[i][1] = 0; still[i][2] = 1.0f; }
    CHECK(dryer_vibration_mg((const float (*)[3])still, 50) < 0.001);

    float shaking[50][3];
    for (int i = 0; i < 50; i++) { shaking[i][0] = 0; shaking[i][1] = 0; shaking[i][2] = (i % 2) ? 1.1f : 0.9f; }
    double mg = dryer_vibration_mg((const float (*)[3])shaking, 50);
    CHECK(fabs(mg - 100.0) < 0.5);  // ±0.1 g 진동 → 표준편차 100 mg
    CHECK(dryer_vibration_mg(NULL, 0) == 0.0);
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
        {DRYER_NOT_USED, false, true, NULL}, {DRYER_ERROR, false, false, "가속도 센서(ADXL345) 응답 없음"},
        {DRYER_ERROR, true, false, "전류 센서 ADC 읽기 실패"},
    };
    char buf[384];
    for (size_t i = 0; i < sizeof(cases) / sizeof(cases[0]); i++) {
        dryer_report_t r = sample_report(cases[i].s, cases[i].c, cases[i].v);
        r.sensor_error = cases[i].err;
        if (dryer_build_report_json(buf, sizeof(buf), &r) > 0) puts(buf);
    }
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
    test_sensor_error_and_recovery();
    test_stop_never_shorter_than_grace();
    test_vibration_strength();
    test_json_matches_api_spec();
    test_json_rejects_bad_values_and_small_buffers();
    if (failures) {
        printf("%d check(s) failed\n", failures);
        return 1;
    }
    puts("all dryer_state tests passed");
    return 0;
}
