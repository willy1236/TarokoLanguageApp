// 版本更新提示：一般更新可略過／稍後；低於最低版本時只剩「更新」，按了也不關閉。

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/services/app_update/app_update_service.dart';
import 'package:flutter_application_1/services/app_update/app_version.dart';
import 'package:flutter_application_1/shared/widgets/app_update_prompt.dart';

import '../helpers/widget_test_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => stubCommonChannels(urlLauncher: true));
  tearDown(() => AppUpdateService.available.value = null);

  final version = AppVersion.tryParse('1.0.1+9')!;

  Widget app() => const MaterialApp(
    home: AppUpdatePromptLayer(child: Scaffold(body: Text('底下的頁面'))),
  );

  testWidgets('強制更新：只有「更新」，按了去商店後提示仍然擋著', (tester) async {
    AppUpdateService.available.value = AvailableUpdate(
      version: version,
      url: 'https://example.com/store',
      required: true,
    );
    await tester.pumpWidget(app());

    expect(find.text('需要更新'), findsOneWidget);
    expect(find.text('略過此版本'), findsNothing);
    expect(find.text('稍後'), findsNothing);

    await tester.tap(find.text('更新'));
    await tester.pump();

    expect(find.text('需要更新'), findsOneWidget);
    expect(AppUpdateService.available.value, isNotNull);
  });
}
