#include "accel.h"

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#include "driver/i2c_master.h"
#include "esp_log.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "sdkconfig.h"

static const char *TAG = "ACCEL";

#define TIMEOUT_MS 50

typedef enum { KIND_NONE, KIND_MPU6050, KIND_ADXL345 } accel_kind_t;

typedef struct {
    accel_kind_t kind;
    uint8_t address;
} candidate_t;

// 찾아볼 순서. Notion 명세의 기본 센서는 MPU6050, 기획서/구매 목록에는 ADXL345가 있어 둘 다 지원한다.
static const candidate_t CANDIDATES[] = {
#if defined(CONFIG_KHJ_ACCEL_AUTO) || defined(CONFIG_KHJ_ACCEL_MPU6050)
    {KIND_MPU6050, 0x68},
    {KIND_MPU6050, 0x69},
#endif
#if defined(CONFIG_KHJ_ACCEL_AUTO) || defined(CONFIG_KHJ_ACCEL_ADXL345)
    {KIND_ADXL345, 0x53},
    {KIND_ADXL345, 0x1D},
#endif
};

// MPU6050 레지스터
#define MPU_SMPLRT_DIV 0x19
#define MPU_CONFIG 0x1A
#define MPU_ACCEL_CONFIG 0x1C
#define MPU_ACCEL_XOUT_H 0x3B
#define MPU_PWR_MGMT_1 0x6B
#define MPU_WHO_AM_I 0x75
#define MPU_G_PER_LSB (1.0f / 16384.0f)  // ±2g

// ADXL345 레지스터
#define ADXL_DEVID 0x00
#define ADXL_BW_RATE 0x2C
#define ADXL_POWER_CTL 0x2D
#define ADXL_DATA_FORMAT 0x31
#define ADXL_DATAX0 0x32
#define ADXL_DEVID_VALUE 0xE5
#define ADXL_G_PER_LSB 0.0039f  // full resolution: 3.9 mg/LSB

static i2c_master_bus_handle_t s_bus;
static i2c_master_dev_handle_t s_dev;
static accel_kind_t s_kind = KIND_NONE;
static bool s_ready;

static esp_err_t write_reg(uint8_t reg, uint8_t value)
{
    uint8_t data[2] = {reg, value};
    return i2c_master_transmit(s_dev, data, sizeof(data), TIMEOUT_MS);
}

static esp_err_t read_regs(uint8_t reg, uint8_t *out, size_t len)
{
    return i2c_master_transmit_receive(s_dev, &reg, 1, out, len, TIMEOUT_MS);
}

static bool mpu_id_ok(uint8_t id)
{
    // 0x68: MPU6050. 호환 칩(MPU6500 0x70, MPU9250 0x71/0x73, 일부 복제품 0x72/0x98)도 같은 레지스터를 쓴다.
    return id == 0x68 || id == 0x70 || id == 0x71 || id == 0x72 || id == 0x73 || id == 0x98;
}

static esp_err_t configure(accel_kind_t kind)
{
    esp_err_t err;
    uint8_t id = 0;
    if (kind == KIND_MPU6050) {
        if ((err = read_regs(MPU_WHO_AM_I, &id, 1)) != ESP_OK) return err;
        if (!mpu_id_ok(id)) return ESP_ERR_NOT_FOUND;
        if ((err = write_reg(MPU_PWR_MGMT_1, 0x01)) != ESP_OK) return err;  // 절전 해제, 자이로 X 클럭
        vTaskDelay(pdMS_TO_TICKS(10));
        if ((err = write_reg(MPU_CONFIG, 0x03)) != ESP_OK) return err;      // 저역 통과 필터 약 44 Hz
        if ((err = write_reg(MPU_SMPLRT_DIV, 9)) != ESP_OK) return err;     // 1 kHz / (1+9) = 100 Hz
        return write_reg(MPU_ACCEL_CONFIG, 0x00);                            // ±2g
    }
    if ((err = read_regs(ADXL_DEVID, &id, 1)) != ESP_OK) return err;
    if (id != ADXL_DEVID_VALUE) return ESP_ERR_NOT_FOUND;
    if ((err = write_reg(ADXL_DATA_FORMAT, 0x08)) != ESP_OK) return err;  // FULL_RES, ±2g
    if ((err = write_reg(ADXL_BW_RATE, 0x0A)) != ESP_OK) return err;      // 100 Hz
    return write_reg(ADXL_POWER_CTL, 0x08);                                // 측정 모드
}

