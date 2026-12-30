#include "dryer_state.h"

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

void dryer_tracker_init(dryer_tracker_t *t, uint32_t start_confirm_ms, uint32_t pause_grace_ms,
                        uint32_t stop_confirm_ms, uint32_t fail_limit)
{
    memset(t, 0, sizeof(*t));
    t->state = DRYER_NOT_USED;
    t->detect_since_ms = -1;
    t->quiet_since_ms = -1;
    t->start_confirm_ms = start_confirm_ms;
    t->pause_grace_ms = pause_grace_ms;
    t->stop_confirm_ms = stop_confirm_ms < pause_grace_ms ? pause_grace_ms : stop_confirm_ms;
    t->fail_limit = fail_limit == 0 ? 1 : fail_limit;
}

dryer_state_t dryer_tracker_update(dryer_tracker_t *t, bool current_on, bool vibration_on,
                                   bool sensor_ok, int64_t now_ms)
{
    bool detected = current_on && vibration_on;
    t->pending = false;

    if (!sensor_ok) {
        if (t->fail_count < UINT32_MAX) {
            t->fail_count++;
        }
        if (t->fail_count < t->fail_limit) {
            // 재시도 중: 이 측정값은 쓰지 않고 이전 상태를 유지하며 보고도 미룬다.
            t->pending = true;
            return t->state;
        }
        t->state = DRYER_ERROR;
        t->detect_since_ms = -1;
        t->quiet_since_ms = -1;
        return t->state;
    }
    t->fail_count = 0;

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

dryer_manual_t dryer_manual_press(dryer_state_t shown)
{
    return shown == DRYER_USED || shown == DRYER_PAUSED ? DRYER_MANUAL_STOP : DRYER_MANUAL_RUN;
}

dryer_state_t dryer_manual_apply(dryer_manual_t *manual, dryer_state_t sensor_state)
{
    switch (*manual) {
    case DRYER_MANUAL_RUN:
        return DRYER_USED;
    case DRYER_MANUAL_STOP:
        // 건조기가 아직 흔들리는 중이면 정지를 유지하고, 센서도 멈췄다고 보면 자동으로 돌아간다.
        // 센서 오류일 때도 정지를 유지한다(버튼만으로 시연할 때 '오류'로 바뀌지 않게).
        if (sensor_state == DRYER_NOT_USED) {
            *manual = DRYER_MANUAL_NONE;
        }
        return DRYER_NOT_USED;
    case DRYER_MANUAL_NONE:
    default:
        return sensor_state;
    }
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

static int compare_double(const void *a, const void *b)
{
    double x = *(const double *)a;
    double y = *(const double *)b;
    return (x > y) - (x < y);
}

// 정렬된 배열의 중앙값
static double median_sorted(const double *v, size_t n)
{
    return (n % 2) ? v[n / 2] : (v[n / 2 - 1] + v[n / 2]) / 2.0;
}

#define HAMPEL_K 5.0             // 중앙값에서 K × (1.4826 × MAD) 넘게 벗어나면 이상값
#define HAMPEL_MIN_SCALE_G 0.002 // 거의 정지 상태(MAD≈0)에서도 양자화 잡음 정도는 허용

double dryer_vibration_mg(const float (*xyz)[3], size_t count, size_t *outliers)
{
    if (outliers) {
        *outliers = 0;
    }
    if (xyz == NULL || count == 0) {
        return 0.0;
    }
    if (count > DRYER_MAX_VIBRATION_SAMPLES) {
        count = DRYER_MAX_VIBRATION_SAMPLES;
    }
    // 4 KB라 태스크 스택 대신 정적 버퍼를 쓴다(측정 태스크 하나에서만 호출).
    static double mag[DRYER_MAX_VIBRATION_SAMPLES];
    static double sorted[DRYER_MAX_VIBRATION_SAMPLES];
    for (size_t i = 0; i < count; i++) {
        mag[i] = sqrt((double)xyz[i][0] * xyz[i][0] + (double)xyz[i][1] * xyz[i][1]
                      + (double)xyz[i][2] * xyz[i][2]);
        sorted[i] = mag[i];
    }
    qsort(sorted, count, sizeof(double), compare_double);
    double med = median_sorted(sorted, count);
    for (size_t i = 0; i < count; i++) {
        sorted[i] = fabs(mag[i] - med);
    }
    qsort(sorted, count, sizeof(double), compare_double);
    double scale = 1.4826 * median_sorted(sorted, count);
    if (scale < HAMPEL_MIN_SCALE_G) {
        scale = HAMPEL_MIN_SCALE_G;
    }

    double sum = 0.0;
    double sum_sq = 0.0;
    size_t used = 0;
    for (size_t i = 0; i < count; i++) {
        if (fabs(mag[i] - med) > HAMPEL_K * scale) {
            continue;  // 순간적으로 튄 값
        }
        sum += mag[i];
        sum_sq += mag[i] * mag[i];
        used++;
    }
    if (outliers) {
        *outliers = count - used;
    }
    if (used == 0) {
        return 0.0;
    }
    double mean = sum / (double)used;
    double variance = sum_sq / (double)used - mean * mean;
    return variance > 0.0 ? sqrt(variance) * 1000.0 : 0.0;
}

bool dryer_current_valid(double amps, double max_amps)
{
    return isfinite(amps) && amps >= 0.0 && amps <= max_amps;
}

int dryer_format_utc(char *buf, size_t size, int64_t unix_seconds)
{
    if (buf == NULL || size < 21 || unix_seconds <= 0) {
        return -1;
    }
    // 일수 → 그레고리력 날짜 (H. Hinnant의 civil_from_days)
    int64_t days = unix_seconds / 86400;
    int64_t rem = unix_seconds % 86400;
    int64_t z = days + 719468;
    int64_t era = z / 146097;
    int64_t doe = z - era * 146097;
    int64_t yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365;
    int64_t doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    int64_t mp = (5 * doy + 2) / 153;
    int64_t day = doy - (153 * mp + 2) / 5 + 1;
    int64_t month = mp < 10 ? mp + 3 : mp - 9;
    int64_t year = yoe + era * 400 + (month <= 2);
    if (year > 9999) {
        return -1;
    }
    int n = snprintf(buf, size, "%04d-%02d-%02dT%02d:%02d:%02dZ", (int)year, (int)month, (int)day,
                     (int)(rem / 3600), (int)(rem % 3600 / 60), (int)(rem % 60));
    return (n == 20) ? n : -1;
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

    if (r->measured_at > 0) {
        char when[24];
        if (dryer_format_utc(when, sizeof(when), r->measured_at) < 0) return -1;
        int m = snprintf(buf + n, size - (size_t)n, ",\"measured_at\":\"%s\"", when);
        if (m < 0 || (size_t)m >= size - (size_t)n) return -1;
        n += m;
    }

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
