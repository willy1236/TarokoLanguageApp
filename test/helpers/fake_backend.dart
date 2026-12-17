// 有狀態的假後端：流程測試用。
//
// installMockClient 的回應是固定的，前一步做的事不會影響下一步。這裡照後端規則保存
// 帳號、條款、小米幣與擁有的商品，前一步沒真的送出，下一步的畫面就不會對。

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:flutter_application_1/core/network/api_client.dart';
import 'package:flutter_application_1/services/auth_service.dart';

import 'fixtures.dart';
import 'widget_test_helpers.dart';

class FakeBackend {
  FakeBackend({
    this.millet = 100,
    this.profileCompleted = true,
    Set<String>? consented,
  }) : consented = consented ?? {'tos', 'privacy'};

  int millet;
  bool profileCompleted;

  /// 已同意的條款 doc_type。
  final Set<String> consented;

  /// `active`／`pending_deletion`。
  String accountState = 'active';
  static const purgeAt = '2027-01-31T04:00:00.000Z';

  bool checkedIn = false;
  String? birthDate = '2000-01-01';
  String avatarId = 'avatar_a';
  final Set<String> ownedAvatars = {'avatar_a'};

  /// 商品 id → (名稱, 價格)。
  static const catalog = {
    'avatar_a': ('頭像甲', 50),
    'avatar_b': ('頭像乙', 120),
    'avatar_c': ('頭像丙', 900),
  };

  final List<http.Request> requests = [];

  /// 不為 null 時，收到請求先呼叫它：可以延遲，或丟例外模擬斷線（後端沒收到）。
  Future<void> Function(http.Request request)? beforeHandle;

  /// 後端目前承認的 JWT；登入換新、刪除帳號後撤銷。
  String? _validToken;
  int _tokenSeq = 0;

  /// 手機上的 secure storage。
  final Map<String, String> storage = {};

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

  /// 代替 AuthService.signInWithGoogle：換新 JWT 存進手機，回傳登入端點的回應。
  Future<LoginResult> signIn() async {
    _validToken = 'jwt-${++_tokenSeq}';
    storage['session_token'] = _validToken!;
    return LoginResult.fromJson(
      accountState == 'active'
          ? {'user': _me()}
          : {'account_state': accountState, 'purge_at': purgeAt},
    );
  }

  int countOf(String method, String path) =>
      requests.where((r) => r.method == method && r.url.path == path).length;

  Map<String, dynamic> _me() => {
    ...loadFixtureMap('get_api_me.json'),
    'avatar_url': null,
    'millet': millet,
    'avatar_id': avatarId,
    'frame_id': null,
    'owned_avatar_ids': ownedAvatars.toList(),
    'owned_frame_ids': <String>[],
    'profile_completed': profileCompleted,
    'birth_date': birthDate,
    'needs_birth_date': false,
  };

  Map<String, dynamic> _document(String type) => {
    'doc_type': type,
    'version': 1,
    'title': type == 'tos' ? '服務條款' : '隱私權政策',
    'content_md': '$type 內文',
    'published_at': '2026-08-01T00:00:00.000Z',
    'consented': consented.contains(type),
    'consented_version': consented.contains(type) ? 1 : null,
  };

  bool get _allConsented => consented.length == 2;

  Map<String, dynamic> _checkinStatus() => {
    'checked_in_today': checkedIn,
    'checkin_streak': checkedIn ? 1 : 0,
    'weekly_checkin_count': checkedIn ? 1 : 0,
    'millet': millet,
  };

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
    final body = request.body.isEmpty
        ? const <String, dynamic>{}
        : jsonDecode(request.body) as Map<String, dynamic>;

    if (_validToken == null ||
        request.headers['Authorization'] != 'Bearer $_validToken') {
      return errorResponse('TOKEN_EXPIRED', status: 401);
    }

