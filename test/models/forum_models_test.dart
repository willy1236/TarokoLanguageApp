import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/models/forum_models.dart';

void main() {
  group('groupComments', () {
    ForumComment comment(int id, {int? parent}) => ForumComment(
      id: id,
      postId: 1024,
      parentCommentId: parent,
      body: 'c$id',
      likeCount: 0,
      isLiked: false,
      isDeleted: false,
      createdAt: DateTime.parse('2026-08-01T11:00:00.000Z'),
      author: const ForumAuthor(displayName: 'A'),
    );

    test('孤兒回覆（parent 不在本頁）被丟棄而非造成崩潰', () {
      final threads = groupComments([comment(1)], [comment(9, parent: 99)]);

      expect(threads, hasLength(1));
      expect(threads.single.replies, isEmpty);
    });
  });
}
