
#include <stdio.h>
#include <math.h>

#include "freertos/FreeRTOS.h"
#include "freertos/task.h"

#include "esp_log.h"
#include "esp_err.h"
#include "esp_rom_sys.h"
#include "esp_adc/adc_oneshot.h"

// 로그 태그
static const char *TAG = "CURRENT";

// ADC 설정
#define CURRENT_ADC_CHANNEL ADC_CHANNEL_6
#define SAMPLE_COUNT 1000

// 근사 전압 환산 상수
#define ADC_MAX_VALUE 4095.0
#define ADC_REFERENCE_VOLTAGE 3.3

// SCT-013-030 정격: 30A / 1V
#define CURRENT_PER_VOLT 30.0

void app_main(void)
{
    adc_oneshot_unit_handle_t adc_handle;

    // 1. ADC 유닛 초기화
    adc_oneshot_unit_init_cfg_t init_config = {
        .unit_id = ADC_UNIT_1,
    };

    ESP_ERROR_CHECK(
        adc_oneshot_new_unit(
            &init_config,
            &adc_handle
        )
    );

    // 2. ADC 채널 설정
    adc_oneshot_chan_cfg_t channel_config = {
        .bitwidth = ADC_BITWIDTH_12,
        .atten = ADC_ATTEN_DB_12,
    };

    ESP_ERROR_CHECK(
        adc_oneshot_config_channel(
            adc_handle,
            CURRENT_ADC_CHANNEL,
            &channel_config
        )
    );

    ESP_LOGI(TAG, "SCT-013-030 초기화 완료");

    while (1)
    {
        double sum = 0.0;
        double sum_sq = 0.0;

        int min_raw = 4095;
        int max_raw = 0;

        // 3. ADC 1000회 샘플링
        for (int i = 0; i < SAMPLE_COUNT; i++)
        {
            int raw = 0;

            ESP_ERROR_CHECK(
                adc_oneshot_read(
                    adc_handle,
                    CURRENT_ADC_CHANNEL,
                    &raw
                )
            );

            sum += raw;
            sum_sq += (double)raw * raw;

            if (raw < min_raw) {
                min_raw = raw;
            }

            if (raw > max_raw) {
                max_raw = raw;
            }

            esp_rom_delay_us(200);
        }

        // 4. ADC 평균값
        double mean = sum / SAMPLE_COUNT;

        // 5. DC 바이어스를 제거한 RMS
        double variance =
            (sum_sq / SAMPLE_COUNT) - (mean * mean);

        if (variance < 0.0) {
            variance = 0.0;
        }

        double adc_rms = sqrt(variance);

        // 6. ADC RMS -> 전압 RMS (근사)
        double voltage_rms =
            (adc_rms / ADC_MAX_VALUE)
            * ADC_REFERENCE_VOLTAGE;

        // 7. 전압 RMS -> 전류 RMS (추정)
        double current_rms =
            voltage_rms * CURRENT_PER_VOLT;

        // 8. 로그 출력
        ESP_LOGI(
            TAG,
            "RAW MIN: %d | MAX: %d | AVG: %.1f",
            min_raw,
            max_raw,
            mean
        );

        ESP_LOGI(
            TAG,
            "ADC RMS: %.2f | Voltage RMS: %.4f V",
            adc_rms,
            voltage_rms
        );

        ESP_LOGI(
            TAG,
            "Estimated Current: %.3f A",
            current_rms
        );

        vTaskDelay(pdMS_TO_TICKS(1000));
    }
}