    switch ('${request.method} $path') {
      case 'GET /api/account/status':
        return jsonResponse({
          'status': accountState,
          'purge_at': accountState == 'active' ? null : purgeAt,
        });
      case 'DELETE /api/account':
        accountState = 'pending_deletion';
        _validToken = null;
        return jsonResponse({'status': accountState, 'purge_at': purgeAt});
      case 'POST /api/account/reactivate':
        accountState = 'active';
        return jsonResponse({
          'status': accountState,
          'purge_at': null,
          'consent_required': !_allConsented,
        });
    }
    if (accountState == 'pending_deletion') {
      return errorResponse('ACCOUNT_PENDING_DELETION', status: 403);
    }

    final terms = RegExp(r'^/api/terms(?:/(\w+)(/consent)?)?$')
        .firstMatch(path);
    if (terms != null) {
      final type = terms.group(1);
      if (type == null) {
        return jsonResponse({
          'documents': [_document('tos'), _document('privacy')],
          'all_consented': _allConsented,
        });
      }
      if (request.method == 'POST') {
        // 後端只收使用者畫面上看到的那一版。
        if (body['version'] != 1) {
          return errorResponse('VERSION_REQUIRED', status: 400);
        }
        consented.add(type);
      }
      return jsonResponse({
        'document': _document(type),
        'all_consented': _allConsented,
      });
    }
    if (!_allConsented) return errorResponse('CONSENT_REQUIRED', status: 403);

    final purchase = RegExp(r'^/api/shop/items/(\w+)/purchase$')
        .firstMatch(path);
    if (purchase != null) return _purchase(purchase.group(1)!);

    switch ('${request.method} $path') {
      case 'GET /api/me':
        return jsonResponse(_me());
      case 'PATCH /api/me':
        final id = body['avatar_id'] as String;
        if (!ownedAvatars.contains(id)) {
          return errorResponse('ITEM_NOT_OWNED', status: 403);
        }
        avatarId = id;
        return jsonResponse(_me());
      case 'POST /api/me/complete-profile':
        profileCompleted = true;
        birthDate = body['birth_date'] as String?;
        return jsonResponse(_me());
      case 'GET /api/checkin/status':
        return jsonResponse(_checkinStatus());
      case 'POST /api/checkin':
        if (checkedIn) return errorResponse('ALREADY_CHECKED_IN', status: 409);
        checkedIn = true;
        millet += 50;
        return jsonResponse(_checkinStatus());
      case 'GET /api/shop/items':
        return jsonResponse({
          'items': [
            for (final MapEntry(key: id, value: (name, price))
                in catalog.entries)
              {
                'id': id,
                'type': 'avatar',
                'name': name,
                'price': price,
                'rarity': 'blue',
                'unlock_condition': null,
                'image_url': null,
                'is_owned': ownedAvatars.contains(id),
              },
          ],
        });
    }
    final empty = _emptyLists[path];
    if (request.method == 'GET' && empty != null) return jsonResponse(empty);
    fail('假後端沒有 ${request.method} $path');
  }

  http.Response _purchase(String id) {
    final price = catalog[id]!.$2;
    if (ownedAvatars.contains(id)) {
      return errorResponse('ALREADY_OWNED', status: 409, message: '已擁有此商品');
    }
    if (millet < price) {
      return errorResponse('INSUFFICIENT_BALANCE', message: '小米幣不足');
    }
    millet -= price;
    ownedAvatars.add(id);
    return jsonResponse(_me());
  }
}

/// 首頁殼一次建出五個分頁，各自會抓的列表；流程不看內容，給空的。
const _emptyLists = <String, Map<String, Object>>{
  '/api/notifications/summary': {
    'forum_unread': 0,
    'event_unread': 0,
    'friend_requests': 0,
  },
  '/api/levels': {'levels': <Object>[]},
  '/api/videos': {'videos': <Object>[]},
  '/api/articles': {'articles': <Object>[]},
  '/api/events': {'events': <Object>[]},
  '/api/forum/boards': {'boards': <Object>[]},
  '/api/forum/posts': {'posts': <Object>[]},
  '/api/friends': {'friends': <Object>[]},
  '/api/friends/requests': {'requests': <Object>[]},
  '/api/friends/messages': {'conversations': <Object>[]},
  '/api/events/categories': {'categories': <Object>[]},
  '/api/articles/categories': {'categories': <Object>[]},
  '/api/videos/categories': {'categories': <Object>[]},
};
