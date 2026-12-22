# K.H.J 건조기 모니터 펌웨어 (ESP32, ESP-IDF)

전류(SCT-013-030)와 진동(MPU6050 또는 ADXL345)으로 건조기 사용 상태를 판정하고, Wi-Fi로 백엔드에 보고합니다.
팀 Notion 기능명세서 FNC-EMB-01·02·03·05를 구현했습니다(FNC-EMB-04 문 열림 감지는 명세에서 '보류').

```
PATCH <서버 주소>/api/v1/state/<장치 ID>
X-Device-Key: <장치 인증키>
Content-Type: application/json

{"state":"used","Vibration":true,"Current":true,
 "V_Data_before":[0.0100,-0.0200,0.9800],"V_Data_After":[0.0300,0.0000,1.0100],"C_Data":"1.666",
 "measured_at":"2026-11-29T06:00:00Z"}
```

## 배선

| 부품 | ESP32 | 비고 |
|---|---|---|
| SCT-013-030 출력 | GPIO34 (ADC1 채널 6) | 바이어스 회로를 거쳐 연결 |
| 가속도 센서 SDA | GPIO21 | 내부 풀업 사용. 모듈에 풀업이 없으면 4.7kΩ 추가 |
| 가속도 센서 SCL | GPIO22 | |
| 가속도 센서 VCC / GND | 3.3V / GND | |
| MPU6050 AD0 | GND | 주소 0x68 (3.3V면 0x69) |
| ADXL345 SDO / CS | GND / 3.3V | 주소 0x53 (SDO 3.3V면 0x1D) |

가속도 센서는 MPU6050(GY-521)과 ADXL345 중 연결된 것을 자동으로 찾습니다(Notion 명세는 MPU6050, 기획서·구매 목록은 ADXL345). `menuconfig`의 "Accelerometer"에서 한 종류로 고정할 수 있습니다.

핀은 `menuconfig`에서 바꿀 수 있습니다. 팀 Notion 임베디드 페이지의 핀맵(이미지)과 다르면 그쪽에 맞추세요.

## 설정

```bash
idf.py set-target esp32
idf.py menuconfig    # → "K.H.J Dryer Monitor"
```

| 항목 | 설명 |
|---|---|
| Wi-Fi SSID / password | 연결할 Wi-Fi |
| Backup Wi-Fi SSID / password (2~4) | 예비 Wi-Fi 최대 3개(선택). 한 곳에 3번 연속 실패하면 다음 것으로 돌아가며 시도 (예: 시연장 Wi-Fi + 교실 Wi-Fi + 휴대폰 핫스팟) |
| Backend base URL | 기본값 `https://khj-backend.onrender.com`(Render). 로컬 시험은 `http://192.168.0.10:8000`처럼. 끝에 `/` 없이 |
| Device ID | 백엔드에 등록한 장치 ID (`scripts/manage.py add-device`) |
| Device key | 백엔드가 발급한 키 (`POST /api/v1/admin/devices/<id>/key` 또는 `manage.py rotate-key`) |
| 전류 센서 사용 | 끄면(`CONFIG_KHJ_CURRENT_SENSOR_ENABLED=n`) 전류는 읽지 않고 진동만으로 판정합니다. 전류 센서 배선이 불안정할 때 시연용 |
| 전류·진동 임계값 | 실제 건조기에서 로그를 보고 보정 (기본 2000 mA, 30 mg — 대기 잡음 약 0.5 A, 건조기 가동 4~10 A) |
| 시작/일시정지/종료 확인 시간 | 기본 10초 / 10초 / 60초 |
| Sensor read failures before error | 센서 읽기가 이 횟수만큼 연속 실패하면 `error` (기본 3회, 1초 간격 재시도) |
| NTP server | 측정 시각용 시간 서버 (기본 `pool.ntp.org`) |
| Heartbeat interval | 상태가 그대로여도 이 간격으로 보고 (기본 10초, 서버 오프라인 판정 120초보다 짧게) |
| Demo button GPIO | 시연 버튼 (기본 GPIO0 = 보드의 BOOT 버튼, `-1`이면 끔). 아래 "시연" 참고 |
| Status LED GPIO | 상태 LED (기본 GPIO2 = DevKit V1 파란 LED, `-1`이면 끔) |

