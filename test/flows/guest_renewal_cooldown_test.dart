// 新訪客剛換好又失效時不能再換：否則後端設定錯誤時每一輪都會建一個匿名帳號。

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/core/network/api_client.dart';
import 'package:flutter_application_1/services/category_service.dart';
import 'package:flutter_application_1/services/session_service.dart';

import '../helpers/flow_test_helpers.dart';
import '../helpers/guest_mode_app.dart';
import '../helpers/widget_test_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final realSignInAsGuest = SessionService.signInAsGuest;
  final realDeleteLocal = SessionService.deleteLocalToken;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    resetGuestGlobals();
    CategoryService.reset();
    SessionService.deleteLocalToken = () async {};
  });
  tearDown(() {
    restoreHttp();
    resetGuestGlobals();
    SessionService.signInAsGuest = realSignInAsGuest;
    SessionService.deleteLocalToken = realDeleteLocal;
  });

  Future<void> poke(WidgetTester tester) async {
    ApiClient.get('/api/videos').then<void>((_) {}, onError: (Object _) {});
    await pumpFrames(tester, times: 15);
    await tester.pump(const Duration(seconds: 3));
    await pumpFrames(tester, times: 10);
  }

  testWidgets('換新後馬上又失效：不再建立訪客，安靜地回登入頁', (tester) async {
    final backend = newBackend();
    await startAsGuest(tester, backend);

    backend.purgeGuests();
    await poke(tester);
    expect(backend.guestSignIns, 2);

    backend.purgeGuests();
    await poke(tester);

    expect(backend.guestSignIns, 2, reason: '30 秒內不再換新');
    expect(find.text('Google'), findsOneWidget);
    expect(find.text('登入已過期，請重新登入'), findsNothing);
  });
}
