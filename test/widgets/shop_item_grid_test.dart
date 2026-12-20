// 道具格線的版面：不多留空白，內容變高時也不會被切到。

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/core/constants/app_typography.dart';
import 'package:flutter_application_1/shared/widgets/shop_item_card.dart';

Widget _app(List<Widget> cards, {double textScale = 1}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(
      padding: const EdgeInsets.only(top: 50, bottom: 24),
      textScaler: TextScaler.linear(textScale),
    ),
    child: Material(
      child: SingleChildScrollView(child: ShopItemGrid(children: cards)),
    ),
  ),
);

ShopItemCard _card(String name, {String? locked}) => ShopItemCard(
  name: name,
  subtitle: '金',
  price: 200,
  isGold: false,
  icon: Icons.face_rounded,
  lockedText: locked,
  actionLabel: '兌換',
  actionKind: ShopActionKind.purchase,
  onAction: () {},
);

void main() {
  testWidgets('有狀態列的裝置上，第一列緊貼格線上緣；按鈕下方只留卡片內距', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app([_card('頭像 1')]));

    final card = tester.getRect(find.byType(ShopItemCard));
    expect(card.top, tester.getTopLeft(find.byType(ShopItemGrid)).dy);
    final button = tester.getRect(
      find
          .ancestor(of: find.text('兌換'), matching: find.byType(Container))
          .first,
    );
    expect(card.bottom - button.bottom, lessThan(12));
  });

  testWidgets('同列的已擁有、已配戴與未擁有卡片，按鈕等高且對齊', (tester) async {
    ShopItemCard owned(String label, VoidCallback? onAction) => ShopItemCard(
      name: '頭像',
      subtitle: '金',
      price: 200,
      isGold: false,
      icon: Icons.face_rounded,
      owned: true,
      actionLabel: label,
      onAction: onAction,
    );
    await tester.pumpWidget(
      _app([_card('頭像'), owned('配戴', () {}), owned('已配戴', null)]),
    );

    final buttons = [
      for (final label in ['兌換', '配戴', '已配戴'])
        tester.getRect(
          find
              .ancestor(of: find.text(label), matching: find.byType(Container))
              .first,
        ),
    ];
    expect({for (final b in buttons) (b.top, b.bottom)}, hasLength(1));
  });

  testWidgets('窄螢幕、最大字級、長名稱與解鎖條件都放得下，同列等高', (tester) async {
    tester.view.physicalSize = const Size(280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _app([
        _card('頭像 1'),
        _card('名字特別長會換好幾行的頭像框'),
        _card('頭像 3', locked: '連續簽到三十天並完成所有測驗後解鎖'),
        _card('頭像 4'),
      ], textScale: AppTypography.maxSeniorTextScale),
    );

    expect(tester.takeException(), isNull);
    final cards = find.byType(ShopItemCard);
    final heights = [
      for (var i = 0; i < 3; i++) tester.getSize(cards.at(i)).height,
    ];
    expect(heights.toSet(), hasLength(1));
    expect(
      tester.getSize(cards.at(3)).width,
      tester.getSize(cards.at(0)).width,
    );
  });
}