Wi-Fi 비밀번호와 장치 키는 `sdkconfig`에만 저장되고, `sdkconfig`는 `.gitignore`에 있어 Git에 올라가지 않습니다. 저장소에는 비밀값이 없는 `sdkconfig.defaults`만 있습니다.

## 빌드와 업로드

```bash
idf.py build
idf.py -p COM3 flash monitor   # 포트는 장치 관리자에서 확인
```

ESP-IDF v5.2 이상이 필요합니다(I2C 새 드라이버 `driver/i2c_master.h`). v5.2.5와 v6.3에서 경고 없이 빌드되는 것을 확인했고, VS Code devcontainer(`espressif/idf`)에서도 빌드됩니다.

Wi-Fi와 TLS를 넣으면 펌웨어가 약 1MB라서, `sdkconfig.defaults`에서 4MB 플래시와 1.5MB 앱 영역(`PARTITION_TABLE_SINGLE_APP_LARGE`)을 씁니다. 일반 ESP32 개발보드(4MB)는 그대로 쓰면 되고, 2MB 보드라면 그 두 줄을 지우세요.

## 판정 방식

1초마다 진동 0.5초(50회)와 전류 0.2초(1000회)를 측정합니다.

전류 센서를 끄면 아래의 "전류와 진동"은 "진동"만 뜻합니다.

- **used:** 전류와 진동이 함께 감지된 상태가 시작 확인 시간(10초) 동안 이어지면
- **paused:** 가동 중 감지가 일시정지 유예 시간(10초) 넘게 끊기면
- **not_used:** 가동 중 감지가 종료 확인 시간(60초) 넘게 끊기면. 서버가 가동 시간으로 `completed`(40분 이상) 또는 `stopped`(40분 미만)를 판정합니다.
- **error:** 센서 읽기가 연속으로 실패하면(기본 3회). 그 전에는 이전 상태를 유지하며 다시 읽습니다. `sensor_error`에 이유를 담고, 가속도 센서는 다음 측정 때 다시 연결을 시도합니다.

상태가 바뀌는 중(확인 시간 대기, 센서 재시도)에는 보고하지 않습니다. 서버는 `used`에 전류·진동이 없거나 `not_used`에 둘 다 있으면 `422`로 거부하기 때문입니다.

## 이상값 처리

- **진동:** 측정 구간에서 중앙값과 크게 차이 나는 순간 튐 값(문을 툭 친 충격 등)은 빼고 진동 세기(표준편차)를 계산합니다(Hampel 필터). 실제 진동은 빠지지 않습니다.
- **전류:** 0~35A(SCT-013-030을 3.3V ADC로 잴 수 있는 한계)를 벗어나면 측정값으로 쓰지 않고 읽기 실패로 처리합니다. 계속되면 `error`("전류값이 측정 범위를 벗어남")가 됩니다.

## 시연 (ESP32 한 대)

제1세탁실 M1(`r1-left-1f-01`)에 ESP32 한 대를 연결해 앱에서 실제로 상태가 바뀌는 것을 보여 줍니다. 센서가 있으면 센서로 판정하고, 센서가 애매하거나 없을 때는 **BOOT 버튼**으로 시작/정지를 직접 보낼 수 있습니다.

1. **장치 키 받기 (학교 서버, 한 번만)**
   ```bash
   cd /srv/khj-backend && docker compose exec -T api python scripts/manage.py rotate-key r1-left-1f-01
   ```
   출력된 키를 아래 설정에 넣습니다. 다시 실행하면 키가 바뀌어 예전 키는 쓸 수 없습니다.
