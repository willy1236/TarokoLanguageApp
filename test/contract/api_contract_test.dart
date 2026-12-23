// 後端格式契約的離線防線。
//
// 做什麼：把 api_inspector 錄下來的「真實後端回應」餵進對應的 model.fromJson，
// 確認解析不丟例外。後端改欄位名或型別 → 重錄 fixture → 這裡就紅在確切的 model 上，
// 不必等實機點一遍才發現。
//
// 不需要裝置、不需要網路，可進 CI。
//
// fixture 還沒錄製時，該筆會 skip 而不是通過 —— 不要讓沒錄的端點看起來像有防護。
// 錄製方式見 integration_test/api_inspector_test.dart 檔頭。

import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/models/admin_models.dart';
import 'package:flutter_application_1/models/article_models.dart';
import 'package:flutter_application_1/models/content_category.dart';
import 'package:flutter_application_1/models/data_source_models.dart';
import 'package:flutter_application_1/models/event_model.dart';
import 'package:flutter_application_1/models/friend_message_model.dart';
import 'package:flutter_application_1/models/history_models.dart';
import 'package:flutter_application_1/models/inbox_models.dart';
import 'package:flutter_application_1/models/forum_models.dart';
import 'package:flutter_application_1/models/level_info.dart';
import 'package:flutter_application_1/models/listening_models.dart';
import 'package:flutter_application_1/models/millet_transaction.dart';
import 'package:flutter_application_1/models/quiz_models.dart';
import 'package:flutter_application_1/models/quiz_scope.dart';
import 'package:flutter_application_1/models/shop_item.dart';
import 'package:flutter_application_1/models/terms_models.dart';
import 'package:flutter_application_1/models/user_model.dart';
import 'package:flutter_application_1/models/video_models.dart';
import 'package:flutter_application_1/models/video_upload.dart';
import 'package:flutter_application_1/services/account_service.dart';
import 'package:flutter_application_1/services/notification_summary_service.dart';

import '../helpers/fixtures.dart';

/// 一筆契約：fixture 檔名 + 怎麼把它解析成 model。
/// [parse] 丟例外就代表 app 在真實資料上會炸。
class _Contract {
  final String fixture;
  final String model;
  final void Function(Map<String, dynamic> json) parse;

  const _Contract(this.fixture, this.model, this.parse);
}

/// 把清單型回應的每一筆都解析一次。空清單不算通過也不算失敗（見下方 test）。
void Function(Map<String, dynamic>) _each(
  String key,
  void Function(Map<String, dynamic>) parseItem,
) {
  return (json) {
    final list = json[key] as List<dynamic>? ?? const [];
    for (final item in list) {
      parseItem(item as Map<String, dynamic>);
    }
  };
}

/// 分頁列表：先確認回應真的帶 `page_info`，再解析。
/// 沒有這層檢查的話，後端拿掉 page_info 時 PageInfo 會默默當成「沒有下一頁」，契約照樣通過。
void Function(Map<String, dynamic>) _paged(
  void Function(Map<String, dynamic>) parse,
) {
  return (json) {
    expect(
      json['page_info'],
      isA<Map<String, dynamic>>(),
      reason: '分頁列表應該帶 page_info',
    );
    parse(json);
  };
}

/// 分類清單：先確認真的有 `categories`，再逐筆解析。
/// CategoryService 少了這個 key 會丟例外；契約這裡也不讓它默默當成空清單通過。
void _categories(Map<String, dynamic> json) {
  expect(json['categories'], isA<List<dynamic>>(), reason: '應該帶 categories');
  _each('categories', ContentCategory.fromJson)(json);
}

/// 部分端點包了 {data: {...}} 信封（service 端用 ApiClient.unwrapData 拆）。
Map<String, dynamic> _unwrap(Map<String, dynamic> json) =>
    (json['data'] as Map<String, dynamic>?) ?? json;

