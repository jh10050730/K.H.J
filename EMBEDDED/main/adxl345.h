// ADXL345 가속도 센서 (I2C 0x53, ±2g full resolution)
#pragma once

#include "esp_err.h"

esp_err_t adxl345_init(int sda_gpio, int scl_gpio);
esp_err_t adxl345_read_g(float xyz[3]);
