// 서버로 아직 보내지 못한 상태 보고를 순서대로 보관하는 대기열 (PC에서도 테스트 가능).
// 네트워크가 끊겨도 상태 변경 기록이 사라지지 않고, 연결되면 오래된 것부터 보낸다.
#pragma once

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#include "dryer_state.h"

#define REPORT_QUEUE_CAPACITY 32

typedef struct {
    dryer_report_t items[REPORT_QUEUE_CAPACITY];
    size_t head;       // 가장 오래된 항목 위치
    size_t count;
    uint32_t dropped;  // 가득 차서 버린 항목 수
} report_queue_t;

void report_queue_init(report_queue_t *q);

// 뒤에 추가한다. 가득 차 있으면 가장 오래된 항목을 버린다.
// latest_only가 true면 이전 항목을 모두 지우고 이것 하나만 둔다
// (측정 시각을 모를 때: 늦게 보낸 기록이 수신 시각으로 저장되면 가동 시간이 틀어지므로).
void report_queue_push(report_queue_t *q, const dryer_report_t *report, bool latest_only);

// 가장 오래된 항목 (없으면 NULL)
const dryer_report_t *report_queue_peek(const report_queue_t *q);

// 가장 오래된 항목을 뺀다 (서버가 받았거나, 다시 보내도 소용없을 때).
void report_queue_pop(report_queue_t *q);

size_t report_queue_count(const report_queue_t *q);
