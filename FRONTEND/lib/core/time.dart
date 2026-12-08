/// 서버 시각은 UTC 문자열이다(대부분 끝에 Z, `/state/all`만 Z가 없다).
DateTime? parseUtc(String? value) {
  if (value == null || value.isEmpty) return null;
  final hasZone =
      value.endsWith('Z') || RegExp(r'[+-]\d\d:\d\d$').hasMatch(value);
  return DateTime.parse(hasZone ? value : '${value}Z').toUtc();
}

String _two(int n) => n.toString().padLeft(2, '0');

/// 한국 시간(UTC+9)으로 `26.12.02 00:16` 형식 표시.
String kstLabel(DateTime utc) {
  final kst = utc.toUtc().add(const Duration(hours: 9));
  return '${_two(kst.year % 100)}.${_two(kst.month)}.${_two(kst.day)} '
      '${_two(kst.hour)}:${_two(kst.minute)}';
}

/// 한국 시간 날짜만 `26.12.02`.
String kstDate(DateTime utc) => kstLabel(utc).split(' ').first;

String agoLabel(DateTime utc, DateTime now) {
  final diff = now.toUtc().difference(utc.toUtc());
  if (diff.inMinutes < 1) return '방금 전';
  if (diff.inMinutes < 60) return '${diff.inMinutes}분 전';
  if (diff.inHours < 24) return '${diff.inHours}시간 전';
  return '${diff.inDays}일 전';
}
