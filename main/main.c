#include <stdio.h>
#include <math.h>

#include "freertos/FreeRTOS.h"
#include "freertos/task.h"

#include "esp_log.h"
#include "esp_adc/adc_oneshot.h"


// 로그에서 어떤 부분에서 출력된 메시지인지 구분하기 위한 TAG
static const char TAG[] = "SCT013";


// ADC 설정
#define CURRENT_ADC_CHANNEL       ADC_CHANNEL_6
#define SAMPLE_COUNT              1000

// ADC 계산에 사용하는 값
#define ADC_MAX_VALUE             4095.0
#define ADC_REFERENCE_VOLTAGE     3.3

// SCT-013-030 : 30A / 1V
#define CURRENT_PER_VOLT          30.0


void app_main(void)
{
    // ADC 관련 변수
    adc_oneshot_unit_handle_t adc_handle;
    adc_oneshot_unit_init_cfg_t init_config = {0};
    adc_oneshot_chan_cfg_t channel_config = {0};

    // 계산에 사용하는 변수
    double sum;
    double sum_square;
    double mean;
    double variance;

    // 측정 결과
    double adc_rms;
    double voltage_rms;
    double current_rms;

    // ADC 원본값과 반복문 변수
    int raw;
    int i;


    // ADC Unit 설정
    init_config.unit_id = ADC_UNIT_1;
    init_config.ulp_mode = ADC_ULP_MODE_DISABLE;

    ESP_ERROR_CHECK(
        adc_oneshot_new_unit(&init_config, &adc_handle)
    );


    // ADC Channel 설정
    channel_config.bitwidth = ADC_BITWIDTH_DEFAULT;
    channel_config.atten = ADC_ATTEN_DB_12;

    ESP_ERROR_CHECK(
        adc_oneshot_config_channel(
            adc_handle,
            CURRENT_ADC_CHANNEL,
            &channel_config
        )
    );


    while (1)
    {
        // 새로운 측정을 시작할 때 값 초기화
        sum = 0.0;
        sum_square = 0.0;
        raw = 0;


        // ADC 값을 SAMPLE_COUNT만큼 측정
        for (i = 0; i < SAMPLE_COUNT; i++)
        {
            ESP_ERROR_CHECK(
                adc_oneshot_read(
                    adc_handle,
                    CURRENT_ADC_CHANNEL,
                    &raw
                )
            );

            sum += raw;
            sum_square += (double)raw * (double)raw;
        }


        // ADC 평균값
        mean = sum / SAMPLE_COUNT;


        // 평균값을 제거한 분산 계산
        variance =
            (sum_square / SAMPLE_COUNT)
            - (mean * mean);


        // 부동소수점 계산 오차로 음수가 나오는 것 방지
        if (variance < 0.0)
        {
            variance = 0.0;
        }


        // ADC RMS 계산
        adc_rms = sqrt(variance);


        // ADC RMS → 전압 RMS
        voltage_rms =
            adc_rms
            * ADC_REFERENCE_VOLTAGE
            / ADC_MAX_VALUE;


        // 전압 RMS → 전류 RMS
        current_rms =
            voltage_rms
            * CURRENT_PER_VOLT;


        ESP_LOGI(
            TAG,
            "ADC Mean = %.1f | ADC RMS = %.1f | Voltage RMS = %.3f V | Current = %.2f A",
            mean,
            adc_rms,
            voltage_rms,
            current_rms
        );


        vTaskDelay(pdMS_TO_TICKS(1000));
    }
}