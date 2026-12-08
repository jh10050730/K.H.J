"""기숙사 세탁실의 실제 건조기 배치(세탁기는 빼고 건조기만).

배치도(2026-12-05 받은 '세탁실 기기 배치도') 기준:
- 세탁실마다 왼쪽 벽·오른쪽 벽이 있고, 기기는 1층(하단)과 2층(상단)으로 두 단 쌓여 있다.
- 줄 번호(row)는 계단 쪽(안쪽)이 1이고 출입구 쪽으로 갈수록 커진다.

장치 ID: r{세탁실}-{left|right}-{1f|2f}-{줄 두 자리}  예) r1-left-1f-01
장치 이름: {세탁실}세탁실 {왼쪽|오른쪽} {1|2}층 {줄}번  예) 1세탁실 왼쪽 1층 1번

ESP32는 나중에 연결한다. 등록만 하면 키가 없어 상태를 보낼 수 없고, 앱에는 '통신 안 됨'으로 보인다.
연결할 때 `python scripts/manage.py rotate-key <장치 ID>`로 키를 발급한다.
"""

from dataclasses import dataclass


@dataclass(frozen=True)
class DryerSpot:
    room: int  # 1 = 제1세탁실, 2 = 제2세탁실
    wall: str  # "left" | "right" (출입구에서 안쪽을 볼 때)
    floor: int  # 1 = 하단, 2 = 상단
    row: int  # 계단 쪽이 1

    @property
    def device_id(self) -> str:
        return f"r{self.room}-{self.wall}-{self.floor}f-{self.row:02d}"

    @property
    def name(self) -> str:
        side = "왼쪽" if self.wall == "left" else "오른쪽"
        return f"{self.room}세탁실 {side} {self.floor}층 {self.row}번"


# (세탁실, 벽, 층) → 건조기가 있는 줄 번호
_ROWS: dict[tuple[int, str, int], tuple[int, ...]] = {
    # 제1세탁실: 건조기 12대
    (1, "left", 1): (1,),
    (1, "left", 2): (1, 7, 8, 9),
    (1, "right", 1): (1, 7, 8),
    (1, "right", 2): (1, 6, 7, 8),
    # 제2세탁실: 건조기 14대
    (2, "left", 1): (1, 8, 9),
    (2, "left", 2): (1, 5, 7, 8, 9),
    (2, "right", 1): (1, 8),
    (2, "right", 2): (1, 5, 7, 8),
}

DRYERS: tuple[DryerSpot, ...] = tuple(
    DryerSpot(room, wall, floor, row)
    for (room, wall, floor), rows in _ROWS.items()
    for row in rows
)

# 앱 지도의 이름. 세탁실마다 1층 왼쪽·오른쪽, 2층 왼쪽·오른쪽 순서로 계단 쪽부터 M1, M2, …
# 앱(FRONTEND/lib/core/layout.dart의 kDeviceIds)과 같은 번호여야 알림 문구와 지도가 맞는다.
ROOM_NAMES = {1: "남자 세탁실 1", 2: "남자 세탁실 2"}


def _app_numbers() -> dict[str, tuple[str, str]]:
    names = {}
    for room, room_name in ROOM_NAMES.items():
        spots = sorted((s for s in DRYERS if s.room == room), key=lambda s: (s.floor, s.wall != "left", s.row))
        for number, spot in enumerate(spots, start=1):
            names[spot.device_id] = (room_name, f"M-{number}")
    return names


APP_NAMES: dict[str, tuple[str, str]] = _app_numbers()


def app_name(device_id: str) -> tuple[str, str] | None:
    """장치 ID → (세탁실 이름, M-번호). 배치도에 없는 장치는 None."""
    return APP_NAMES.get(device_id)
