#include "current_sensor.h"

#include <math.h>

#include "esp_adc/adc_oneshot.h"
#include "esp_log.h"
#include "esp_rom_sys.h"

static const char *TAG = "CURRENT";

#define SAMPLE_COUNT 1000
#define ADC_MAX_VALUE 4095.0
#define ADC_REFERENCE_VOLTAGE 3.3
// SCT-013-030 정격: 30A / 1V
#define CURRENT_PER_VOLT 30.0

static adc_oneshot_unit_handle_t s_adc;
static adc_channel_t s_channel;

esp_err_t current_sensor_init(int adc1_channel)
{
    s_channel = (adc_channel_t)adc1_channel;
    adc_oneshot_unit_init_cfg_t init_config = {
        .unit_id = ADC_UNIT_1,
    };
    esp_err_t err = adc_oneshot_new_unit(&init_config, &s_adc);
    if (err != ESP_OK) {
        return err;
    }
    adc_oneshot_chan_cfg_t channel_config = {
        .bitwidth = ADC_BITWIDTH_12,
        .atten = ADC_ATTEN_DB_12,
    };
    err = adc_oneshot_config_channel(s_adc, s_channel, &channel_config);
    if (err == ESP_OK) {
        ESP_LOGI(TAG, "SCT-013-030 초기화 완료 (ADC1 채널 %d)", adc1_channel);
    }
    return err;
}

esp_err_t current_sensor_read_amps(double *amps_rms)
{
    double sum = 0.0;
    double sum_sq = 0.0;

    // ADC 1000회 샘플링 (약 0.2초)
    for (int i = 0; i < SAMPLE_COUNT; i++) {
        int raw = 0;
        esp_err_t err = adc_oneshot_read(s_adc, s_channel, &raw);
        if (err != ESP_OK) {
            return err;
        }
        sum += raw;
        sum_sq += (double)raw * raw;
        esp_rom_delay_us(200);
    }

    // DC 바이어스를 제거한 RMS → 전압 RMS(근사) → 전류 RMS(추정)
    double mean = sum / SAMPLE_COUNT;
    double variance = (sum_sq / SAMPLE_COUNT) - (mean * mean);
    if (variance < 0.0) {
        variance = 0.0;
    }
    double voltage_rms = (sqrt(variance) / ADC_MAX_VALUE) * ADC_REFERENCE_VOLTAGE;
    *amps_rms = voltage_rms * CURRENT_PER_VOLT;
    return ESP_OK;
}
