// 小米幣：簽到拿到的餘額能在商店花掉，花費只扣一次，兌換到的頭像能配戴。

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/services/category_service.dart';
import 'package:flutter_application_1/shared/widgets/app_back_button.dart';
import 'package:flutter_application_1/shared/widgets/shop_item_card.dart';

import '../helpers/fake_backend.dart';
import '../helpers/flow_test_helpers.dart';
import '../helpers/widget_test_helpers.dart';

const _purchaseB = '/api/shop/items/avatar_b/purchase';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    resetGlobals();
    CategoryService.reset();
  });
  tearDown(() {
    restoreHttp();
    resetGlobals();
  });

  Finder inCard(String name, String text) => find.descendant(
    of: find.widgetWithText(ShopItemCard, name),
    matching: find.text(text),
  );

  /// 已登入，從首頁點餘額進商店。
  Future<void> openShop(WidgetTester tester, FakeBackend backend) async {
    await tester.tap(find.text('${backend.millet}'));
    await pumpFrames(tester, times: 10);
    expect(find.text('頭像乙'), findsOneWidget);
    expect(find.text('${backend.millet}'), findsOneWidget);
  }

  Future<void> start(WidgetTester tester, FakeBackend backend) async {
    backend.install();
    await backend.signIn();
    usePhoneSurface(tester);
    await tester.pumpWidget(buildTestApp(initialRoute: '/home'));
    await pumpFrames(tester, times: 10);
  }

  /// 按兌換並在確認框按確定。
  Future<void> purchase(WidgetTester tester, String name) async {
    await tester.tap(inCard(name, '兌換'));
    await pumpFrames(tester);
    expect(find.text('兌換確認'), findsOneWidget);
    await tester.tap(find.text('兌換').last);
    await tester.pump();
  }

  testWidgets('簽到 → 商店兌換 → 配戴 → 回首頁，餘額一路一致', (tester) async {
    final backend = FakeBackend(millet: 100);
    await start(tester, backend);

    await tester.tap(find.text('立即簽到'));
    // 餘額數字會累加，等它跑完。
    await pumpFrames(tester, times: 10);
    expect(find.text('150'), findsOneWidget);

    await openShop(tester, backend);
    await purchase(tester, '頭像乙');
    await pumpFrames(tester, times: 10);
    expect(find.text('30'), findsOneWidget);

    await tester.tap(inCard('頭像乙', '配戴'));
    await pumpFrames(tester, times: 10);
    expect(inCard('頭像乙', '已配戴'), findsOneWidget);
    expect(backend.avatarId, 'avatar_b');

    await tester.tap(find.byType(AppBackButton));
    await pumpFrames(tester, times: 10);
    expect(find.text('已簽到'), findsOneWidget);
    expect(find.text('30'), findsOneWidget);
  });

  testWidgets('餘額不足：顯示原因，餘額與商品都不變', (tester) async {
    final backend = FakeBackend(millet: 100);
    await start(tester, backend);
    await openShop(tester, backend);

    await purchase(tester, '頭像丙');
    await pumpFrames(tester, times: 10);

    expect(find.text('小米幣不足'), findsOneWidget);
    expect(find.text('100'), findsOneWidget);
    expect(inCard('頭像丙', '兌換'), findsOneWidget);
  });

  testWidgets('兌換處理中不能再按；斷線時不扣款，重試成功只扣一次', (tester) async {
    final backend = FakeBackend(millet: 300);
    await start(tester, backend);
    await openShop(tester, backend);

    var online = false;
    backend.beforeHandle = (http.Request r) async {
      if (r.url.path != _purchaseB) return;
      await Future<void>.delayed(const Duration(seconds: 1));
      if (!online) throw const SocketException('offline');
    };

    await purchase(tester, '頭像乙');
    await pumpFrames(tester);
    await tester.tap(inCard('頭像乙', '處理中…'));
    await pumpFrames(tester);
    expect(find.text('兌換確認'), findsNothing);
    expect(backend.countOf('POST', _purchaseB), 1);

    await pumpFrames(tester, times: 10);
    expect(find.text('300'), findsOneWidget);
    expect(inCard('頭像乙', '兌換'), findsOneWidget);

    online = true;
    await purchase(tester, '頭像乙');
    await pumpFrames(tester, times: 20);
    expect(find.text('180'), findsOneWidget);
    expect(backend.millet, 180);
    expect(inCard('頭像乙', '配戴'), findsOneWidget);
  });

  testWidgets('兌換已扣款但回應斷線：再按一次就換成後端的餘額與擁有狀態；進商店一律重抓餘額', (tester) async {
    final backend = FakeBackend(millet: 300);
    await start(tester, backend);
    await openShop(tester, backend);

    // 兌換已在後端成立，手機沒收到回應，之後也暫時連不上。
    var online = true;
    backend.beforeHandle = (http.Request r) async {
      if (r.url.path == _purchaseB && online) {
        backend.millet -= 120;
        backend.ownedAvatars.add('avatar_b');
        online = false;
      }
      if (!online) throw const SocketException('lost');
    };
    await purchase(tester, '頭像乙');
    await pumpFrames(tester, times: 10);
    expect(find.text('300'), findsOneWidget);

    backend.beforeHandle = null;
    await purchase(tester, '頭像乙');
    await pumpFrames(tester, times: 10);
    expect(find.text('180'), findsOneWidget);
    expect(inCard('頭像乙', '配戴'), findsOneWidget);

    // 在別處花掉的小米幣，重開商店也要看得到。
    await tester.tap(find.byType(AppBackButton));
    await pumpFrames(tester, times: 10);
    await tester.tap(find.text('180'));
    backend.millet = 70;
    await pumpFrames(tester, times: 10);
    expect(find.text('70'), findsOneWidget);
  });
}
