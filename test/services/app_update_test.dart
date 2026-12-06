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
    test('格式錯誤回傳 null', () {
      expect(AppVersion.tryParse(''), isNull);
      expect(AppVersion.tryParse('abc'), isNull);
      expect(AppVersion.tryParse(null), isNull);
    });
  });

  group('decideUpdate：商店查不到（Remote Config 為準）', () {
    final current = v('1.0.0+7');
    const url = 'https://example.com/store';
    String? version(AvailableUpdate? u) => u?.version.toString();

    test('兩邊都沒有資料：不擋也不提示', () {
      expect(decideUpdate(current: current, url: url), isNull);
    });

    test('Remote Config build 較新就提醒，可被略過', () {
      final update = decideUpdate(
        current: current,
        remote: v('1.0.0+8'),
        url: url,
      );
      expect(update!.required, isFalse);
      expect(version(update), '1.0.0+8');
      expect(
        decideUpdate(
          current: current,
          remote: v('1.0.0+8'),
          skipped: '1.0.0+8',
          url: url,
        ),
        isNull,
      );
      expect(
        version(
          decideUpdate(
            current: current,
            remote: v('1.0.0+9'),
            skipped: '1.0.0+8',
            url: url,
          ),
        ),
        '1.0.0+9',
      );
    });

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

    test('一般提醒沒有連結就不提示', () {
      expect(decideUpdate(current: current, remote: v('1.0.0+8')), isNull);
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

    test('低於最低版本但沒有最新版：版本是最低版本', () {
      final update = decideUpdate(
        current: current,
        minimum: v('1.0.0+8'),
        url: url,
      );
      expect(update!.required, isTrue);
      expect(version(update), '1.0.0+8');
    });

    test('最新版本比最低版本還舊（設定有誤）：版本取最低版本', () {
      final update = decideUpdate(
        current: current,
        remote: v('1.0.0+8'),
        minimum: v('1.0.1'),
        url: url,
      );
      expect(update!.required, isTrue);
      expect(version(update), '1.0.1');
    });

    test('低於最低版本但沒有連結：仍然擋下', () {
      final update = decideUpdate(current: current, minimum: v('1.0.0+8'));
      expect(update!.required, isTrue);
      expect(update.url, isNull);
    });

    test('等於或高於最低版本不強制，最低版本只寫名稱時同名任何 build 都達標', () {
      for (final min in ['1.0.0+7', '1.0.0+6', '1.0.0']) {
        expect(
          decideUpdate(current: current, minimum: v(min), url: url),
          isNull,
        );
      }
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

    test('最低版本高於商店版本，但商店有更新於目前的版本：只提醒到商店版本', () {
      final update = decideUpdate(
        current: v('1.0.0+5'),
        store: v('1.0.1'),
        remote: v('1.1.0+23'),
        minimum: v('1.1.0+23'),
        url: url,
      );
      expect(update!.required, isFalse);
      expect(version(update), '1.0.1');
    });

    test('商店 1.1.0 對最低 1.1.0+23：同名視為已上架，強制更新', () {
      final update = decideUpdate(
        current: current,
        store: v('1.1.0'),
        remote: v('1.1.0+23'),
        minimum: v('1.1.0+23'),
        url: url,
      );
      expect(update!.required, isTrue);
      expect(version(update), '1.1.0+23');
    });

    test('最低版本低於等於商店版本且高於目前：強制，版本不超過商店', () {
      final update = decideUpdate(
        current: current,
        store: v('1.2.0'),
        remote: v('1.3.0+30'),
        minimum: v('1.1.0'),
        skipped: '1.2.0',
        url: url,
      );
      expect(update!.required, isTrue);
      expect(version(update), '1.2.0');
    });

    test('強制時商店版本最新：提示版本取商店版本', () {
      final update = decideUpdate(
        current: current,
        store: v('1.2.0'),
        remote: v('1.1.5+40'),
        minimum: v('1.1.0'),
        url: url,
      );
      expect(version(update), '1.2.0');
    });

    test('最低版本等於目前版本以下：不強制', () {
      expect(
        decideUpdate(
          current: current,
          store: v('1.0.1'),
          minimum: v('1.0.1+8'),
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

    test('商店與 Remote Config 同名不同 build：提示版本為商店版本，目前同名就不提醒', () {
      expect(
        version(
          decideUpdate(
            current: v('1.0.0+7'),
            store: v('1.0.1'),
            remote: v('1.0.1+9'),
            url: url,
          ),
        ),
        '1.0.1',
      );
      expect(
        decideUpdate(
          current: v('1.0.1+8'),
          store: v('1.0.1'),
          remote: v('1.0.1+9'),
          url: url,
        ),
        isNull,
      );
    });

    test('提醒可被略過，商店出更新版本照常提醒', () {
      expect(
        decideUpdate(
          current: current,
          store: v('1.0.2'),
          remote: v('1.1.0+23'),
          skipped: '1.0.2',
          url: url,
        ),
        isNull,
      );
      expect(
        version(
          decideUpdate(
            current: current,
            store: v('1.0.3'),
            remote: v('1.1.0+23'),
            skipped: '1.0.2',
            url: url,
          ),
        ),
        '1.0.3',
      );
    });

    test('商店比目前新但沒有連結：不提醒', () {
      expect(
        decideUpdate(
          current: current,
          store: v('1.0.2'),
          remote: v('1.1.0+23'),
        ),
        isNull,
      );
    });

    test('Remote Config 沒顯示要更新：商店再新也不提醒', () {
      expect(
        decideUpdate(
          current: current,
          store: v('1.0.9'),
          remote: v('1.0.1+8'),
          url: url,
        ),
        isNull,
      );
      expect(
        decideUpdate(current: current, store: v('1.0.9'), url: url),
        isNull,
      );
    });
  });

  group('shouldCheckStore', () {
    final current = v('1.0.1+8');
    test('最新版或最低版本高於目前才需要查商店', () {
      expect(shouldCheckStore(current: current, remote: v('1.0.1+9')), isTrue);
      expect(shouldCheckStore(current: current, minimum: v('1.1.0')), isTrue);
    });
    test('Remote Config 讀不到或沒有更高的版本：不查商店', () {
      expect(shouldCheckStore(current: current), isFalse);
      expect(
        shouldCheckStore(
          current: current,
          remote: v('1.0.1+8'),
          minimum: v('1.0.1'),
        ),
        isFalse,
      );
    });
  });
}
