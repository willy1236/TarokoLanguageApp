// 觸控範圍：底部導航列整條都點得到、平板的返回鍵放大而手機維持 48。

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/shared/widgets/app_back_button.dart';
import 'package:flutter_application_1/shared/widgets/truku_bottom_tab.dart';

void _setSize(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  for (final (size, senior) in [
    (const Size(320, 640), true),
    (const Size(390, 844), false),
    (const Size(1024, 1366), false),
    (const Size(1024, 1366), true),
  ]) {
    testWidgets('導航列圖示之間與上下留白都點得到（$size，精簡 $senior）', (tester) async {
      _setSize(tester, size);
      final taps = <int>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            bottomNavigationBar: TrukuBottomTab(
              currentIndex: 0,
              onTap: taps.add,
              seniorMode: senior,
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);

      final bar = tester.getRect(find.byType(TrukuBottomTab));
      for (final y in [bar.top + 3, bar.center.dy, bar.bottom - 3]) {
        taps.clear();
        var count = 0;
        for (var x = bar.left + 10; x < bar.right - 10; x += 10) {
          await tester.tapAt(Offset(x, y));
          count++;
        }
        expect(taps.length, count, reason: 'y=$y 有點不到的地方');
        expect(taps.toSet(), {0, 1, 2, 3, 4});
      }
    });
  }

  for (final (size, expected) in [
    (const Size(390, 844), 48.0),
    (const Size(844, 390), 48.0),
    (const Size(1024, 1366), 64.0),
  ]) {
    testWidgets('返回鍵在 $size 的觸控範圍是 $expected', (tester) async {
      _setSize(tester, size);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: Center(child: AppBackButton())),
        ),
      );
      expect(tester.getSize(find.byType(AppBackButton)), Size.square(expected));
    });
  }
}
