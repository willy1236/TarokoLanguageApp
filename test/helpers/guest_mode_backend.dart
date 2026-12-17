// 訪客模式驗收測試用的假後端（docs/tickets/2026-12-17_訪客模式_任務拆解.md）。
//
// 與 fake_backend.dart 的差別：同時有「訪客」與「會員」兩種身分，後端依 JWT 認人，
// 訪客打到允許清單以外的端點一律回 403 GUEST_NOT_ALLOWED 並記下來。測試最後斷言
// [blocked] 為空，就等於斷言「訪客使用期間不會送出任何被擋的請求」。
//
// 允許清單依任務卡整理（T-01 放行 /me、/terms、/account/status，T-02 放行影片與文章
// 與熱門搜尋、部落，T-03 放行等級與閱讀／聽力測驗），不是從前端實作推出來的。
//
// 這個檔案不 import 任何訪客模式的新程式：「目前是不是訪客」由測試把
// guestModeController.setGuest 傳進建構式，換掉登入函式時由這裡呼叫。

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:flutter_application_1/core/network/api_client.dart';
import 'package:flutter_application_1/services/auth_service.dart';

import 'fixtures.dart';
import 'widget_test_helpers.dart';

class _Acct {
  _Acct.guest(this.uid) : guest = true, consented = {};
  _Acct.member(this.uid, this.consented) : guest = false;

  final int uid;
  final bool guest;
  final Set<String> consented;

  /// `active`／`pending_deletion`／`locked`；訪客永遠是 active。
  String state = 'active';
  bool profileCompleted = true;
  bool revoked = false;

  bool get allConsented => consented.length == 2;
}

/// 一次請求的紀錄。
typedef GuestCall = ({
  String method,
  String path,
  Map<String, String> query,
  Object? body,
  bool asGuest,
});

class GuestModeBackend {
  GuestModeBackend({
    required this.setGuest,
    Set<String>? memberConsented,
    this.memberMillet = 321,
    bool memberProfileCompleted = true,
  }) {
    _member = _Acct.member(20, memberConsented ?? {'tos', 'privacy'})
      ..profileCompleted = memberProfileCompleted;
  }

  /// 測試傳入 `guestModeController.setGuest`；登入函式在回傳前呼叫，模擬
  /// 正式環境由 AuthService 設定。
  final void Function(bool) setGuest;

  final int memberMillet;
  late final _Acct _member;
  static const purgeAt = '2027-01-31T04:00:00.000Z';
  static const memberName = '正式會員小華';

  /// 手機上的 secure storage。
  final Map<String, String> storage = {};

  final List<http.Request> requests = [];
  final List<GuestCall> calls = [];

  /// 訪客打了允許清單以外的端點（後端回了 403 GUEST_NOT_ALLOWED），「方法 路徑」。
  final List<String> blocked = [];

  /// 不為 null 時，收到請求先呼叫它：可以延遲，或丟例外模擬斷線。
  Future<void> Function(http.Request request)? beforeHandle;

  /// 依「方法 路徑」寫死的回應；值是 List 時依呼叫順序取用（最後一個重複使用）。
  /// 值可以是 JSON、或 [http.Response]。
  final Map<String, Object> scripted = {};

  /// 下一次（每次）登入函式丟的例外，null 表示成功。
  Object? guestSignInError;
  Object? memberSignInError;
  int guestSignIns = 0;
  int memberSignIns = 0;

  final Map<String, _Acct> _tokens = {};
  int _seq = 0;
  int _guestSeq = 0;
  _Acct? _currentGuest;

  Set<String> get memberConsented => _member.consented;
  set memberAccountState(String v) => _member.state = v;
  String get memberAccountState => _member.state;
  set memberProfileCompleted(bool v) => _member.profileCompleted = v;

  /// 目前手機上持有的 JWT。
  String? get token => storage['session_token'];

  /// 目前手機上的 JWT 是不是訪客的。
  bool get tokenIsGuest => _tokens[token]?.guest ?? false;

  /// 目前這位訪客同意過的條款（沒有訪客時為空）。
  Set<String> get guestConsented => _currentGuest?.consented ?? {};

