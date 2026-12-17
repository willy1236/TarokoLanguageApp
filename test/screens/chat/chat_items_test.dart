// 聊天室清單項目：訊息與通話依時間混排，之間依本地日期插分隔，往上分頁前後同一天不重複。

import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/models/friend_message_model.dart';
import 'package:flutter_application_1/screens/chat/chat_items.dart';

FriendCall call(
  int id,
  DateTime at, {
  FriendCallKind kind = FriendCallKind.completed,
  int? durationSec,
}) => FriendCall(
  id: id,
  kind: kind,
  mine: true,
  createdAt: at,
  durationSec: durationSec,
);

FriendMessage msg(int id, DateTime at) =>
    FriendMessage(id: id, mine: id.isEven, body: 'm$id', createdAt: at);

/// 項目轉成好比對的字串：訊息是 id，分隔是「|月/日」。
List<String> describe(List<ChatItem> items) => [
  for (final item in items)
    switch (item) {
      ChatMessageItem(:final message) => '${message.id}',
      ChatCallItem(:final call) => 'c${call.id}',
      ChatDayDivider(:final day) =>
        '|${day.toLocal().month}/${day.toLocal().day}',
    },
];

void main() {
  test('UTC 時間以本地日期分天：台灣凌晨的訊息不跟前一天併在一起', () {
    final items = buildChatItems(
      [
        msg(2, DateTime(2026, 10, 12, 0, 30).toUtc()),
        msg(1, DateTime(2026, 10, 11, 23, 30).toUtc()),
      ],
      const [],
      reachedOldest: false,
    );
    expect(describe(items), ['2', '|10/12', '1']);
  });
}
