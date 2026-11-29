#include "adxl345.h"

#include <stdbool.h>
#include <stdint.h>

#include "driver/i2c_master.h"
#include "esp_log.h"

static const char *TAG = "ADXL345";

#define ADXL345_ADDR 0x53
#define REG_DEVID 0x00
#define REG_BW_RATE 0x2C
#define REG_POWER_CTL 0x2D
#define REG_DATA_FORMAT 0x31
#define REG_DATAX0 0x32
#define DEVID_VALUE 0xE5
#define G_PER_LSB 0.0039f  // full resolution: 3.9 mg/LSB
#define TIMEOUT_MS 50

static i2c_master_bus_handle_t s_bus;
static i2c_master_dev_handle_t s_dev;
static bool s_ready;

static esp_err_t write_reg(uint8_t reg, uint8_t value)
{
    uint8_t data[2] = {reg, value};
    return i2c_master_transmit(s_dev, data, sizeof(data), TIMEOUT_MS);
}

esp_err_t adxl345_init(int sda_gpio, int scl_gpio)
{
    esp_err_t err;
    if (s_bus == NULL) {
        i2c_master_bus_config_t bus_config = {
            .i2c_port = I2C_NUM_0,
            .sda_io_num = sda_gpio,
            .scl_io_num = scl_gpio,
            .clk_source = I2C_CLK_SRC_DEFAULT,
            .glitch_ignore_cnt = 7,
            .flags.enable_internal_pullup = true,
        };
        err = i2c_new_master_bus(&bus_config, &s_bus);
        if (err != ESP_OK) {
            s_bus = NULL;
            return err;
        }
    }
    if (s_dev == NULL) {
        i2c_device_config_t dev_config = {
            .dev_addr_length = I2C_ADDR_BIT_LEN_7,
            .device_address = ADXL345_ADDR,
            .scl_speed_hz = 400000,
        };
        err = i2c_master_bus_add_device(s_bus, &dev_config, &s_dev);
        if (err != ESP_OK) {
            s_dev = NULL;
            return err;
        }
    }

    s_ready = false;
    uint8_t reg = REG_DEVID;
    uint8_t id = 0;
    err = i2c_master_transmit_receive(s_dev, &reg, 1, &id, 1, TIMEOUT_MS);
    if (err != ESP_OK) {
        return err;
    }
    if (id != DEVID_VALUE) {
        ESP_LOGW(TAG, "예상하지 못한 DEVID 0x%02x", id);
        return ESP_ERR_NOT_FOUND;
    }
    if ((err = write_reg(REG_DATA_FORMAT, 0x08)) != ESP_OK) return err;  // FULL_RES, ±2g
    if ((err = write_reg(REG_BW_RATE, 0x0A)) != ESP_OK) return err;      // 100 Hz
    if ((err = write_reg(REG_POWER_CTL, 0x08)) != ESP_OK) return err;    // 측정 모드
    s_ready = true;
    ESP_LOGI(TAG, "ADXL345 초기화 완료 (SDA %d, SCL %d)", sda_gpio, scl_gpio);
    return ESP_OK;
}

esp_err_t adxl345_read_g(float xyz[3])
{
    if (!s_ready) {
        return ESP_ERR_INVALID_STATE;
    }
    uint8_t reg = REG_DATAX0;
    uint8_t raw[6];
    esp_err_t err = i2c_master_transmit_receive(s_dev, &reg, 1, raw, sizeof(raw), TIMEOUT_MS);
    if (err != ESP_OK) {
        s_ready = false;  // 다음 측정에서 다시 초기화한다.
        return err;
    }
    for (int i = 0; i < 3; i++) {
        int16_t value = (int16_t)((uint16_t)raw[2 * i + 1] << 8 | raw[2 * i]);
        xyz[i] = value * G_PER_LSB;
    }
    return ESP_OK;
}
