// 活動「加入日曆」：系統日曆帶入的內容、Google Calendar 網址，以及打不開時的退路。

import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/models/event_model.dart';
import 'package:flutter_application_1/screens/events/widgets/add_to_calendar.dart';

final _start = DateTime.utc(2026, 12, 1, 2, 30);

EventDetail _event({
  DateTime? endsAt,
  String? location = '部落活動中心',
  String? address = '秀林鄉富世村 12 號／部落活動中心',
  String? description = '一起來跳舞',
}) => EventDetail(
  id: 42,
  title: '部落豐年祭',
  description: description,
  startsAt: _start,
  endsAt: endsAt,
  location: location,
  address: address,
  status: 'active',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Google Calendar 網址', () {
    test('時間用 UTC、帶入標題地點說明', () {
      final uri = googleCalendarUri(
        _event(endsAt: DateTime.utc(2026, 12, 1, 5)),
      );
      expect(uri.host, 'calendar.google.com');
      expect(uri.path, '/calendar/render');
      final q = uri.queryParameters;
      expect(q['action'], 'TEMPLATE');
      expect(q['text'], '部落豐年祭');
      expect(q['dates'], '20261201T023000Z/20261201T050000Z');
      expect(q['location'], '秀林鄉富世村 12 號／部落活動中心');
      expect(q['details'], startsWith('一起來跳舞\n\n'));
      expect(q['details'], contains('活動編號 42'));
    });
  });
}
