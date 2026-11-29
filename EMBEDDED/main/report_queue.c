#include "report_queue.h"

#include <string.h>

void report_queue_init(report_queue_t *q)
{
    memset(q, 0, sizeof(*q));
}

void report_queue_push(report_queue_t *q, const dryer_report_t *report, bool latest_only)
{
    if (latest_only) {
        q->head = 0;
        q->count = 0;
    }
    if (q->count == REPORT_QUEUE_CAPACITY) {
        q->head = (q->head + 1) % REPORT_QUEUE_CAPACITY;
        q->count--;
        q->dropped++;
    }
    q->items[(q->head + q->count) % REPORT_QUEUE_CAPACITY] = *report;
    q->count++;
}

const dryer_report_t *report_queue_peek(const report_queue_t *q)
{
    return q->count ? &q->items[q->head] : NULL;
}

void report_queue_pop(report_queue_t *q)
{
    if (q->count == 0) {
        return;
    }
    q->head = (q->head + 1) % REPORT_QUEUE_CAPACITY;
    q->count--;
}

size_t report_queue_count(const report_queue_t *q)
{
    return q->count;
}
