/// 지도 자리와 서버 건조기(device_id)의 대응표.
///
/// 층별 건조기 대수와 실제 device_id는 백엔드에 등록된 뒤 **이 파일의 [kDeviceIds]만** 고친다.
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

/// 키는 `'$room:$number'`.
// TODO(층별 대수 확정 후): 실제 건조기를 여기에 추가한다. demo-01은 시연용 가짜 장치.
const Map<String, String> kDeviceIds = {'0:1': 'demo-01'};

String? deviceIdFor(DryerRef dryer) => kDeviceIds[dryer.key];

DryerRef? dryerFor(String deviceId) {
  for (final entry in kDeviceIds.entries) {
    if (entry.value != deviceId) continue;
    final parts = entry.key.split(':');
    return DryerRef(int.parse(parts[0]), int.parse(parts[1]));
  }
  return null;
}
