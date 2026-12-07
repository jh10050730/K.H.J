import 'package:flutter_test/flutter_test.dart';
import 'package:jhy_flutter_app/core/layout.dart';

void main() {
  test('대응표에 있는 자리는 device_id를 돌려준다', () {
    expect(deviceIdFor(const DryerRef(0, 1)), 'r1-left-1f-01');
  });

  test('대응표에 없는 자리는 null(미연결)이다', () {
    expect(deviceIdFor(const DryerRef(0, 13)), isNull);
    expect(deviceIdFor(const DryerRef(2, 1)), isNull);
  });

  test('device_id로 자리를 거꾸로 찾는다', () {
    expect(dryerFor('r2-right-2f-08'), const DryerRef(1, 14));
    expect(dryerFor('zzz'), isNull);
  });

  test('DryerRef는 같은 자리면 같다', () {
    expect(const DryerRef(1, 5), const DryerRef(1, 5));
    expect(const DryerRef(1, 5).hashCode, const DryerRef(1, 5).hashCode);
    expect(const DryerRef(1, 5) == const DryerRef(0, 5), false);
  });
}
