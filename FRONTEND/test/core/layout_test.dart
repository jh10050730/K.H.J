import 'package:flutter_test/flutter_test.dart';
import 'package:jhy_flutter_app/core/layout.dart';

void main() {
  test('대응표에 있는 자리는 device_id를 돌려준다', () {
    expect(deviceIdFor(const DryerRef(0, 1)), 'demo-01');
  });

  test('대응표에 없는 자리는 null(미연결)이다', () {
    expect(deviceIdFor(const DryerRef(0, 2)), isNull);
    expect(deviceIdFor(const DryerRef(2, 1)), isNull);
  });

  test('device_id로 자리를 거꾸로 찾는다', () {
    expect(dryerFor('demo-01'), const DryerRef(0, 1));
    expect(dryerFor('zzz'), isNull);
  });

  test('DryerRef는 같은 자리면 같다', () {
    expect(const DryerRef(1, 5), const DryerRef(1, 5));
    expect(const DryerRef(1, 5).hashCode, const DryerRef(1, 5).hashCode);
    expect(const DryerRef(1, 5) == const DryerRef(0, 5), false);
  });
}
