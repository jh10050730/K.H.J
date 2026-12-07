/// 지도 자리와 서버 건조기(device_id)의 대응표.
///
/// 실제 배치는 [kDryerSpots](배치도 기준), 서버 장치 ID는 [kDeviceIds]에 둔다.
/// 대응표에 없는 자리는 "미연결"(회색)로 보이고, 가짜 상태를 보여 주지 않는다.
library;

/// 지도의 한 자리. [room]은 세탁실 탭 인덱스(0 남자1, 1 남자2, 2 여자), [number]는 M 번호.
class DryerRef {
  const DryerRef(this.room, this.number);

  final int room;
  final int number;

  String get key => '$room:$number';

  /// 목록에 보이는 건조기 이름. 상세 시트 제목(M - 1)과 같다. 세탁실은 roomName으로 따로 보인다.
  String get displayCode => 'M - $number';

  /// 영상·알림 문구에 쓰는 건조기 이름. 예) M-2
  String get machineName => 'M-$number';

  String get roomName => switch (room) {
    0 => '남자 세탁실 1',
    1 => '남자 세탁실 2',
    _ => '여자 세탁실',
  };

  @override
  bool operator ==(Object other) =>
      other is DryerRef && other.room == room && other.number == number;

  @override
  int get hashCode => Object.hash(room, number);
}

/// 벽: 출입구에서 안쪽(계단 쪽)을 볼 때의 왼쪽·오른쪽.
enum Wall { left, right }

/// 실제 건조기 자리. BACKEND/services/dryer_layout.py와 같은 배치도(2026-12-05)를 따른다.
///
/// * [room]: 지도 세탁실(0 남자 세탁실 1 = 제1세탁실, 1 남자 세탁실 2 = 제2세탁실)
/// * [number]: 지도에 보이는 M 번호. 세탁실마다 1층 왼쪽·오른쪽, 2층 왼쪽·오른쪽 순으로 매긴다.
/// * [floor]: 1 = 하단, 2 = 상단 / [row]: 계단 쪽이 1, 출입구 쪽으로 갈수록 커진다.
class DryerSpot {
  const DryerSpot(this.room, this.number, this.wall, this.floor, this.row);

  final int room;
  final int number;
  final Wall wall;
  final int floor;
  final int row;

  /// 서버 장치 ID. 예) r1-left-1f-01
  String get deviceId =>
      'r${room + 1}-${wall.name}-${floor}f-${row.toString().padLeft(2, '0')}';

  /// 실제 위치 설명. 예) 왼쪽 벽 · 1층 · 계단 쪽 1번째
  String get positionLabel =>
      '${wall == Wall.left ? '왼쪽' : '오른쪽'} 벽 · $floor층 · 계단 쪽 $row번째';
}

/// 지도 한 판(층)의 줄 수. 제일 긴 벽이 9줄이다.
const kMapRows = 9;

/// 제1·제2세탁실의 건조기 26대(세탁기는 빼고).
const kDryerSpots = <DryerSpot>[
  DryerSpot(0, 1, Wall.left, 1, 1),
  DryerSpot(0, 2, Wall.right, 1, 1),
  DryerSpot(0, 3, Wall.right, 1, 7),
  DryerSpot(0, 4, Wall.right, 1, 8),
  DryerSpot(0, 5, Wall.left, 2, 1),
  DryerSpot(0, 6, Wall.left, 2, 7),
  DryerSpot(0, 7, Wall.left, 2, 8),
  DryerSpot(0, 8, Wall.left, 2, 9),
  DryerSpot(0, 9, Wall.right, 2, 1),
  DryerSpot(0, 10, Wall.right, 2, 6),
  DryerSpot(0, 11, Wall.right, 2, 7),
  DryerSpot(0, 12, Wall.right, 2, 8),
  DryerSpot(1, 1, Wall.left, 1, 1),
  DryerSpot(1, 2, Wall.left, 1, 8),
  DryerSpot(1, 3, Wall.left, 1, 9),
  DryerSpot(1, 4, Wall.right, 1, 1),
  DryerSpot(1, 5, Wall.right, 1, 8),
  DryerSpot(1, 6, Wall.left, 2, 1),
  DryerSpot(1, 7, Wall.left, 2, 5),
  DryerSpot(1, 8, Wall.left, 2, 7),
  DryerSpot(1, 9, Wall.left, 2, 8),
  DryerSpot(1, 10, Wall.left, 2, 9),
  DryerSpot(1, 11, Wall.right, 2, 1),
  DryerSpot(1, 12, Wall.right, 2, 5),
  DryerSpot(1, 13, Wall.right, 2, 7),
  DryerSpot(1, 14, Wall.right, 2, 8),
];

/// 세탁기 자리(지도에서 건조기 위치를 가늠하도록 보라색으로만 보인다). 세탁기는 1층에만 있다.
const kWasherRows = <(int room, Wall wall, List<int> rows)>[
  (0, Wall.left, [2, 3, 4, 5, 6, 7, 8, 9]),
  (0, Wall.right, [2, 3, 4, 5, 6]),
  (1, Wall.left, [2, 3, 4, 5, 6, 7]),
  (1, Wall.right, [2, 3, 4, 5, 6, 7]),
];

/// 지도 자리 → 서버 장치 ID. 키는 `'$room:$number'`. [kDryerSpots]와 같아야 한다(테스트가 확인).
/// 여자 세탁실(2)은 배치도를 받으면 추가한다.
const Map<String, String> kDeviceIds = {
  '0:1': 'r1-left-1f-01',
  '0:2': 'r1-right-1f-01',
  '0:3': 'r1-right-1f-07',
  '0:4': 'r1-right-1f-08',
  '0:5': 'r1-left-2f-01',
  '0:6': 'r1-left-2f-07',
  '0:7': 'r1-left-2f-08',
  '0:8': 'r1-left-2f-09',
  '0:9': 'r1-right-2f-01',
  '0:10': 'r1-right-2f-06',
  '0:11': 'r1-right-2f-07',
  '0:12': 'r1-right-2f-08',
  '1:1': 'r2-left-1f-01',
  '1:2': 'r2-left-1f-08',
  '1:3': 'r2-left-1f-09',
  '1:4': 'r2-right-1f-01',
  '1:5': 'r2-right-1f-08',
  '1:6': 'r2-left-2f-01',
  '1:7': 'r2-left-2f-05',
  '1:8': 'r2-left-2f-07',
  '1:9': 'r2-left-2f-08',
  '1:10': 'r2-left-2f-09',
  '1:11': 'r2-right-2f-01',
  '1:12': 'r2-right-2f-05',
  '1:13': 'r2-right-2f-07',
  '1:14': 'r2-right-2f-08',
};

DryerSpot? spotFor(DryerRef dryer) {
  for (final spot in kDryerSpots) {
    if (spot.room == dryer.room && spot.number == dryer.number) return spot;
  }
  return null;
}

String? deviceIdFor(DryerRef dryer) => kDeviceIds[dryer.key];

DryerRef? dryerFor(String deviceId) {
  for (final entry in kDeviceIds.entries) {
    if (entry.value != deviceId) continue;
    final parts = entry.key.split(':');
    return DryerRef(int.parse(parts[0]), int.parse(parts[1]));
  }
  return null;
}
