// Wi-Fi 스테이션 연결. 끊기면 자동으로 다시 연결하고, 예비 네트워크가 있으면
// 한 네트워크에서 연속으로 실패할 때 다른 네트워크로 바꿔 가며 시도한다.
#pragma once

#include <stdbool.h>

#include "esp_err.h"

#define WIFI_MAX_NETWORKS 4

// ssids[i]가 NULL이거나 빈 문자열인 칸은 건너뛴다. 쓸 네트워크가 하나도 없으면 ESP_ERR_INVALID_ARG.
esp_err_t wifi_start(const char *const ssids[], const char *const passwords[], int count);
bool wifi_is_connected(void);
