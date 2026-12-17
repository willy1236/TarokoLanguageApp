import 'package:flutter_application_1/services/app_update/app_update_service.dart';
import 'package:flutter_application_1/services/app_update/app_version.dart';
import 'package:flutter_test/flutter_test.dart';

AppVersion v(String s) => AppVersion.tryParse(s)!;

void main() {
  group('AppVersion', () {
    test('先比名稱再比 build', () {
      expect(v('1.0.1') > v('1.0.0+99'), isTrue);
      expect(v('1.0.0+8') > v('1.0.0+7'), isTrue);
      expect(v('1.0').compareTo(v('1.0.0')), 0);
      expect(v('1.0.0').compareTo(v('1.0.0+7')), 0);
    });
  });

  group('decideUpdate：商店查不到（Remote Config 為準）', () {
    final current = v('1.0.0+7');
    const url = 'https://example.com/store';
    String? version(AvailableUpdate? u) => u?.version.toString();

    test('等於或低於目前版本不提醒', () {
      expect(
        decideUpdate(current: current, remote: v('1.0.0+7'), url: url),
        isNull,
      );
      expect(
        decideUpdate(current: current, remote: v('0.9.0+20'), url: url),
        isNull,
      );
    });

    test('低於最低版本：強制更新，不受略過紀錄影響，版本取較新者', () {
      final update = decideUpdate(
        current: current,
        remote: v('1.0.0+9'),
        minimum: v('1.0.0+8'),
        skipped: '1.0.0+9',
        url: url,
      );
      expect(update!.required, isTrue);
      expect(version(update), '1.0.0+9');
    });

    test('低於最低版本但沒有連結：仍然擋下', () {
      final update = decideUpdate(current: current, minimum: v('1.0.0+8'));
      expect(update!.required, isTrue);
      expect(update.url, isNull);
    });
  });

  group('decideUpdate：商店查得到（商店版本是上限）', () {
    final current = v('1.0.1+8');
    const url = 'https://example.com/store';
    String? version(AvailableUpdate? u) => u?.version.toString();

    test('最低版本高於商店版本：視為還沒上架，不強制也不提醒', () {
      expect(
        decideUpdate(
          current: current,
          store: v('1.0.1'),
          remote: v('1.1.0+23'),
          minimum: v('1.1.0+23'),
          url: url,
        ),
        isNull,
      );
    });

    test('Remote Config 最新版高於商店版本：不採用，目前已是商店版就不提醒', () {
      expect(
        decideUpdate(
          current: current,
          store: v('1.0.1'),
          remote: v('1.1.0+23'),
          url: url,
        ),
        isNull,
      );
    });

    test('商店版本較新：提醒到商店版本，不採用更高的 Remote Config 版本', () {
      final update = decideUpdate(
        current: current,
        store: v('1.0.2'),
        remote: v('1.1.0+23'),
        url: url,
      );
      expect(update!.required, isFalse);
      expect(version(update), '1.0.2');
    });
  });
}
