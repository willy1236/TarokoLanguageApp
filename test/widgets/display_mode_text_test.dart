// T-01 驗收測試：context.modeText / isKidsMode / pickModeText 與 DisplayModeScope。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/services/display_mode_controller.dart';

const _std = '一般文案';
const _kid = '兒童文案';

/// build 中呼叫 context.modeText 的探針。
class _Probe extends StatelessWidget {
  const _Probe();

  @override
  Widget build(BuildContext context) =>
      Text(context.modeText(_std, kids: _kid));
}

/// 模擬 main.dart 的 MaterialApp.builder 最外層放 DisplayModeScope。
Widget _scoped(Widget home) => MaterialApp(
  builder: (context, child) =>
      DisplayModeScope(notifier: displayModeController, child: child!),
  home: Scaffold(body: home),
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    addTearDown(() => displayModeController.setMode(DisplayMode.standard));
  });

  group('context.modeText', () {
    testWidgets('given 已顯示的 widget when 切換模式 then 自動換字，不必重建 widget', (
      tester,
    ) async {
      await tester.pumpWidget(_scoped(const _Probe()));
      expect(find.text(_std), findsOneWidget);

      await displayModeController.setMode(DisplayMode.kids);
      await tester.pump();
      expect(find.text(_kid), findsOneWidget);
      expect(find.text(_std), findsNothing);

      await displayModeController.setMode(DisplayMode.senior);
      await tester.pump();
      expect(find.text(_std), findsOneWidget);

      await displayModeController.setMode(DisplayMode.kids);
      await tester.pump();
      expect(find.text(_kid), findsOneWidget);

      await displayModeController.setMode(DisplayMode.standard);
      await tester.pump();
      expect(find.text(_std), findsOneWidget);
    });
  });
}

class _InitStateProbe extends StatefulWidget {
  const _InitStateProbe();

  @override
  State<_InitStateProbe> createState() => _InitStateProbeState();
}

class _InitStateProbeState extends State<_InitStateProbe> {
  late final String _text;

  @override
  void initState() {
    super.initState();
    _text = pickModeText(_std, kids: _kid);
  }

  @override
  Widget build(BuildContext context) => Text(_text);
}