static void drop_device(void)
{
    if (s_dev) {
        i2c_master_bus_rm_device(s_dev);
        s_dev = NULL;
    }
}

static esp_err_t try_candidate(const candidate_t *c)
{
    i2c_device_config_t dev_config = {
        .dev_addr_length = I2C_ADDR_BIT_LEN_7,
        .device_address = c->address,
        .scl_speed_hz = 400000,
    };
    esp_err_t err = i2c_master_bus_add_device(s_bus, &dev_config, &s_dev);
    if (err != ESP_OK) {
        s_dev = NULL;
        return err;
    }
    err = configure(c->kind);
    if (err != ESP_OK) {
        drop_device();
    }
    return err;
}

esp_err_t accel_init(int sda_gpio, int scl_gpio)
{
    if (s_ready) {
        return ESP_OK;
    }
    if (s_bus == NULL) {
        i2c_master_bus_config_t bus_config = {
            .i2c_port = I2C_NUM_0,
            .sda_io_num = sda_gpio,
            .scl_io_num = scl_gpio,
            .clk_source = I2C_CLK_SRC_DEFAULT,
            .glitch_ignore_cnt = 7,
            .flags.enable_internal_pullup = true,
        };
        esp_err_t err = i2c_new_master_bus(&bus_config, &s_bus);
        if (err != ESP_OK) {
            s_bus = NULL;
            return err;
        }
    }

    // 이전에 찾은 센서가 있으면 그것부터 다시 설정해 본다(잠깐 접촉 불량이었을 때).
    if (s_dev && configure(s_kind) == ESP_OK) {
        s_ready = true;
        return ESP_OK;
    }
    drop_device();
    for (size_t i = 0; i < sizeof(CANDIDATES) / sizeof(CANDIDATES[0]); i++) {
        if (try_candidate(&CANDIDATES[i]) == ESP_OK) {
            s_kind = CANDIDATES[i].kind;
            s_ready = true;
            ESP_LOGI(TAG, "%s 초기화 완료 (주소 0x%02x, SDA %d, SCL %d)", accel_name(),
                     CANDIDATES[i].address, sda_gpio, scl_gpio);
            return ESP_OK;
        }
    }
    s_kind = KIND_NONE;
    return ESP_ERR_NOT_FOUND;
}

esp_err_t accel_read_g(float xyz[3])
{
    if (!s_ready) {
        return ESP_ERR_INVALID_STATE;
    }
    uint8_t raw[6];
    esp_err_t err = read_regs(s_kind == KIND_MPU6050 ? MPU_ACCEL_XOUT_H : ADXL_DATAX0, raw, sizeof(raw));
    if (err != ESP_OK) {
        s_ready = false;  // 다음 accel_init에서 다시 설정한다.
        return err;
    }
    for (int i = 0; i < 3; i++) {
        if (s_kind == KIND_MPU6050) {
            int16_t value = (int16_t)((uint16_t)raw[2 * i] << 8 | raw[2 * i + 1]);  // big-endian
            xyz[i] = value * MPU_G_PER_LSB;
        } else {
            int16_t value = (int16_t)((uint16_t)raw[2 * i + 1] << 8 | raw[2 * i]);  // little-endian
            xyz[i] = value * ADXL_G_PER_LSB;
        }
    }
    return ESP_OK;
}

const char *accel_name(void)
{
    switch (s_kind) {
    case KIND_MPU6050: return "MPU6050";
    case KIND_ADXL345: return "ADXL345";
    default: return "가속도 센서";
    }
}
