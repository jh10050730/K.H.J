# K.H.J 건조기 모니터 펌웨어 (ESP32, ESP-IDF)

전류(SCT-013-030)와 진동(ADXL345)으로 건조기 사용 상태를 판정하고, Wi-Fi로 백엔드에 보고합니다.

```
PATCH <서버 주소>/api/v1/state/<장치 ID>
X-Device-Key: <장치 인증키>
Content-Type: application/json

{"state":"used","Vibration":true,"Current":true,
 "V_Data_before":[0.0100,-0.0200,0.9800],"V_Data_After":[0.0300,0.0000,1.0100],"C_Data":"1.666"}
```

## 배선

| 부품 | ESP32 | 비고 |
|---|---|---|
| SCT-013-030 출력 | GPIO34 (ADC1 채널 6) | 바이어스 회로를 거쳐 연결 |
| ADXL345 SDA | GPIO21 | 내부 풀업 사용. 모듈에 풀업이 없으면 4.7kΩ 추가 |
| ADXL345 SCL | GPIO22 | |
| ADXL345 VCC / GND | 3.3V / GND | SDO는 GND(주소 0x53) |

핀은 `menuconfig`에서 바꿀 수 있습니다. 팀 Notion의 핀맵과 다르면 그쪽에 맞추세요.

## 설정

```bash
idf.py set-target esp32
idf.py menuconfig    # → "K.H.J Dryer Monitor"
```

| 항목 | 설명 |
|---|---|
| Wi-Fi SSID / password | 연결할 Wi-Fi |
| Backend base URL | 예: `http://192.168.0.10:8000`(같은 네트워크의 PC), 학교 서버면 그 주소. 끝에 `/` 없이 |
| Device ID | 백엔드에 등록한 장치 ID (`scripts/manage.py add-device`) |
| Device key | 백엔드가 발급한 키 (`POST /api/v1/admin/devices/<id>/key` 또는 `manage.py rotate-key`) |
| 전류·진동 임계값 | 실제 건조기에서 로그를 보고 보정 (기본 500 mA, 30 mg) |
| 시작/일시정지/종료 확인 시간 | 기본 10초 / 10초 / 60초 |
| Heartbeat interval | 상태가 그대로여도 이 간격으로 보고 (기본 10초, 서버 오프라인 판정 120초보다 짧게) |

Wi-Fi 비밀번호와 장치 키는 `sdkconfig`에만 저장되고, `sdkconfig`는 `.gitignore`에 있어 Git에 올라가지 않습니다. 저장소에는 비밀값이 없는 `sdkconfig.defaults`만 있습니다.

## 빌드와 업로드

```bash
idf.py build
idf.py -p COM3 flash monitor   # 포트는 장치 관리자에서 확인
```

ESP-IDF v5.2 이상이 필요합니다(I2C 새 드라이버 `driver/i2c_master.h`). v5.2.5와 v6.3에서 경고 없이 빌드되는 것을 확인했고, VS Code devcontainer(`espressif/idf`)에서도 빌드됩니다.

Wi-Fi와 TLS를 넣으면 펌웨어가 약 1MB라서, `sdkconfig.defaults`에서 4MB 플래시와 1.5MB 앱 영역(`PARTITION_TABLE_SINGLE_APP_LARGE`)을 씁니다. 일반 ESP32 개발보드(4MB)는 그대로 쓰면 되고, 2MB 보드라면 그 두 줄을 지우세요.

## 판정 방식

2초마다 진동 1초(100회)와 전류 0.2초(1000회)를 측정합니다.

- **used:** 전류와 진동이 함께 감지된 상태가 시작 확인 시간(10초) 동안 이어지면
- **paused:** 가동 중 감지가 일시정지 유예 시간(10초) 넘게 끊기면
- **not_used:** 가동 중 감지가 종료 확인 시간(60초) 넘게 끊기면. 서버가 가동 시간으로 `completed`(40분 이상) 또는 `stopped`(40분 미만)를 판정합니다.
- **error:** 센서를 읽지 못하면 즉시. `sensor_error`에 이유를 담습니다. 가속도 센서는 다음 측정 때 다시 연결을 시도합니다.

상태가 바뀌는 중(확인 시간 대기)에는 보고하지 않습니다. 서버는 `used`에 전류·진동이 없거나 `not_used`에 둘 다 있으면 `422`로 거부하기 때문입니다. 보고가 실패하면(네트워크 오류, 401 등) 다음 측정에서 다시 보냅니다. 401은 장치 키, 404는 장치 등록을 확인하라는 로그가 나옵니다.

## 테스트 (PC, 하드웨어 불필요)

판정과 JSON 생성(`main/dryer_state.c`)은 ESP-IDF에 의존하지 않아 PC에서 테스트할 수 있습니다.

```bash
cd test/host
gcc -std=c11 -Wall -Wextra -Werror -I../../main ../../main/dryer_state.c test_dryer_state.c -lm -o test_dryer_state
./test_dryer_state          # 단위 테스트
./test_dryer_state json     # 보낼 수 있는 JSON 예시 출력
```