2. **설정과 업로드**
   ```bash
   copy sdkconfig.demo.example sdkconfig.demo     # Wi-Fi, 장치 키를 채운다 (Git에 안 올라감)
   python demo_flash.py                            # Docker로 빌드 → ESP32에 업로드 → 로그 (Ctrl+C로 끝)
   ```
   `demo_flash.py`는 빌드를 Docker(`espressif/idf:v5.2.5`) 안에서 하므로 ESP-IDF를 설치하지 않아도 되고,
   Windows에서 컴파일러가 막혀 있어도(Smart App Control) 됩니다. 필요한 것은 Docker Desktop과
   `python -m pip install --user esptool`뿐입니다. 포트는 자동으로 찾고, 여러 개면 `--port COM5`로 고릅니다.
   `build`, `flash`, `monitor`로 단계만 따로 실행할 수도 있습니다.

   ESP-IDF가 동작하는 환경이라면 직접 빌드해도 됩니다.
   ```bash
   del sdkconfig                                   # 예전 설정이 있으면 지운다
   idf.py -D "SDKCONFIG_DEFAULTS=sdkconfig.defaults;sdkconfig.demo" build
   idf.py -p COM3 flash monitor
   ```
   모니터에 `서버에 보냄: not_used (HTTP 200)`이 보이고, 앱 지도의 제1세탁실 M1이 회색('통신 안 됨')에서 초록('사용 가능')으로 바뀌면 연결된 것입니다.
3. **버튼과 LED**

   | 조작 | 동작 |
   |---|---|
   | BOOT 짧게 누름 (멈춰 있을 때) | `used` 보고 → 앱에 '사용 중' |
   | BOOT 짧게 누름 (돌고 있을 때) | `not_used` 보고 → 서버가 가동 시간으로 판정 |
   | BOOT 2초 누름 | 버튼 상태를 풀고 센서 판정으로 돌아감 |

   - 버튼으로 시작하면 센서와 관계없이 다시 누를 때까지 `used`입니다.
   - 버튼으로 정지하면 건조기가 아직 흔들려도 `not_used`를 유지하다가, 센서도 멈췄다고 보면 자동으로 센서 판정으로 돌아갑니다.
   - 누른 뒤 약 1~2초 안에 서버로 보냅니다.
   - LED: 켜짐 = 작동 중, 천천히 깜빡임 = 일시 정지, 빠르게 깜빡임 = 센서 오류, 꺼짐 = 사용 안 함.
4. **알림 보여 주기**: 앱에서 M1에 '알림 신청'을 한 뒤 정지하면 푸시가 옵니다. 완료 기준은 실제와 같은 **40분**이라, 40분 전에 멈추면 '작동 중단', 40분 넘게 돌고 멈추면 '건조 완료' 알림입니다.
5. 서버의 시연 스크립트(`scripts/demo.py --server seed/run`)는 장치 키가 있는 건조기(실제 센서)는 건드리지 않습니다. 다른 25대는 흉내 내고 M1만 실제 ESP32로 보여 줄 수 있습니다.

## 서버 송신

- 상태가 바뀔 때마다 보고를 **대기열(최대 32건)**에 넣고, 오래된 것부터 보냅니다. 서버가 `200`으로 받은 것만 대기열에서 뺍니다.
- Wi-Fi가 끊기거나 서버가 응답하지 않으면 보관했다가 연결되면 이어서 보냅니다. 401(장치 키)·404(장치 미등록)·5xx도 설정을 고칠 때까지 보관합니다. 422(내용 거부)만 버립니다.
- 상태가 그대로면 대기열이 비어 있을 때 Heartbeat 간격(10초)마다 현재 상태를 보냅니다.
- 시각 동기화(SNTP)가 되면 각 보고에 **측정 시각 `measured_at`**을 붙입니다. 늦게 보낸 보고도 측정 시각으로 가동 시간이 계산되고, 같은 보고를 다시 보내도 서버에 중복 기록되지 않습니다. 시각을 모르면(NTP 차단 등) 측정 시각 없이 최신 상태 하나만 보관합니다.

## 테스트 (PC, 하드웨어 불필요)

판정·이상값 처리·JSON 생성(`main/dryer_state.c`)과 전송 대기열(`main/report_queue.c`)은 ESP-IDF에 의존하지 않아 PC에서 테스트할 수 있습니다.

```bash
cd test/host
gcc -std=c11 -Wall -Wextra -Werror -I../../main ../../main/dryer_state.c ../../main/report_queue.c \
    test_dryer_state.c -lm -o test_dryer_state
./test_dryer_state          # 단위 테스트
./test_dryer_state json     # 보낼 수 있는 JSON 예시 출력
```
