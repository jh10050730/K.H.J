#!/usr/bin/env python3
"""시연용 펌웨어를 Docker로 빌드하고 esptool로 ESP32에 올린 뒤 시리얼 로그를 보여 준다.

Windows에서 ESP-IDF 컴파일러가 막혀 있어도(Smart App Control 등) 쓸 수 있도록
빌드는 Docker 이미지(espressif/idf) 안에서, 업로드와 로그는 Windows의 Python에서 한다.

    python demo_flash.py              # 빌드 → 업로드 → 로그 (Ctrl+C로 끝)
    python demo_flash.py build        # 빌드만 (결과: build/demo/)
    python demo_flash.py flash        # 이미 빌드한 것을 업로드 → 로그
    python demo_flash.py monitor      # 로그만 (보드를 한 번 재시작해 처음부터 보여 준다)
    python demo_flash.py flash --port COM5

필요한 것: Docker Desktop, `python -m pip install --user esptool` (pyserial 포함),
값을 채운 sdkconfig.demo (sdkconfig.demo.example 참고).
"""
import argparse
import os
import re
import subprocess
import sys
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
CONFIG = HERE / "sdkconfig.demo"
OUT = HERE / "build" / "demo"
IMAGE = "espressif/idf:v5.2.5"
BAUD_FLASH = 460800
BAUD_MONITOR = 115200
# ESP32 개발보드에 흔한 USB-시리얼 칩: CP210x, CH340/CH9102, FTDI, ESP32 내장 USB
KNOWN_VIDS = {0x10C4, 0x1A86, 0x0403, 0x303A}
PLACEHOLDERS = {"", "와이파이 이름", "와이파이 비밀번호"}


def fail(message):
    print(f"\n[중단] {message}")
    sys.exit(1)


def read_config():
    if not CONFIG.exists():
        fail(f"{CONFIG.name}이 없습니다. sdkconfig.demo.example을 복사해 Wi-Fi와 장치 키를 채우세요.")
    text = CONFIG.read_text(encoding="utf-8-sig")
    values = dict(re.findall(r'^(CONFIG_KHJ_\w+)="(.*)"\s*$', text, re.M))
    for key in ("CONFIG_KHJ_WIFI_SSID", "CONFIG_KHJ_DEVICE_ID", "CONFIG_KHJ_DEVICE_KEY"):
        if values.get(key, "") in PLACEHOLDERS:
            fail(f"{CONFIG.name}의 {key} 값을 채우세요.")
    # 비밀값은 출력하지 않는다. 와이파이 이름과 장치 ID만 보여 준다.
    nets = [values["CONFIG_KHJ_WIFI_SSID"]]
    if values.get("CONFIG_KHJ_WIFI_SSID2"):
        nets.append(values["CONFIG_KHJ_WIFI_SSID2"])
    print(f"설정: 장치 {values['CONFIG_KHJ_DEVICE_ID']}, 와이파이 {' → '.join(repr(n) for n in nets)}, "
          f"서버 {values.get('CONFIG_KHJ_SERVER_URL', '(기본값)')}")


def docker_ready():
    try:
        return subprocess.run(["docker", "info"], capture_output=True, timeout=30).returncode == 0
    except (OSError, subprocess.TimeoutExpired):
        return False


