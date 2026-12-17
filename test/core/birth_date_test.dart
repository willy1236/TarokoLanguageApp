import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/shared/utils/birth_date.dart';

void main() {
  group('taiwanToday', () {
    test('UTC 15:59 仍是台灣當天，16:00 起是隔天', () {
      expect(
        taiwanToday(now: DateTime.utc(2026, 9, 29, 15, 59)),
        DateTime(2026, 9, 29),
      );
      expect(
        taiwanToday(now: DateTime.utc(2026, 9, 29, 16)),
        DateTime(2026, 9, 30),
      );
    });
  });

  group('日期格式', () {
    test('後端給的生日顯示同一天，不因時區差一天', () {
      expect(formatDisplayDate(parseApiDate('2001-01-01')!), '2001/01/01');
      expect(formatDisplayDate(parseApiDate('1999-12-31')!), '1999/12/31');
    });
  });

  group('isAdultOn（生日當天算滿 18 歲）', () {
    final birth = DateTime(2008, 9, 29);

    test('生日前一天未滿', () {
      expect(isAdultOn(birth, DateTime(2026, 9, 28)), isFalse);
    });

    test('生日當天算滿', () {
      expect(isAdultOn(birth, DateTime(2026, 9, 29)), isTrue);
    });

    test('2/29 出生：非閏年 2/28 未滿、3/1 起算滿，與後端一致', () {
      final leap = DateTime(2008, 2, 29);
      expect(isAdultOn(leap, DateTime(2026, 2, 28)), isFalse);
      expect(isAdultOn(leap, DateTime(2026, 3, 1)), isTrue);
    });
  });
}
