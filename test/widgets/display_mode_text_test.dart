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
  Widget build(BuildContext context) => Text(context.modeText(_std, kids: _kid));
}

/// 模擬 main.dart 的 MaterialApp.builder 最外層放 DisplayModeScope。
Widget _scoped(Widget home) => MaterialApp(
  builder: (context, child) =>
      DisplayModeScope(notifier: displayModeController, child: child!),
  home: Scaffold(body: home),
);

/// 沒有 DisplayModeScope 的 widget test 慣用包法。
Widget _unscoped(Widget home) => MaterialApp(home: Scaffold(body: home));

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    addTearDown(() => displayModeController.setMode(DisplayMode.standard));
  });

  group('context.modeText', () {
    testWidgets('given 兒童模式 when build then 回 kids 文字', (tester) async {
      await displayModeController.setMode(DisplayMode.kids);
      await tester.pumpWidget(_scoped(const _Probe()));

      expect(find.text(_kid), findsOneWidget);
      expect(find.text(_std), findsNothing);
    });

    for (final mode in [DisplayMode.standard, DisplayMode.senior]) {
      testWidgets('given ${mode.name} 模式 when build then 回 standard 文字', (tester) async {
        await displayModeController.setMode(mode);
        await tester.pumpWidget(_scoped(const _Probe()));

        expect(find.text(_std), findsOneWidget);
        expect(find.text(_kid), findsNothing);
      });
    }

    testWidgets('given 已顯示的 widget when 切換模式 then 自動換字，不必重建 widget', (tester) async {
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

    testWidgets('given IndexedStack 內沒顯示的分頁 when 切換模式 then 切過去時已是新文案', (tester) async {
      final index = ValueNotifier<int>(0);
      addTearDown(index.dispose);
      await tester.pumpWidget(
        _scoped(
          ValueListenableBuilder<int>(
            valueListenable: index,
            builder: (_, i, _) => IndexedStack(
              index: i,
              children: const [Text('分頁A'), _Probe()],
            ),
          ),
        ),
      );

      await displayModeController.setMode(DisplayMode.kids);
      await tester.pump();
      index.value = 1;
      await tester.pump();

      expect(find.text(_kid), findsOneWidget);
    });

    testWidgets('given 已 push 的 route when 切換模式 then route 內文案也換', (tester) async {
      await tester.pumpWidget(
        _scoped(
          Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const Scaffold(body: _Probe()),
                ),
              ),
              child: const Text('開'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('開'));
      await tester.pumpAndSettle();
      expect(find.text(_std), findsOneWidget);

      await displayModeController.setMode(DisplayMode.kids);
      await tester.pump();

      expect(find.text(_kid), findsOneWidget);
    });

    testWidgets('given 找不到 DisplayModeScope when build then 讀全域 controller 不 throw', (tester) async {
      await displayModeController.setMode(DisplayMode.kids);
      await tester.pumpWidget(_unscoped(const _Probe()));
      expect(tester.takeException(), isNull);
      expect(find.text(_kid), findsOneWidget);

      await displayModeController.setMode(DisplayMode.standard);
      await tester.pumpWidget(_unscoped(const _Probe()));
      expect(tester.takeException(), isNull);
      expect(find.text(_std), findsOneWidget);
    });
  });

  group('context.isKidsMode', () {
    testWidgets('given 各模式 when build then 只有 kids 為 true', (tester) async {
      bool? seen;
      final probe = Builder(
        builder: (context) {
          seen = context.isKidsMode;
          return const SizedBox();
        },
      );

      for (final (mode, expected) in [
        (DisplayMode.standard, false),
        (DisplayMode.senior, false),
        (DisplayMode.kids, true),
      ]) {
        await displayModeController.setMode(mode);
        await tester.pumpWidget(_scoped(probe));
        expect(seen, expected, reason: '${mode.name} 的 isKidsMode');
      }
    });

    testWidgets('given 找不到 DisplayModeScope when 讀 isKidsMode then 讀全域 controller 不 throw', (tester) async {
      await displayModeController.setMode(DisplayMode.kids);
      bool? seen;
      await tester.pumpWidget(
        _unscoped(
          Builder(
            builder: (context) {
              seen = context.isKidsMode;
              return const SizedBox();
            },
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(seen, isTrue);
    });
  });

  group('pickModeText', () {
    test('given 各模式 when pickModeText then 兒童回 kids、其他回 standard', () async {
      await displayModeController.setMode(DisplayMode.standard);
      expect(pickModeText(_std, kids: _kid), _std);

      await displayModeController.setMode(DisplayMode.senior);
      expect(pickModeText(_std, kids: _kid), _std);

      await displayModeController.setMode(DisplayMode.kids);
      expect(pickModeText(_std, kids: _kid), _kid);

      await displayModeController.setMode(DisplayMode.standard);
      expect(pickModeText(_std, kids: _kid), _std);
    });

    testWidgets('given 在 initState 呼叫 when 兒童模式 then 不觸發 assert 並取得 kids 文字', (tester) async {
      await displayModeController.setMode(DisplayMode.kids);
      await tester.pumpWidget(_scoped(const _InitStateProbe()));

      expect(tester.takeException(), isNull);
      expect(find.text(_kid), findsOneWidget);
    });

    testWidgets('given initState 已決定的文字 when 之後切換模式 then 不會更新', (tester) async {
      await tester.pumpWidget(_scoped(const _InitStateProbe()));
      expect(find.text(_std), findsOneWidget);

      await displayModeController.setMode(DisplayMode.kids);
      await tester.pump();

      expect(find.text(_std), findsOneWidget, reason: 'pickModeText 不註冊依賴，文字在呼叫當下決定');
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