final List<_Contract> _contracts = [
  _Contract('get_api_me.json', 'UserModel', UserModel.fromJson),
  _Contract(
    'get_api_levels.json',
    'LevelInfo',
    _each('levels', LevelInfo.fromJson),
  ),
  _Contract(
    'get_api_shop_items.json',
    'ShopItem',
    _each('items', ShopItem.fromJson),
  ),
  _Contract(
    'get_api_millet_transactions.json',
    'MilletTransactionListResult',
    _paged(MilletTransactionListResult.fromJson),
  ),
  _Contract(
    'get_api_friend_messages.json',
    'FriendMessage',
    _paged(_each('messages', FriendMessage.fromJson)),
  ),
  // 聊天室靠 partner.unavailable 決定能不能傳訊，欄位改名會默默變成「永遠可傳」。
  _Contract('get_api_friend_messages.json', 'ChatPartner', (json) {
    final partner = json['partner'] as Map<String, dynamic>;
    expect(partner['unavailable'], isA<bool>());
    ChatPartner.fromJson(partner);
  }),
  _Contract(
    'get_api_videos.json',
    'VideoListResponse',
    _paged(VideoListResponse.fromJson),
  ),
  _Contract(
    'get_api_videos_sort_popular.json',
    'VideoListResponse(popular)',
    _paged(VideoListResponse.fromJson),
  ),
  _Contract('get_api_video_detail.json', 'VideoDetail', VideoDetail.fromJson),
  _Contract(
    'get_api_video_detail_youtube.json',
    'VideoDetail(youtube)',
    VideoDetail.fromJson,
  ),
  _Contract(
    'get_api_videos_search_q_a_range_1m.json',
    'VideoListResponse(search)',
    _paged(VideoListResponse.fromJson),
  ),
  _Contract(
    'get_api_videos_bookmarks.json',
    'VideoListResponse(bookmarks)',
    _paged(VideoListResponse.fromJson),
  ),
  _Contract(
    'get_api_videos_likes.json',
    'VideoListResponse(likes)',
    _paged(VideoListResponse.fromJson),
  ),
  _Contract(
    'get_api_articles.json',
    'ArticleListResponse(list)',
    _paged(ArticleListResponse.fromJson),
  ),
  _Contract(
    'get_api_articles_bookmarks.json',
    'ArticleListResponse(bookmarks)',
    _paged(ArticleListResponse.fromJson),
  ),
  _Contract(
    'get_api_articles_likes.json',
    'ArticleListResponse(likes)',
    _paged(ArticleListResponse.fromJson),
  ),
  _Contract(
    'get_api_history.json',
    'HistoryListResult',
    _paged(HistoryListResult.fromJson),
  ),
  _Contract(
    'get_api_articles_search_q_a_range_1m.json',
    'ArticleListResponse',
    _paged(ArticleListResponse.fromJson),
  ),
  _Contract(
    'get_api_events_scope_all.json',
    'EventSummary',
    _each('events', EventSummary.fromJson),
  ),
  _Contract(
    'get_api_events_search_q_a_range_1m.json',
    'EventSummary(search)',
    _paged(_each('events', EventSummary.fromJson)),
  ),
  _Contract(
    'get_api_events.json',
    'EventSummary(list)',
    _paged(_each('events', EventSummary.fromJson)),
  ),
  _Contract(
    'get_api_events_category.json',
    'EventSummary(category)',
    _paged(_each('events', EventSummary.fromJson)),
  ),
  // 分類清單（T-21）：一般使用者與後台的格式相同，只是後台 count 算全部狀態。
  for (final f in [
    'get_api_events_categories.json',
    'get_api_articles_categories.json',
    'get_api_videos_categories.json',
    'get_api_admin_categories_events.json',
    'get_api_admin_categories_articles.json',
    'get_api_admin_categories_videos.json',
  ])
    _Contract(f, 'ContentCategory', _categories),
  _Contract(
    'get_api_events_mine.json',
    'EventSummary(mine)',
    _paged(_each('events', EventSummary.fromJson)),
  ),
  _Contract(
    'get_api_events_joined_tab_active.json',
    'EventSummary(joined)',
    _paged(_each('events', EventSummary.fromJson)),
  ),
  _Contract(
    'get_api_events_likes.json',
    'EventSummary(likes)',
    _paged(_each('events', EventSummary.fromJson)),
  ),
  _Contract(
    'get_api_events_bookmarks.json',
    'EventSummary(bookmarks)',
    _paged(_each('events', EventSummary.fromJson)),
  ),
  _Contract('get_api_event_detail.json', 'EventDetail', EventDetail.fromJson),
  _Contract(
    'get_api_forum_search_q_a_range_1m.json',
    'ForumPostPage(search)',
    _paged(ForumPostPage.fromJson),
  ),
  _Contract(
    'get_api_forum_posts.json',
    'ForumPostPage',
    _paged(ForumPostPage.fromJson),
  ),
  _Contract(
    'get_api_forum_boards_general_posts.json',
    'ForumPostPage(board)',
    _paged(ForumPostPage.fromJson),
  ),
  _Contract(
    'get_api_forum_bookmarks.json',
    'ForumPostPage(bookmarks)',
    _paged(ForumPostPage.fromJson),
  ),
  _Contract(
    'get_api_forum_hidden_posts.json',
    'ForumPostPage(hidden)',
    _paged(ForumPostPage.fromJson),
  ),
  _Contract(
    'get_api_forum_post_detail.json',
    'ForumPost(detail)',
    (j) => ForumPost.fromJson(j['post'] as Map<String, dynamic>),
  ),
  _Contract(
    'get_api_forum_post_comments.json',
    'ForumCommentPage',
    _paged(ForumCommentPage.fromJson),
  ),
  _Contract(
    'get_api_forum_posts_likes.json',
    'ForumLikedPostPage',
    _paged(ForumLikedPostPage.fromJson),
  ),
  _Contract(
    'get_api_forum_comments_likes.json',
    'ForumLikedCommentPage',
    _paged(ForumLikedCommentPage.fromJson),
  ),
  _Contract('get_api_terms.json', 'TermsStatus', TermsStatus.fromJson),
  _Contract('get_api_data_sources.json', 'DataSources', DataSources.fromJson),
  _Contract(
    'get_api_account_status.json',
    'AccountStatus',
    AccountStatus.fromJson,
  ),
  // service 在欄位缺少時當作開啟，改名會默默變成「永遠開」，所以這裡直接檢查型別。
  _Contract(
    'get_api_me_notification_settings.json',
    'NotificationSettingsService',
    (json) => expect(json['tribe_events'], isA<bool>()),
  ),
  _Contract(
    'get_api_notifications_summary.json',
    'NotificationSummary',
    NotificationSummary.fromJson,
  ),
  _Contract('get_api_inbox.json', 'InboxPage', _paged(InboxPage.fromJson)),
  _Contract(
    'post_api_quiz_start.json',
    'QuizSession',
    (json) => QuizSession.fromJson(_unwrap(json)),
  ),
  _Contract(
    'post_api_listening_start.json',
    'ListeningSession',
    (json) => ListeningSession.fromJson(_unwrap(json)),
  ),
];