  /// 換掉 ApiClient 的連線與 secure storage。
  void install() {
    ApiClient.httpClient = MockClient(_handle);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
          (call) async {
            final args = call.arguments as Map;
            final key = args['key'] as String?;
            switch (call.method) {
              case 'read':
                return storage[key];
              case 'write':
                storage[key!] = args['value'] as String;
              case 'delete':
                storage.remove(key);
            }
            return null;
          },
        );
  }

  // ── 登入（換給 LoginScreen、SessionService 的假函式）──────────────────────

  /// 代替 AuthService.signInAsGuest：建立新訪客，JWT 與訪客狀態寫進本機。
  Future<LoginResult> signInAsGuest() async {
    guestSignIns++;
    final error = guestSignInError;
    if (error != null) throw error;
    final acct = _Acct.guest(900 + ++_guestSeq);
    _currentGuest = acct;
    return _issue(acct);
  }

  /// 代替 AuthService.signInWithGoogle：登入成會員。
  Future<LoginResult> signInMember() async {
    memberSignIns++;
    final error = memberSignInError;
    if (error != null) throw error;
    return _issue(_member);
  }

  LoginResult _issue(_Acct acct) {
    final jwt = 'jwt-${++_seq}';
    _tokens[jwt] = acct;
    storage['session_token'] = jwt;
    storage['is_guest'] = acct.guest ? 'true' : 'false';
    setGuest(acct.guest);
    final base = <String, dynamic>{
      'session_token': jwt,
      'is_guest': acct.guest,
    };
    if (acct.state == 'active') {
      return LoginResult.fromJson({...base, 'user': _me(acct)});
    }
    return LoginResult.fromJson({
      ...base,
      'account_state': acct.state,
      'purge_at': acct.state == 'pending_deletion' ? purgeAt : null,
    });
  }

  // ── 狀態操作 ──────────────────────────────────────────────────────────────

  /// 每日排程把所有訪客刪掉：之後他們的 JWT 一律 401。
  void purgeGuests() {
    for (final a in _tokens.values.where((a) => a.guest)) {
      a.revoked = true;
    }
  }

  /// 會員的 JWT 被撤銷（例如在別台登出所有裝置）。
  void revokeMemberTokens() => _member.revoked = true;

  int countOf(String method, String path) =>
      calls.where((c) => c.method == method && c.path == path).length;

  Iterable<GuestCall> callsTo(String method, String path) =>
      calls.where((c) => c.method == method && c.path == path);

  /// 手機重開機：記憶體裡的資料全部消失，只剩 secure storage。
  /// （全域單例由測試自己重設。）
  void clearRequestLog() {
    requests.clear();
    calls.clear();
    blocked.clear();
  }

  // ── 允許清單 ──────────────────────────────────────────────────────────────

  static final _guestAllowed = <RegExp>[
    // T-01
    RegExp(r'^GET /api/me$'),
    RegExp(r'^GET /api/account/status$'),
    RegExp(r'^GET /api/terms$'),
    RegExp(r'^GET /api/terms/\w+$'),
    RegExp(r'^POST /api/terms/\w+/consent$'),
    RegExp(r'^POST /api/terms/consent$'),
    // T-02
    RegExp(r'^GET /api/(videos|articles)$'),
    RegExp(r'^GET /api/(videos|articles)/categories$'),
    RegExp(r'^GET /api/(videos|articles)/search$'),
    RegExp(r'^GET /api/(videos|articles)/\d+$'),
    RegExp(r'^GET /api/search/popular$'),
    RegExp(r'^GET /api/tribes$'),
    // T-03
    RegExp(r'^GET /api/levels$'),
    RegExp(r'^POST /api/(quiz|listening)/(start|submit|abandon)$'),
    RegExp(r'^PATCH /api/(quiz|listening)/answer$'),
  ];

  static bool guestMayCall(String method, String path) =>
      _guestAllowed.any((r) => r.hasMatch('$method $path'));

  // ── 請求處理 ──────────────────────────────────────────────────────────────

  Future<http.Response> _handle(http.Request request) async {
    requests.add(request);
    await beforeHandle?.call(request);
    final r = _route(request);
    // ApiClient 靠 resp.request 的路徑判斷要不要導頁，MockClient 不會帶。
    return http.Response.bytes(
      r.bodyBytes,
      r.statusCode,
      headers: r.headers,
      request: request,
    );
  }

  http.Response _route(http.Request request) {
    final path = request.url.path;
    final method = request.method;
    final key = '$method $path';
    final body = request.body.isEmpty ? null : jsonDecode(request.body);

    final jwt = request.headers['Authorization']?.replaceFirst('Bearer ', '');
    final acct = jwt == null ? null : _tokens[jwt];
    if (acct == null || acct.revoked) {
      return errorResponse('TOKEN_EXPIRED', status: 401);
    }
    calls.add((
      method: method,
      path: path,
      query: request.url.queryParameters,
      body: body,
      asGuest: acct.guest,
    ));

    // 判斷順序同 T-01：帳號狀態 → 訪客 → 條款。
    if (key == 'GET /api/account/status' && !acct.guest) {
      return jsonResponse({
        'status': acct.state,
        'purge_at': acct.state == 'pending_deletion' ? purgeAt : null,
      });
    }
    if (key == 'POST /api/account/reactivate') {
      acct.state = 'active';
      return jsonResponse({
        'status': 'active',
        'purge_at': null,
        'consent_required': !acct.allConsented,
      });
    }
    if (acct.state == 'pending_deletion') {
      return errorResponse('ACCOUNT_PENDING_DELETION', status: 403);
    }
    if (acct.guest && !guestMayCall(method, path)) {
      blocked.add(key);
      return errorResponse(
        'GUEST_NOT_ALLOWED',
        status: 403,
        message: '登入後才能使用此功能',
      );
    }
    if (key == 'GET /api/account/status') {
      return jsonResponse({'status': 'active', 'purge_at': null});
    }

    final terms = RegExp(r'^/api/terms(?:/(\w+)(/consent)?)?$')
        .firstMatch(path);
    if (terms != null) return _terms(acct, method, terms.group(1), body);
    if (!acct.allConsented) {
      return errorResponse('CONSENT_REQUIRED', status: 403);
    }

    final script = scripted[key];
    if (script != null) return _scripted(key, script);

    return _data(acct, request, key, path);
  }

  http.Response _scripted(String key, Object script) {
    var value = script;
    if (value is List) {
      final seen = calls.where((c) => '${c.method} ${c.path}' == key).length;
      value = value[(seen - 1).clamp(0, value.length - 1)] as Object;
    }
    return value is http.Response ? value : jsonResponse(value);
  }

  Map<String, dynamic> _document(_Acct acct, String type) => {
    'doc_type': type,
    'version': 1,
    'title': type == 'tos' ? '服務條款' : '隱私權政策',
    'content_md': '$type 內文',
    'published_at': '2026-08-01T00:00:00.000Z',
    'consented': acct.consented.contains(type),
    'consented_version': acct.consented.contains(type) ? 1 : null,
  };

  http.Response _terms(_Acct acct, String method, String? type, Object? body) {
    if (type == null) {
      return jsonResponse({
        'documents': [_document(acct, 'tos'), _document(acct, 'privacy')],
        'all_consented': acct.allConsented,
      });
    }
    if (method == 'POST') {
      final version = body is Map ? body['version'] : null;
      if (version != 1) return errorResponse('VERSION_REQUIRED', status: 400);
      acct.consented.add(type);
    }
    return jsonResponse({
      'document': _document(acct, type),
      'all_consented': acct.allConsented,
    });
  }

  Map<String, dynamic> _me(_Acct acct) {
    if (acct.guest) {
      return {
        ...loadSpecFixtureMap('get_api_me_guest.json')..remove('_source'),
        'uid': acct.uid,
      };
    }
    return {
      ...loadFixtureMap('get_api_me.json'),
      'display_name': memberName,
      'avatar_url': null,
      'millet': memberMillet,
      'avatar_id': 'avatar_a',
      'frame_id': null,
      'owned_avatar_ids': ['avatar_a'],
      'owned_frame_ids': <String>[],
      'quiz_suggested_level': null,
      'listening_suggested_level': null,
      'profile_completed': acct.profileCompleted,
      'birth_date': '2000-01-01',
      'needs_birth_date': false,
    };
  }

  /// 影片（id 5、1）與文章（id 16、18）的列表資料：沿用錄製檔的格式，換成
  /// 看得出差別的標題、拿掉縮圖（測試環境載不到網路圖片）。
  static List<Map<String, dynamic>> videoList() => [
    for (final (i, v) in loadFixtureList(
      'get_api_videos.json',
      'videos',
    ).indexed)
      {
        ...v,
        'title': const ['織布的故事', '部落的歌'][i],
        'thumbnail_url': null,
        'is_liked': false,
        'is_bookmarked': false,
      },
  ];

  static List<Map<String, dynamic>> articleList() => [
    for (final (i, a) in loadFixtureList(
      'get_api_articles.json',
      'articles',
    ).take(2).indexed)
      {
        ...a,
        'title': const ['太魯閣族的織布', '祭典的由來'][i],
        'is_liked': false,
        'is_bookmarked': false,
      },
  ];

  http.Response _data(
    _Acct acct,
    http.Request request,
    String key,
    String path,
  ) {
    final method = request.method;
    switch (key) {
      case 'GET /api/me':
        return jsonResponse(_me(acct));
      case 'GET /api/videos':
        return jsonResponse({
          ...loadFixtureMap('get_api_videos.json'),
          'videos': videoList(),
        });
      case 'GET /api/articles':
        return jsonResponse({
          ...loadFixtureMap('get_api_articles.json'),
          'articles': articleList(),
        });
      case 'GET /api/videos/categories':
        return jsonResponse(loadFixtureMap('get_api_videos_categories.json'));
      case 'GET /api/articles/categories':
        return jsonResponse(loadFixtureMap('get_api_articles_categories.json'));
      case 'GET /api/videos/search':
      case 'GET /api/articles/search':
        final isVideo = path.contains('videos');
        final q = request.url.queryParameters['q'] ?? '';
        final all = isVideo ? videoList() : articleList();
        return jsonResponse({
          'total': all.length,
          'page': 1,
          'page_size': 20,
          'page_info': {'next_cursor': null, 'has_more': false},
          isVideo ? 'videos' : 'articles': [
            for (final x in all)
              if ((x['title'] as String).contains(q)) x,
          ],
        });
      case 'GET /api/search/popular':
        return jsonResponse({
          'popular': ['織布'],
        });
      case 'GET /api/tribes':
        return jsonResponse({
          'tribes': [
            {
              'id': 31,
              'ethnic_group': '太魯閣族',
              'name': '測試部落',
              'name_truku': 'Tmali',
              'county': '花蓮縣',
              'township': '秀林鄉',
            },
          ],
        });
      case 'GET /api/levels':
        return jsonResponse({
          'levels': [
            for (final l in const ['初級', '中級'])
              {
                'code': l,
                'label': l,
                'available_words': 100,
                'available_sentences': 100,
              },
          ],
        });
      case 'GET /api/checkin/status':
        return jsonResponse({
          'checked_in_today': false,
          'checkin_streak': 0,
          'weekly_checkin_count': 0,
          'millet': memberMillet,
        });
    }
    final article = RegExp(r'^/api/articles/(\d+)$').firstMatch(path);
    if (method == 'GET' && article != null) {
      final id = int.parse(article.group(1)!);
      final list = articleList();
      final summary = list.firstWhere(
        (a) => a['id'] == id,
        orElse: () => list.first,
      );
      return jsonResponse({
        ...summary,
        'content_md': '# 內文\n\n這是文章內文。',
        'like_count': 5,
        'view_count': 100,
        'created_at': '2026-09-01T00:00:00Z',
      });
    }
    final empty = _memberLists[path];
    if (method == 'GET' && empty != null && !acct.guest) {
      return jsonResponse(empty);
    }
    fail('假後端沒有 $key（${acct.guest ? '訪客' : '會員'}）');
  }
}

/// 會員的首頁殼一次建出五個分頁，各自會抓的列表；流程不看內容，給空的。
const _memberLists = <String, Map<String, Object>>{
  '/api/notifications/summary': {
    'forum_unread': 0,
    'event_unread': 0,
    'friend_requests': 0,
  },
  '/api/shop/items': {'items': <Object>[]},
  '/api/events': {'events': <Object>[]},
  '/api/forum/boards': {'boards': <Object>[]},
  '/api/forum/posts': {'posts': <Object>[]},
  '/api/friends': {'friends': <Object>[]},
  '/api/friends/requests': {'requests': <Object>[]},
  '/api/friends/messages': {'conversations': <Object>[]},
  '/api/events/categories': {'categories': <Object>[]},
  '/api/search/history': {'history': <Object>[]},
};