def ensure_docker():
    if docker_ready():
        return
    candidates = [
        Path(os.environ.get("LOCALAPPDATA", "")) / "Programs" / "DockerDesktop" / "Docker Desktop.exe",
        Path(os.environ.get("ProgramFiles", r"C:\Program Files")) / "Docker" / "Docker" / "Docker Desktop.exe",
    ]
    exe = next((p for p in candidates if p.exists()), None)
    if exe is None:
        fail("Docker가 실행 중이 아니고 Docker Desktop도 찾지 못했습니다. Docker Desktop을 켜고 다시 실행하세요.")
    print("Docker Desktop을 켜는 중... (최대 3분)")
    subprocess.Popen([str(exe)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    deadline = time.time() + 180
    while time.time() < deadline:
        time.sleep(5)
        if docker_ready():
            return
    fail("Docker가 3분 안에 준비되지 않았습니다. Docker Desktop 창을 확인하세요.")


def build():
    read_config()
    ensure_docker()
    # Windows 폴더를 그대로 빌드하면 아주 느리므로 컨테이너 안으로 복사해 빌드하고 결과만 꺼낸다.
    script = " && ".join([
        "set -e",
        "mkdir -p /work",
        "tar -C /src --exclude=./build -cf - . | tar -C /work -xf -",
        "cd /work",
        "rm -f sdkconfig",
        "idf.py -D 'SDKCONFIG_DEFAULTS=sdkconfig.defaults;sdkconfig.demo' build",
        "rm -rf /src/build/demo",
        "mkdir -p /src/build/demo/bootloader /src/build/demo/partition_table",
        "cp build/flash_args build/*.bin /src/build/demo/",
        "cp build/bootloader/bootloader.bin /src/build/demo/bootloader/",
        "cp build/partition_table/partition-table.bin /src/build/demo/partition_table/",
    ])
    print(f"빌드 중 ({IMAGE}, 처음에는 3~5분)...")
    started = time.time()
    result = subprocess.run(["docker", "run", "--rm", "-v", f"{HERE}:/src", IMAGE, "bash", "-c", script])
    if result.returncode != 0:
        fail("빌드 실패. 위 로그를 확인하세요.")
    print(f"빌드 완료 ({time.time() - started:.0f}초): {OUT}")


def find_port(requested):
    try:
        from serial.tools import list_ports
    except ImportError:
        fail("pyserial이 없습니다. `python -m pip install --user esptool`을 실행하세요.")
    ports = list(list_ports.comports())
    if requested:
        return requested
    boards = [p for p in ports if p.vid in KNOWN_VIDS]
    if not boards:
        boards = [p for p in ports if "BTHENUM" not in (p.hwid or "").upper()]
    if len(boards) == 1:
        port = boards[0]
        print(f"보드 포트: {port.device} ({port.description})")
        return port.device
    listing = "\n".join(f"  {p.device}  {p.description}" for p in ports) or "  (없음)"
    if not boards:
        fail("ESP32를 찾지 못했습니다. 데이터 전송이 되는 USB 케이블로 꽂았는지, "
             "USB 드라이버(CP210x 또는 CH340)가 설치됐는지 확인하세요.\n현재 포트:\n" + listing)
    fail("보드로 보이는 포트가 여러 개입니다. --port COM? 로 골라 주세요.\n현재 포트:\n" + listing)


def flash(port):
    flash_args = OUT / "flash_args"
    if not flash_args.exists():
        fail("빌드 결과가 없습니다. 먼저 `python demo_flash.py build`를 실행하세요.")
    args = flash_args.read_text().split()
    cmd = [sys.executable, "-m", "esptool", "--chip", "esp32", "-p", port, "-b", str(BAUD_FLASH),
           "--before", "default_reset", "--after", "hard_reset", "write_flash", *args]
    print("ESP32에 올리는 중...")
    if subprocess.run(cmd, cwd=OUT).returncode != 0:
        fail("업로드 실패. 보드의 BOOT 버튼을 누른 채로 다시 실행해 보세요. "
             "esptool이 없다면 `python -m pip install --user esptool`.")
    print("업로드 완료.")


def monitor(port, reset=True):
    import serial

    ser = serial.Serial()
    ser.port = port
    ser.baudrate = BAUD_MONITOR
    ser.timeout = 0.2
    # 포트를 열 때 DTR/RTS가 보드를 리셋하거나 다운로드 모드로 넣지 않도록 먼저 내려 둔다.
    ser.dtr = False
    ser.rts = False
    try:
        ser.open()
    except serial.SerialException as error:
        fail(f"{port}를 열지 못했습니다: {error}\n다른 프로그램(시리얼 모니터 등)이 포트를 쓰고 있지 않은지 확인하세요.")
    if reset:
        ser.rts = True  # EN을 잠깐 내려 재시작
        time.sleep(0.1)
        ser.rts = False
    print(f"--- {port} 로그 (Ctrl+C로 끝) ---")
    buffer = b""
    try:
        while True:
            buffer += ser.read(512)
            *lines, buffer = buffer.split(b"\n")
            for line in lines:
                print(line.decode("utf-8", errors="replace").rstrip("\r"), flush=True)
    except KeyboardInterrupt:
        print("\n--- 로그 끝 ---")
    finally:
        ser.close()


def main():
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    parser = argparse.ArgumentParser(description="시연용 ESP32 펌웨어 빌드·업로드·로그")
    parser.add_argument("action", nargs="?", default="all", choices=["all", "build", "flash", "monitor"])
    parser.add_argument("--port", help="ESP32 포트 (예: COM5). 생략하면 자동으로 찾는다")
    options = parser.parse_args()

    if options.action in ("all", "build"):
        build()
    if options.action in ("all", "flash", "monitor"):
        port = find_port(options.port)
        if options.action != "monitor":
            flash(port)
        # 처음 부팅 로그(Wi-Fi 연결 등)부터 보이도록 로그를 열면서 한 번 재시작한다.
        monitor(port)


if __name__ == "__main__":
    main()