/// 後台端點一律用 uid 指定使用者，開關開啟後照舊回 uid，不做剝除回放。
final List<_Contract> _adminContracts = [
  for (final f in [
    'get_api_admin_videos.json',
    'get_api_admin_videos_status_processing.json',
    'get_api_admin_videos_status_failed.json',
    'get_api_admin_videos_status_archived.json',
    'get_api_admin_videos_source_youtube.json',
  ])
    _Contract(f, 'AdminVideo', _paged(_each('videos', AdminVideo.fromJson))),
  for (final f in [
    'post_api_admin_videos_youtube_preview.json',
    'post_api_admin_videos_youtube_preview_new.json',
  ])
    _Contract(f, 'AdminYouTubePreview', AdminYouTubePreview.fromJson),
  _Contract(
    'get_api_admin_forum_reports.json',
    'AdminReport',
    _each('reports', (json) {
      // 改名的話「檢舉後已修改」會默默消失，所以直接檢查欄位在不在。
      expect(json['target_changed'], isA<bool>());
      expect(json.containsKey('target_snapshot'), isTrue);
      AdminReport.fromJson(json);
    }),
  ),
  _Contract(
    'get_api_admin_moderation_cases.json',
    'AdminCase',
    _each('cases', AdminCase.fromJson),
  ),
  _Contract(
    'get_api_admin_mutes.json',
    'AdminMute',
    _each('mutes', AdminMute.fromJson),
  ),
  _Contract(
    'get_api_admin_announcements.json',
    'AdminAnnouncement',
    _each('announcements', AdminAnnouncement.fromJson),
  ),
  _Contract(
    'get_api_admin_appeals.json',
    'AdminAppeal',
    _each('appeals', AdminAppeal.fromJson),
  ),
  _Contract(
    'get_api_admin_banned_words.json',
    'AdminBannedWord',
    _each('words', AdminBannedWord.fromJson),
  ),
  _Contract(
    'get_api_admin_question_reports.json',
    'AdminQuestionReport',
    _paged(_each('reports', AdminQuestionReport.fromJson)),
  ),
  _Contract(
    'get_api_admin_users_lookup.json',
    'AdminUserLookup',
    (json) => AdminUserLookup.fromJson(json['user'] as Map<String, dynamic>),
  ),
  _Contract(
    'get_api_admin_users_roles.json',
    'AdminRoleUser',
    _each('users', AdminRoleUser.fromJson),
  ),
  _Contract(
    'get_api_admin_millet_reconcile.json',
    'AdminMilletReconcile',
    AdminMilletReconcile.fromJson,
  ),
  _Contract(
    'get_api_admin_millet_transactions.json',
    'MilletTransactionListResult',
    _paged(MilletTransactionListResult.fromJson),
  ),
];

