// 活動詳情頂端的圖片輪播：所有人看照片，發起人在上面直接新增、刪除。
//
// 這支取代的人工測試：用發起人帳號在正式後端上傳、刪除照片，看輪播、頁數指示、
// 上限、錯誤訊息對不對——每試一次都會在活動上留下或刪掉真的照片。

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/main.dart' show scaffoldMessengerKey;
import 'package:flutter_application_1/screens/events/event_detail_screen.dart';
import 'package:flutter_application_1/screens/events/widgets/event_detail_hero.dart';
import 'package:flutter_application_1/services/account_lock_controller.dart';
import 'package:flutter_application_1/shared/utils/pick_images.dart';

import '../helpers/widget_test_helpers.dart';

const _detailPath = '/api/events/1';
const _uploadPath = '/api/events/1/images';

List<Map<String, Object?>> _images(Iterable<int> ids) => [
  for (final id in ids) {'id': id, 'url': 'https://example.invalid/$id.jpg'},
];

Map<String, Object?> _detail({
  required bool isHost,
  List<int> imageIds = const [],
}) => {
  'id': 1,
  'is_host': isHost,
  'title': '部落豐年祭',
  'starts_at': '2026-12-01T10:00:00Z',
  'status': 'active',
  'effective_status': 'active',
  'participant_count': 5,
  'images': _images(imageIds),
};

Map<String, Object?> _routes(
  Map<String, Object?> detail, [
  Map<String, Object?> extra = const {},
]) => {
  _detailPath: detail,
  '/api/events/1/reminders': {'reminders': <dynamic>[]},
  ...extra,
};

Future<void> _open(WidgetTester tester) async {
  await tester.pumpWidget(
    MaterialApp(
      scaffoldMessengerKey: scaffoldMessengerKey,
      home: const EventDetailScreen(eventId: 1),
    ),
  );
  await tester.pumpAndSettle();
}

/// 換掉挑圖：記下要求的張數上限，回傳 [count] 張假 JPEG。
List<int> _fakePicker({int count = 1, String? skippedNotice}) {
  final limits = <int>[];
  pickImagesForUpload = ({required int limit, required int maxBytes}) async {
    limits.add(limit);
    return (
      images: [
        for (var i = 0; i < count; i++) Uint8List.fromList([i]),
      ],
      skippedNotice: skippedNotice,
    );
  };
  return limits;
}

final _originalPicker = pickImagesForUpload;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    stubCommonChannels();
    accountLockController.setLocked(false);
  });

  tearDown(() {
    restoreHttp();
    pickImagesForUpload = _originalPicker;
  });

  group('發起人刪除', () {
    testWidgets('確認後刪除，停在相鄰的下一張', (tester) async {
      installMockClient(
        _routes(_detail(isHost: true, imageIds: [1, 2, 3]), {
          '/api/events/1/images/2': {
            'ok': true,
            'images': _images([1, 3]),
          },
        }),
      );
      await _open(tester);
      await tester.drag(find.byType(PageView), const Offset(-500, 0));
      await tester.pumpAndSettle();
      expect(find.text('2／3'), findsOneWidget);

      await tester.tap(find.byTooltip('刪除這張照片'));
      await tester.pumpAndSettle();
      expect(find.text('刪除這張照片？'), findsOneWidget);
      await tester.tap(find.text('刪除'));
      await tester.pumpAndSettle();

      expect(find.text('2／2'), findsOneWidget);
    });
  });

  group('全螢幕與網址過期', () {
    testWidgets('網址過期自動重取詳情有次數上限，手動重試不受限', (tester) async {
      var detailCalls = 0;
      installMockClient(
        _routes(_detail(isHost: false, imageIds: [1, 2])),
        onRequest: (r) {
          if (r.url.path == _detailPath) detailCalls++;
        },
      );
      await _open(tester);
      expect(detailCalls, 1);

      // 測試環境無法真的讓 CachedNetworkImage 進 errorWidget，直接驅動回報的接縫，
      // 模擬每次重取後照片仍然載不起來的最壞情況。
      EventDetailHero hero() =>
          tester.widget<EventDetailHero>(find.byType(EventDetailHero));
      for (var i = 0; i < 10; i++) {
        hero().onImageExpired!();
        await tester.pumpAndSettle();
      }
      expect(detailCalls, 1 + 3);

      hero().onImageRetryTap!();
      await tester.pumpAndSettle();
      expect(detailCalls, 1 + 3 + 1);
    });
  });

  testWidgets('過期重取還在路上時上傳成功：晚回來的舊詳情不會蓋掉新照片', (tester) async {
    _fakePicker();
    var detailCalls = 0;
    installMockClient(
      _routes(_detail(isHost: true, imageIds: [1]), {
        _uploadPath: jsonResponse({
          'images': _images([1, 2]),
        }, status: 201),
      }),
      onRequest: (r) {
        if (r.url.path == _detailPath) detailCalls++;
      },
      // 進頁後的重取晚 2 秒才回來，期間完成上傳。
      delayFor: (r) => r.url.path == _detailPath && detailCalls > 1
          ? const Duration(seconds: 2)
          : Duration.zero,
    );
    await _open(tester);

    tester
        .widget<EventDetailHero>(find.byType(EventDetailHero))
        .onImageExpired!();
    await tester.pump();
    await tester.tap(find.byTooltip('新增照片'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('2／2'), findsOneWidget);

    await tester.pumpAndSettle(const Duration(seconds: 3));
    expect(detailCalls, 2);
    expect(find.text('2／2'), findsOneWidget);
  });
}
