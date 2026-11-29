#include "reporter.h"

#include <stdio.h>
#include <string.h>

#include "esp_http_client.h"
#include "esp_log.h"
#include "sdkconfig.h"
#ifdef CONFIG_MBEDTLS_CERTIFICATE_BUNDLE
#include "esp_crt_bundle.h"
#endif

static const char *TAG = "REPORT";

esp_err_t reporter_send(const char *server_url, const char *device_id, const char *device_key,
                        const char *json, int *http_status)
{
    char url[256];
    int n = snprintf(url, sizeof(url), "%s/api/v1/state/%s", server_url, device_id);
    if (n < 0 || (size_t)n >= sizeof(url)) {
        return ESP_ERR_INVALID_SIZE;
    }

    esp_http_client_config_t config = {
        .url = url,
        .method = HTTP_METHOD_PATCH,
        .timeout_ms = 5000,
#ifdef CONFIG_MBEDTLS_CERTIFICATE_BUNDLE
        .crt_bundle_attach = esp_crt_bundle_attach,  // https 서버 인증서 검증
#endif
    };
    esp_http_client_handle_t client = esp_http_client_init(&config);
    if (client == NULL) {
        return ESP_ERR_NO_MEM;
    }
    esp_http_client_set_header(client, "Content-Type", "application/json");
    esp_http_client_set_header(client, "X-Device-Key", device_key);
    esp_http_client_set_post_field(client, json, (int)strlen(json));

    esp_err_t err = esp_http_client_perform(client);
    if (err == ESP_OK) {
        *http_status = esp_http_client_get_status_code(client);
        switch (*http_status) {
        case 200:
            break;
        case 401:
            ESP_LOGE(TAG, "401: 장치 키가 없거나 틀렸습니다. menuconfig의 Device key를 확인하세요.");
            break;
        case 404:
            ESP_LOGE(TAG, "404: 서버에 '%s' 장치가 등록되어 있지 않습니다.", device_id);
            break;
        case 422:
            ESP_LOGE(TAG, "422: 서버가 측정값을 거부했습니다: %s", json);
            break;
        default:
            ESP_LOGW(TAG, "서버 응답 %d", *http_status);
        }
    } else {
        ESP_LOGW(TAG, "전송 실패: %s", esp_err_to_name(err));
    }
    esp_http_client_cleanup(client);
    return err;
}