/// 回應裡是自己的 uid，開關開啟後照舊保留，不能剝掉。
const _ownUidFixtures = {'get_api_me.json', 'patch_api_me.json'};

/// 模擬後端開關 FRIEND_CODE_ENFORCE 開啟：拿掉所有「他人 uid」欄位。
Object? _withoutOthersUid(Object? json) => switch (json) {
  Map() => <String, dynamic>{
    for (final e in json.entries)
      if (!removedUidKeys.contains(e.key))
        e.key as String: _withoutOthersUid(e.value),
  },
  List() => <dynamic>[for (final e in json) _withoutOthersUid(e)],
  _ => json,
};

void main() {
  group('開關 FRIEND_CODE_ENFORCE 開啟後（錄製回應拿掉他人 uid 再回放）', () {
    for (final c in _contracts.where(
      (c) => !_ownUidFixtures.contains(c.fixture),
    )) {
      test('${c.fixture} → ${c.model}', () {
        if (!hasFixture(c.fixture)) {
          markTestSkipped('尚未錄製 ${c.fixture}');
          return;
        }
        c.parse(
          _withoutOthersUid(loadFixtureMap(c.fixture)) as Map<String, dynamic>,
        );
      });
    }
  });

  group('後端回應契約（離線回放錄製的真實回應）', () {
    for (final c in [..._contracts, ..._adminContracts]) {
      test('${c.fixture} → ${c.model}', () {
        if (!hasFixture(c.fixture)) {
          markTestSkipped(
            '尚未錄製 ${c.fixture} —— 見 integration_test/api_inspector_test.dart 檔頭',
          );
          return;
        }
        // 解析丟例外 = 真實資料會讓 app 炸掉，讓例外原樣往上拋比包裝更好讀。
        c.parse(loadFixtureMap(c.fixture));
      });
    }
  });

  test('至少錄過一個 fixture（全空代表錄製流程沒跑或沒接上）', () {
    final recorded = _contracts.where((c) => hasFixture(c.fixture)).length;
    if (recorded == 0) {
      markTestSkipped(
        '尚未錄製任何 fixture。第一次請跑：\n'
        '  flutter test integration_test/api_inspector_test.dart -d <device> '
        '--dart-define=RECORD_FIXTURES=true > fixtures.log\n'
        '  dart run tool/extract_fixtures.dart fixtures.log',
      );
      return;
    }
    expect(recorded, greaterThan(0));
  });

  // 選範圍的新格式要等後端上線才錄得到，先用規格範例確認解析得了。
  test('api_spec/get_api_levels_sentences.json → LevelInfo（規格範例，帶句子數）', () {
    final json = loadSpecFixtureMap('get_api_levels_sentences.json');
    final levels = [
      for (final l in json['levels'] as List<dynamic>)
        LevelInfo.fromJson(l as Map<String, dynamic>),
    ];
    expect(levels, isNotEmpty);
    expect(levels.every((l) => l.sentenceCount > 0), isTrue);
  });

  test('api_spec/post_api_quiz_start_scope.json → QuizSession（規格範例，帶範圍）', () {
    final session = QuizSession.fromJson(
      loadSpecFixtureMap('post_api_quiz_start_scope.json'),
    );
    expect(session.scope, QuizScope.mixed);
    expect(session.conflictingScope, isNull);
    expect(session.questions.map((q) => q.isSentence), [false, true]);
    expect(session.questions.first.imageUrl, isNotEmpty);
    expect(session.questions.last.imageUrl, isNull);
  });

  test('api_spec/get_api_history_quiz_detail_scope.json → QuizHistoryDetail（規格範例，帶句子題）', () {
    final detail = QuizHistoryDetail.fromJson(
      loadSpecFixtureMap('get_api_history_quiz_detail_scope.json'),
    );
    expect(detail.results.map((r) => r.isSentence), [false, true]);
    expect(detail.results.map((r) => r.detail.type), ['word', 'sentence']);
    expect(detail.results.every((r) => r.audioUrl!.isNotEmpty), isTrue);
    expect(detail.results.first.imageUrl, isNotEmpty);
    expect(detail.results.last.imageUrl, isNull);
    expect(detail.results.last.detail.context, isNotEmpty);
  });

  test('api_spec/get_api_history_scope.json → HistoryListResult（規格範例，帶範圍）', () {
    final result = HistoryListResult.fromJson(
      loadSpecFixtureMap('get_api_history_scope.json'),
    );
    expect(result.records.map((r) => r.scope), [
      QuizScope.mixed,
      QuizScope.sentence,
    ]);
    expect(result.records.map((r) => r.scopeLabel), ['單字＋句子', '句子']);
  });

  test(
    'api_spec/post_api_listening_start_scope.json → ListeningSession（規格範例，帶範圍）',
    () {
      final session = ListeningSession.fromJson(
        loadSpecFixtureMap('post_api_listening_start_scope.json'),
      );
      expect(session.mode, isNull);
      expect(session.scope, QuizScope.mixed);
      expect(session.conflictingScope, isNull);
      expect(session.questions.map((q) => q.isSentence), [false, true]);
      expect(session.questions.map((q) => q.answerLang), [
        ListeningAnswerLang.zh,
        ListeningAnswerLang.truku,
      ]);
      expect(session.questions.first.imageUrl, isNotEmpty);
      expect(session.questions.last.imageUrl, isNull);
    },
  );

  test('api_spec/post_api_listening_submit_scope.json → ListeningResult（規格範例，帶句子題）', () {
    final result = ListeningResult.fromJson(
      loadSpecFixtureMap('post_api_listening_submit_scope.json'),
    );
    expect(result.mode, isNull);
    expect(result.results.map((r) => r.isSentence), [false, true]);
    expect(result.results.map((r) => r.detail.type), ['word', 'sentence']);
    expect(result.results.first.imageUrl, isNotEmpty);
    expect(result.results.first.detail.imageUrl, isNotEmpty);
    expect(result.results.last.imageUrl, isNull);
    expect(result.results.last.detail.context, isNotEmpty);
  });

  // 上架 YouTube 會寫正式資料，不錄製，用規格範例確認解析得了。
  test(
    'api_spec/post_api_admin_videos_youtube.json → AdminVideo（規格範例，上架 YouTube）',
    () {
      final json = loadSpecFixtureMap('post_api_admin_videos_youtube.json');
      final video = AdminVideo.fromJson(json['video'] as Map<String, dynamic>);
      expect(video.isYouTube, isTrue);
      expect(video.status, 'ready');
      expect(video.youtubeVideoId, isNotEmpty);
      expect(video.embeddable, isTrue);
    },
  );

  // 建立上傳會在正式環境寫入影片並開雲端工作階段，不錄製，用規格範例確認解析得了。
  test('api_spec/post_api_admin_videos_upload.json → AdminVideo＋UploadSession（規格範例，上傳影片檔）', () {
    final json = loadSpecFixtureMap('post_api_admin_videos_upload.json');
    final video = AdminVideo.fromJson(json['video'] as Map<String, dynamic>);
    expect(video.source, 'hls');
    expect(video.status, 'processing');
    final session = UploadSession.fromJson(
      json['upload'] as Map<String, dynamic>,
    );
    expect(session.sessionUrl.scheme, 'https');
    expect(session.size, greaterThan(0));
    expect(session.chunkMultiple, 262144);
  });

  // 修改影片會寫正式資料，不錄製，用規格範例確認解析得了。
  test('api_spec/patch_api_admin_video.json → AdminVideo（規格範例，修改影片）', () {
    final json = loadSpecFixtureMap('patch_api_admin_video.json');
    final video = AdminVideo.fromJson(json['video'] as Map<String, dynamic>);
    expect(video.id, 104);
    expect(video.title, '轉檔失敗的部落宣傳（已改名）');
    expect(video.description, isNull);
    expect(video.category, 'cultural');
    expect(video.tribeId, isNull);
    expect(video.isFailed, isTrue);
  });

  // 正式資料不一定有處理中、失敗、已下架的影片，錄不到的狀態先用規格範例確認解析得了。
  test('api_spec/get_api_admin_videos.json → AdminVideo（規格範例，各狀態與來源）', () {
    final json = loadSpecFixtureMap('get_api_admin_videos.json');
    _paged(_each('videos', AdminVideo.fromJson))(json);
    final videos = [
      for (final v in json['videos'] as List<dynamic>)
        AdminVideo.fromJson(v as Map<String, dynamic>),
    ];
    expect(
      videos.map((v) => v.status).toSet(),
      containsAll(['processing', 'ready', 'failed', 'archived']),
    );
    expect(videos.where((v) => v.isYouTube), isNotEmpty);
    final failed = videos.firstWhere((v) => v.isFailed);
    expect(failed.failReason, isNotEmpty);
    expect(
      videos.firstWhere((v) => v.status == 'processing').thumbnailUrl,
      isNull,
    );
    expect(videos.firstWhere((v) => v.isYouTube).embeddable, isNotNull);
    expect(videos.last.licenseUntil, DateTime(2027, 12, 18));
  });
}
