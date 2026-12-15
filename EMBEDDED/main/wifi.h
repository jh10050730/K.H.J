// Wi-Fi 스테이션 연결. 끊기면 자동으로 다시 연결하고, 예비 네트워크가 있으면
// 한 네트워크에서 연속으로 실패할 때 다른 네트워크로 바꿔 가며 시도한다.
#pragma once

#include <stdbool.h>

#include "esp_err.h"

// ssid2가 NULL이거나 빈 문자열이면 첫 번째 네트워크만 쓴다.
esp_err_t wifi_start(const char *ssid, const char *password, const char *ssid2, const char *password2);
bool wifi_is_connected(void);
