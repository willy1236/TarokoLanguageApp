// 訪客身分的時序：狀態還原前後的推播 token 上傳，以及身分切換時舊畫面不搶先載入。

import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/services/fcm_service.dart';
import 'package:flutter_application_1/services/guest_mode_controller.dart';

import '../helpers/fake_backend.dart';
import '../helpers/flow_test_helpers.dart';
import '../helpers/widget_test_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeBackend backend;

  setUp(() {
    stubCommonChannels();
    resetGlobals();
    backend = FakeBackend()..install();
  });

  tearDown(() {
    restoreHttp();
    resetGlobals();
  });

  test('重開 App 的訪客在推播 token 更換時不送出任何請求', () async {
    await backend.signIn();
    backend.storage[GuestModeController.storageKey] = 'true';

    await guestModeController.load();
    await FcmService.uploadIfLoggedIn('new-token');

    expect(guestModeController.isGuest, isTrue);
    expect(backend.requests, isEmpty);
  });

  testWidgets('登入換成會員身分時，還沒導頁的訪客畫面不送出任何請求', (tester) async {
    usePhoneSurface(tester);
    await backend.signIn();
    guestModeController.setGuest(true);
    await tester.pumpWidget(buildTestApp(initialRoute: '/home'));
    await pumpFrames(tester);
    backend.requests.clear();

    guestModeController.setGuest(false);
    await pumpFrames(tester);

    expect(backend.requests.map((r) => r.url.path), isEmpty);
  });
}
