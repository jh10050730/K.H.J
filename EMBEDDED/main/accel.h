// 가속도(진동) 센서: MPU6050(GY-521 등) 또는 ADXL345. I2C로 연결된 쪽을 자동으로 찾는다.
//   MPU6050: 주소 0x68(AD0=GND) / 0x69(AD0=3.3V), ±2g
//   ADXL345: 주소 0x53(SDO=GND) / 0x1D(SDO=3.3V), ±2g full resolution
// menuconfig "Accelerometer"에서 한 종류로 고정할 수도 있다.
#pragma once

#include "esp_err.h"

// 센서를 찾아 100 Hz, ±2g로 설정한다. 이미 설정돼 있으면 아무것도 하지 않는다.
esp_err_t accel_init(int sda_gpio, int scl_gpio);

// 가속도(g). 실패하면 다음 accel_init에서 다시 찾는다.
esp_err_t accel_read_g(float xyz[3]);

// 찾은 센서 이름("MPU6050", "ADXL345"). 못 찾았으면 "가속도 센서".
const char *accel_name(void);
