import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/core/network/api_client.dart';
import 'package:flutter_application_1/models/forum_models.dart';
import 'package:flutter_application_1/models/page_info.dart';
import 'package:flutter_application_1/screens/forum/forum_board_view.dart';

ForumPost post(int id, {int likeCount = 0, bool isLiked = false}) => ForumPost(
  id: id,
  board: const ForumBoard(id: 2, slug: 'culture', name: '文化傳承'),
  title: '標題 $id',
  body: '內文',
  likeCount: likeCount,
  commentCount: 0,
  isPinned: false,
  isLiked: isLiked,
  isBookmarked: false,
  images: const [],
  createdAt: DateTime.now(),
  updatedAt: DateTime.now(),
  author: const ForumAuthor(displayName: 'Sayun'),
);

Widget wrap(Widget child) => MaterialApp(
  home: Scaffold(body: SizedBox(height: 800, child: child)),
);

void main() {
  testWidgets('按讚失敗時回滾到原本狀態', (tester) async {
    final completer = Completer<({bool liked, int likeCount})>();
    await tester.pumpWidget(
      wrap(
        ForumBoardView(
          loadPage: ({cursor, after}) async => ForumPostPage(
            pinned: const [],
            posts: [post(1, likeCount: 3)],
            pageInfo: PageInfo.end,
          ),
          toggleLike: (_, {required like}) => completer.future,
          toggleBookmark: (_, {required add}) async => add,
          onOpenPost: (_, {imageIndex}) {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('forum-post-like')));
    await tester.pump();
    expect(find.text('4'), findsOneWidget);

    completer.completeError(
      ApiException(statusCode: 500, code: 'UNKNOWN', message: '發生未知錯誤'),
    );
    await tester.pumpAndSettle();
    expect(find.text('3'), findsOneWidget);
    expect(find.byIcon(Icons.favorite_border), findsOneWidget);
  });

  testWidgets('捲到底時以 cursor 載入下一頁', (tester) async {
    final seenCursors = <String?>[];
    await tester.pumpWidget(
      wrap(
        ForumBoardView(
          loadPage: ({cursor, after}) async {
            seenCursors.add(cursor);
            if (cursor == null) {
              return ForumPostPage(
                pinned: const [],
                posts: [for (var i = 20; i > 0; i--) post(i)],
                pageInfo: const PageInfo(nextCursor: 'c1'),
              );
            }
            return ForumPostPage(
              pinned: const [],
              posts: [post(0)],
              pageInfo: PageInfo.end,
            );
          },
          toggleLike: (_, {required like}) async => (liked: like, likeCount: 0),
          toggleBookmark: (_, {required add}) async => add,
          onOpenPost: (_, {imageIndex}) {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.drag(find.byType(ListView), const Offset(0, -4000));
    await tester.pumpAndSettle();

    expect(seenCursors, [null, 'c1']);

    // 用固定距離拖曳只能保證觸發載入下一頁，不保證新那筆剛好落在視野內
    // （卡片高度一改就會失準），所以捲到看見為止再斷言。
    await tester.scrollUntilVisible(find.text('標題 0'), 300);
    expect(find.text('標題 0'), findsOneWidget);
  });
}
