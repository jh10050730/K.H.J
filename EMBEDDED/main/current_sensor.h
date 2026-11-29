// SCT-013-030 전류 센서 (ADC1, DC 바이어스를 뺀 RMS)
#pragma once

#include "esp_err.h"

esp_err_t current_sensor_init(int adc1_channel);
esp_err_t current_sensor_read_amps(double *amps_rms);
