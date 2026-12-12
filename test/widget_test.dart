import 'package:flutter_test/flutter_test.dart';
import 'package:musicplayer/utils/format.dart';

void main() {
  test('formatDuration', () {
    expect(formatDuration(Duration.zero), '0:00');
    expect(formatDuration(const Duration(minutes: 3, seconds: 7)), '3:07');
    expect(formatDuration(const Duration(hours: 1, minutes: 2, seconds: 3)), '1:02:03');
    expect(formatDuration(const Duration(seconds: -5)), '0:00');
  });

  test('sortKey ignora mayúsculas y acentos', () {
    expect(sortKey('Ánimo Él'), 'animo el');
    final names = ['Viaje', 'ánimo', 'Beto', 'Óscar']..sort((a, b) => sortKey(a).compareTo(sortKey(b)));
    expect(names, ['ánimo', 'Beto', 'Óscar', 'Viaje']);
  });
}
