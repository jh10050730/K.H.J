// Wi-Fi 스테이션 연결. 끊기면 자동으로 다시 연결한다.
#pragma once

#include <stdbool.h>

#include "esp_err.h"

esp_err_t wifi_start(const char *ssid, const char *password);
bool wifi_is_connected(void);
