import 'package:flutter_test/flutter_test.dart';

import '../tool/build_panel/build_panel.dart';

Map<String, Object?> _device(String id, String name, {String platform = 'ios'}) => {
  'id': id,
  'name': name,
  'targetPlatform': platform,
  'emulator': false,
};

void main() {
  final phone = _device('p1', 'Телефон');
  final tablet = _device('t1', 'Планшет');

  test('Кнопки iPhone и iPad находят каждая своё устройство по типу из Xcode', () {
    final types = appleTypes(
      '{"result":{"devices":['
      '{"hardwareProperties":{"udid":"t1","deviceType":"iPad"}},'
      '{"hardwareProperties":{"udid":"p1","deviceType":"iPhone"}},'
      '{"hardwareProperties":{}}]}}',
    );
    expect(pickApple([tablet, phone], types, ipad: true), tablet);
    expect(pickApple([tablet, phone], types, ipad: false), phone);
    expect(pickApple([phone], types, ipad: true), isNull);
    expect(pickApple([tablet], types, ipad: false), isNull);
  });

  test('Xcode не назвал тип: iPad узнаётся по имени', () {
    expect(appleTypes('не json'), isEmpty);
    final named = _device('t2', 'iPad (Брэд)');
    expect(pickApple([phone, named], {}, ipad: true), named);
    expect(pickApple([named, phone], {}, ipad: false), phone);
  });

  test('Mac и симулятор не подходят', () {
    final mac = _device('mac', 'Mac Designed for iPad', platform: 'darwin');
    final simulator = {..._device('s1', 'iPad Air'), 'emulator': true};
    expect(pickApple([mac, simulator], {}, ipad: true), isNull);
  });
}
