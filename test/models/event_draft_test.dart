import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/models/event_draft.dart';
import 'package:flutter_application_1/models/event_model.dart';
import 'package:flutter_application_1/models/picked_location.dart';

void main() {
  final now = DateTime(2026, 9, 11, 12);
  final future = DateTime(2026, 9, 20, 10);

  EventDraft valid({DateTime? startsAt, DateTime? deadline, String max = ''}) =>
      EventDraft(
        title: '走讀',
        description: '說明',
        address: '秀林鄉',
        startsAt: startsAt ?? future,
        registrationDeadline: deadline,
        maxParticipantsText: max,
        category: '走讀',
      );

  EventDetail detail() => EventDetail(
    id: 1,
    title: '走讀',
    description: '說明',
    startsAt: future,
    location: '部落',
    address: '秀林鄉',
    contactEmail: 'a@b.c',
    reminderNote: '帶水',
    maxParticipants: 20,
    category: '走讀',
    status: 'active',
  );

  group('validate', () {
    test('建立時檢查開始時間與報名截止', () {
      expect(
        const EventDraft(
          title: 't',
          description: 'd',
          address: 'a',
          category: '族語',
        ).validate(creating: true, now: now),
        '請選擇活動開始時間',
      );
      expect(
        valid(startsAt: now).validate(creating: true, now: now),
        '活動時間需為未來',
      );
      expect(
        valid(deadline: future.add(const Duration(hours: 1)))
            .validate(creating: true, now: now),
        '報名截止時間不能晚於活動開始時間',
      );
    });

    test('建立時檢查活動結束與報名開始', () {
      EventDraft withTimes({DateTime? ends, DateTime? regStart}) => EventDraft(
        title: '走讀',
        description: '說明',
        address: '秀林鄉',
        startsAt: future,
        endsAt: ends,
        registrationStartsAt: regStart,
        category: '走讀',
      );
      expect(
        withTimes(ends: future).validate(creating: true, now: now),
        '活動結束時間需晚於開始時間',
      );
      expect(
        withTimes(ends: future.add(const Duration(days: 31)))
            .validate(creating: true, now: now),
        '活動最長 30 天',
      );
      expect(
        withTimes(regStart: now).validate(creating: true, now: now),
        '報名開始時間需為未來，或留空表示立即開放',
      );
      expect(
        withTimes(regStart: future).validate(creating: true, now: now),
        '報名開始時間需早於活動開始時間',
      );
      final ok = withTimes(
        ends: future.add(const Duration(hours: 2)),
        regStart: now.add(const Duration(days: 1)),
      );
      expect(ok.validate(creating: true, now: now), isNull);
      final body = ok.toCreateBody();
      expect(
        body['ends_at'],
        future.add(const Duration(hours: 2)).toUtc().toIso8601String(),
      );
      expect(
        body['registration_starts_at'],
        now.add(const Duration(days: 1)).toUtc().toIso8601String(),
      );
    });
  });

  group('地圖選點', () {
    EventDetail withCoords() => EventDetail(
      id: 1,
      title: '走讀',
      description: '說明',
      startsAt: future,
      location: '富世部落活動中心',
      address: '花蓮縣秀林鄉富世村 12 號',
      latitude: 24.15,
      longitude: 121.62,
      status: 'active',
    );

    EventDraft edited(
      EventDetail e, {
      String? address,
      PickedLocation? picked,
    }) {
      final d = EventDraft.fromDetail(e);
      return EventDraft(
        title: d.title,
        description: d.description,
        address: address ?? d.address,
        picked: picked ?? d.picked,
      );
    }

    test('編輯時手動改地址：清除座標與地點名稱（都送 null）', () {
      final e = withCoords();
      expect(edited(e, address: '花蓮縣秀林鄉崇德村').toPatchBody(e), {
        'location': null,
        'address': '花蓮縣秀林鄉崇德村',
        'latitude': null,
        'longitude': null,
      });
    });
  });

  group('toPatchBody', () {
    test('只送有變動的欄位，清空送空字串', () {
      final e = detail();
      final d = EventDraft.fromDetail(e);
      final edited = EventDraft(
        title: d.title,
        description: '新說明',
        address: d.address,
        startsAt: d.startsAt,
        contactEmail: d.contactEmail,
        contactPhone: d.contactPhone,
        maxParticipantsText: d.maxParticipantsText,
        category: null,
        reminderNote: '',
      );
      expect(edited.toPatchBody(e), {
        'description': '新說明',
        'category': '',
        'reminder_note': '',
      });
    });

    EventDraft editedFrom(
      EventDetail e, {
      String? title,
      String? max,
      DateTime? startsAt,
      DateTime? deadline,
    }) {
      final d = EventDraft.fromDetail(e);
      return EventDraft(
        title: title ?? d.title,
        description: d.description,
        address: d.address,
        startsAt: startsAt ?? d.startsAt,
        registrationDeadline: deadline ?? d.registrationDeadline,
        contactEmail: d.contactEmail,
        contactPhone: d.contactPhone,
        maxParticipantsText: max ?? d.maxParticipantsText,
        category: d.category,
        reminderNote: d.reminderNote,
      );
    }

    test('名額清空送 null（不限名額），不是空字串', () {
      final e = detail();
      final body = editedFrom(e, max: ' ').toPatchBody(e);
      expect(body, {'max_participants': null});
      expect(body.containsKey('max_participants'), isTrue);
    });
  });
}
