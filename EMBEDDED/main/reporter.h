// 백엔드로 장치 상태 전송: PATCH <server>/api/v1/state/<device_id>, X-Device-Key 헤더
#pragma once

#include "esp_err.h"

// 전송에 성공하면 ESP_OK와 HTTP 상태 코드를 돌려준다. 200이 아니면 서버가 거부한 것이다.
esp_err_t reporter_send(const char *server_url, const char *device_id, const char *device_key,
                        const char *json, int *http_status);
