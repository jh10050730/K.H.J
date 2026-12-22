#include "wifi.h"

#include <string.h>

#include "esp_event.h"
#include "esp_log.h"
#include "esp_netif.h"
#include "esp_wifi.h"
#include "freertos/FreeRTOS.h"
#include "freertos/event_groups.h"

static const char *TAG = "WIFI";

#define CONNECTED_BIT BIT0
// 한 네트워크에서 이만큼 연속으로 실패하면 다음 네트워크로 넘어간다.
#define FAILS_BEFORE_SWITCH 3

typedef struct {
    const char *ssid;
    const char *password;
} network_t;

static EventGroupHandle_t s_events;
static network_t s_networks[WIFI_MAX_NETWORKS];
static int s_count;
static int s_current;
static int s_fails;

static void apply_network(int index)
{
    const network_t *net = &s_networks[index];
    wifi_config_t config = {0};
    strncpy((char *)config.sta.ssid, net->ssid, sizeof(config.sta.ssid) - 1);
    strncpy((char *)config.sta.password, net->password, sizeof(config.sta.password) - 1);
    // 비밀번호가 있으면 최소 WPA2를 요구한다. 빈 비밀번호는 개방형 네트워크로 본다.
    config.sta.threshold.authmode = net->password[0] ? WIFI_AUTH_WPA2_PSK : WIFI_AUTH_OPEN;
    ESP_ERROR_CHECK(esp_wifi_set_config(WIFI_IF_STA, &config));
    ESP_LOGI(TAG, "'%s'에 연결 중", net->ssid);
}

static void on_event(void *arg, esp_event_base_t base, int32_t id, void *data)
{
    if (base == WIFI_EVENT && id == WIFI_EVENT_STA_START) {
        esp_wifi_connect();
    } else if (base == WIFI_EVENT && id == WIFI_EVENT_STA_DISCONNECTED) {
        xEventGroupClearBits(s_events, CONNECTED_BIT);
        wifi_event_sta_disconnected_t *event = (wifi_event_sta_disconnected_t *)data;
        s_fails++;
        ESP_LOGW(TAG, "'%s' 연결 실패/끊김 (reason %d, %d번째)", s_networks[s_current].ssid, event->reason, s_fails);
        if (s_count > 1 && s_fails >= FAILS_BEFORE_SWITCH) {
            s_current = (s_current + 1) % s_count;
            s_fails = 0;
            apply_network(s_current);
        }
        esp_wifi_connect();
    } else if (base == IP_EVENT && id == IP_EVENT_STA_GOT_IP) {
        ip_event_got_ip_t *event = (ip_event_got_ip_t *)data;
        s_fails = 0;
        ESP_LOGI(TAG, "'%s' 연결됨, IP " IPSTR, s_networks[s_current].ssid, IP2STR(&event->ip_info.ip));
        xEventGroupSetBits(s_events, CONNECTED_BIT);
    }
}

esp_err_t wifi_start(const char *const ssids[], const char *const passwords[], int count)
{
    // 이름이 빈 칸은 건너뛰고, 적힌 순서대로 번갈아 시도한다.
    s_count = 0;
    for (int i = 0; i < count && s_count < WIFI_MAX_NETWORKS; i++) {
        if (ssids[i] && ssids[i][0]) {
            s_networks[s_count++] = (network_t){ssids[i], passwords[i] ? passwords[i] : ""};
        }
    }
    if (s_count == 0) {
        return ESP_ERR_INVALID_ARG;
    }
    s_current = 0;
    s_fails = 0;

    s_events = xEventGroupCreate();
    ESP_ERROR_CHECK(esp_netif_init());
    ESP_ERROR_CHECK(esp_event_loop_create_default());
    esp_netif_create_default_wifi_sta();

    wifi_init_config_t init = WIFI_INIT_CONFIG_DEFAULT();
    ESP_ERROR_CHECK(esp_wifi_init(&init));
    // 네트워크를 바꿀 때마다 플래시에 쓰지 않도록 설정은 RAM에만 둔다.
    ESP_ERROR_CHECK(esp_wifi_set_storage(WIFI_STORAGE_RAM));
    ESP_ERROR_CHECK(esp_event_handler_instance_register(WIFI_EVENT, ESP_EVENT_ANY_ID, on_event, NULL, NULL));
    ESP_ERROR_CHECK(esp_event_handler_instance_register(IP_EVENT, IP_EVENT_STA_GOT_IP, on_event, NULL, NULL));

    ESP_ERROR_CHECK(esp_wifi_set_mode(WIFI_MODE_STA));
    apply_network(0);
    ESP_ERROR_CHECK(esp_wifi_start());
    for (int i = 1; i < s_count; i++) {
        ESP_LOGI(TAG, "예비 네트워크 %d: '%s'도 번갈아 시도합니다", i + 1, s_networks[i].ssid);
    }
    return ESP_OK;
}

bool wifi_is_connected(void)
{
    return s_events && (xEventGroupGetBits(s_events) & CONNECTED_BIT);
}
