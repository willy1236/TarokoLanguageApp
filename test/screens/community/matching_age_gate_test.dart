// 隨機配對年齡限制（POL-01）：未滿 18 歲時「開始配對」變暗、點了看說明並可
// 前往好友列表；後端回 UNDERAGE／BIRTH_DATE_REQUIRED 時的分流。

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/core/network/api_client.dart';
import 'package:flutter_application_1/models/user_model.dart';
import 'package:flutter_application_1/screens/community/matching_age_gate.dart';
import 'package:flutter_application_1/services/user_service.dart';
import 'package:flutter_application_1/shared/utils/birth_date.dart';

import '../../helpers/widget_test_helpers.dart';

UserModel _user(DateTime? birthDate) => UserModel(
  uid: 1,
  email: '',
  createdAt: DateTime(2026),
  profileCompleted: true,
  birthDate: birthDate,
);

ApiException _error(String code) =>
    ApiException(statusCode: 403, code: code, message: code);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(stubCommonChannels);
  tearDown(() {
    restoreHttp();
    UserService.clearCache();
  });

  group('UserModel.isAdult', () {
    test('依台灣今天判斷', () {
      final today = taiwanToday();
      final eighteen = DateTime(today.year - 18, today.month, today.day);
      expect(_user(eighteen).isAdult, isTrue);
      expect(_user(eighteen.add(const Duration(days: 1))).isAdult, isFalse);
    });
  });

  group('handleMatchingAgeError', () {
    Future<BuildContext> host(WidgetTester tester) async {
      late BuildContext ctx;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              ctx = context;
              return const Scaffold();
            },
          ),
          routes: {'/birth-date': (_) => const Text('BIRTH_DATE')},
        ),
      );
      return ctx;
    }

    testWidgets('UNDERAGE 顯示說明底板', (tester) async {
      final ctx = await host(tester);
      expect(handleMatchingAgeError(ctx, _error('UNDERAGE')), isTrue);
      await tester.pumpAndSettle();
      expect(find.text('前往好友列表'), findsOneWidget);
    });

    testWidgets('BIRTH_DATE_REQUIRED 導去補填頁', (tester) async {
      final ctx = await host(tester);
      expect(
        handleMatchingAgeError(ctx, _error('BIRTH_DATE_REQUIRED')),
        isTrue,
      );
      await tester.pumpAndSettle();
      expect(find.text('BIRTH_DATE'), findsOneWidget);
    });
  });
}
