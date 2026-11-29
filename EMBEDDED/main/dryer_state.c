#include "dryer_state.h"

#include <math.h>
#include <stdio.h>
#include <string.h>

void dryer_tracker_init(dryer_tracker_t *t, uint32_t start_confirm_ms,
                        uint32_t pause_grace_ms, uint32_t stop_confirm_ms)
{
    memset(t, 0, sizeof(*t));
    t->state = DRYER_NOT_USED;
    t->detect_since_ms = -1;
    t->quiet_since_ms = -1;
    t->start_confirm_ms = start_confirm_ms;
    t->pause_grace_ms = pause_grace_ms;
    t->stop_confirm_ms = stop_confirm_ms < pause_grace_ms ? pause_grace_ms : stop_confirm_ms;
}

dryer_state_t dryer_tracker_update(dryer_tracker_t *t, bool current_on, bool vibration_on,
                                   bool sensor_ok, int64_t now_ms)
{
    bool detected = current_on && vibration_on;
    t->pending = false;

    if (!sensor_ok) {
        t->state = DRYER_ERROR;
        t->detect_since_ms = -1;
        t->quiet_since_ms = -1;
        return t->state;
    }

    switch (t->state) {
    case DRYER_ERROR:
    case DRYER_NOT_USED:
        if (!detected) {
            t->state = DRYER_NOT_USED;  // 오류에서 회복하면 대기 상태로 돌아간다.
            t->detect_since_ms = -1;
            break;
        }
        if (t->detect_since_ms < 0) {
            t->detect_since_ms = now_ms;
        }
        if (now_ms - t->detect_since_ms >= (int64_t)t->start_confirm_ms) {
            t->state = DRYER_USED;
            t->quiet_since_ms = -1;
        } else {
            // 아직 확인 중: 서버는 not_used에 전류+진동이 함께 오면 거부하므로 보고를 미룬다.
            if (t->state == DRYER_ERROR) {
                t->state = DRYER_NOT_USED;
            }
            t->pending = true;
        }
        break;

    case DRYER_USED:
    case DRYER_PAUSED:
        if (detected) {
            t->state = DRYER_USED;
            t->quiet_since_ms = -1;
            break;
        }
        if (t->quiet_since_ms < 0) {
            t->quiet_since_ms = now_ms;
        }
        int64_t quiet = now_ms - t->quiet_since_ms;
        if (quiet >= (int64_t)t->stop_confirm_ms) {
            t->state = DRYER_NOT_USED;
            t->detect_since_ms = -1;
            t->quiet_since_ms = -1;
        } else if (quiet >= (int64_t)t->pause_grace_ms) {
            t->state = DRYER_PAUSED;
        } else if (t->state == DRYER_USED) {
            // 잠깐 끊긴 것일 수 있다: 서버는 used에 감지 값이 없으면 거부하므로 보고를 미룬다.
            t->pending = true;
        }
        break;
    }
    return t->state;
}

const char *dryer_state_name(dryer_state_t state)
{
    switch (state) {
    case DRYER_USED: return "used";
    case DRYER_PAUSED: return "paused";
    case DRYER_ERROR: return "error";
    case DRYER_NOT_USED:
    default: return "not_used";
    }
}

double dryer_vibration_mg(const float (*xyz)[3], size_t count)
{
    if (count == 0) {
        return 0.0;
    }
    double sum = 0.0;
    double sum_sq = 0.0;
    for (size_t i = 0; i < count; i++) {
        double m = sqrt((double)xyz[i][0] * xyz[i][0] + (double)xyz[i][1] * xyz[i][1]
                        + (double)xyz[i][2] * xyz[i][2]);
        sum += m;
        sum_sq += m * m;
    }
    double mean = sum / (double)count;
    double variance = sum_sq / (double)count - mean * mean;
    return variance > 0.0 ? sqrt(variance) * 1000.0 : 0.0;
}

static bool finite3(const float v[3])
{
    return isfinite(v[0]) && isfinite(v[1]) && isfinite(v[2]);
}

// JSON 문자열 안에 넣을 수 있도록 따옴표·역슬래시·제어 문자를 이스케이프한다.
static int append_json_string(char *buf, size_t size, size_t used, const char *text)
{
    size_t n = used;
    if (n + 1 >= size) return -1;
    buf[n++] = '"';
    for (const unsigned char *p = (const unsigned char *)text; *p; p++) {
        char esc[7];
        size_t len;
        if (*p == '"' || *p == '\\') {
            esc[0] = '\\'; esc[1] = (char)*p; len = 2;
        } else if (*p < 0x20) {
            len = (size_t)snprintf(esc, sizeof(esc), "\\u%04x", *p);
        } else {
            esc[0] = (char)*p; len = 1;
        }
        if (n + len + 1 >= size) return -1;
        memcpy(buf + n, esc, len);
        n += len;
    }
    if (n + 1 >= size) return -1;
    buf[n++] = '"';
    buf[n] = '\0';
    return (int)n;
}

int dryer_build_report_json(char *buf, size_t size, const dryer_report_t *r)
{
    if (!buf || size == 0 || !r) return -1;
    if (!finite3(r->v_before) || !finite3(r->v_after) || !isfinite(r->current_a)) return -1;
    double current = r->current_a < 0.0 ? 0.0 : r->current_a;

    int n = snprintf(buf, size,
        "{\"state\":\"%s\",\"Vibration\":%s,\"Current\":%s,"
        "\"V_Data_before\":[%.4f,%.4f,%.4f],\"V_Data_After\":[%.4f,%.4f,%.4f],"
        "\"C_Data\":\"%.3f\"",
        dryer_state_name(r->state), r->vibration_on ? "true" : "false", r->current_on ? "true" : "false",
        r->v_before[0], r->v_before[1], r->v_before[2],
        r->v_after[0], r->v_after[1], r->v_after[2], current);
    if (n < 0 || (size_t)n >= size) return -1;

    if (r->sensor_error && r->sensor_error[0]) {
        const char key[] = ",\"sensor_error\":";
        if ((size_t)n + sizeof(key) >= size) return -1;
        memcpy(buf + n, key, sizeof(key));
        n += (int)sizeof(key) - 1;
        n = append_json_string(buf, size, (size_t)n, r->sensor_error);
        if (n < 0) return -1;
    }
    if ((size_t)n + 2 > size) return -1;
    buf[n++] = '}';
    buf[n] = '\0';
    return n;
}
