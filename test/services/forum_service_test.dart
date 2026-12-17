import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_application_1/core/network/api_client.dart';
import 'package:flutter_application_1/services/forum_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ApiClient 內部經由 AuthService.currentToken() 讀取 flutter_secure_storage，
  // 該套件在測試環境沒有原生實作，需 mock method channel 讓它回傳 null（視為未登入）。
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
          (call) async => null,
        );
  });

  late List<http.BaseRequest> seen;

  /// 以固定 JSON 回應所有請求，並記錄收到的 request 供斷言。
  void respondWith(Map<String, dynamic> body, {int status = 200}) {
    seen = [];
    ApiClient.httpClient = MockClient((req) async {
      seen.add(req);
      return http.Response(
        jsonEncode(body),
        status,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
  }

  Map<String, dynamic> postJson() => {
    'id': 1,
    'board': {'id': 2, 'slug': 'culture', 'name': '文化傳承'},
    'title': 't',
    'body': 'b',
    'like_count': 0,
    'comment_count': 0,
    'is_pinned': false,
    'is_liked': false,
    'created_at': '2026-08-01T10:00:00.000Z',
    'updated_at': '2026-08-01T10:00:00.000Z',
    'author': {'uid': 1, 'display_name': 'A', 'avatar_url': null},
  };

  tearDown(() => ApiClient.httpClient = http.Client());

  test('createPost 有附圖時走 multipart', () async {
    respondWith({'post': postJson()}, status: 201);

    await ForumService.createPost(
      boardId: 2,
      title: 't',
      body: 'b',
      images: [
        const MultipartFileData(
          field: 'images',
          bytes: [1, 2],
          filename: 'a.jpg',
          mimeType: 'image/jpeg',
        ),
      ],
    );

    final request = seen.single;
    expect(request.method, 'POST');
    expect(request.headers['content-type'], contains('multipart/form-data'));
    // 注意：http 套件的 MockClient 一律把送出的請求（含 MultipartRequest）
    // 轉成一份新的 http.Request 再交給 handler（見 package:http/src/mock_client.dart），
    // 因此這裡拿不回原本的 MultipartRequest，只能改由原始 body bytes 解析欄位。
    final bodyText = utf8.decode((request as http.Request).bodyBytes);
    final boardIdMatch = RegExp('name="board_id"\r\n\r\n([^\r]*)')
        .firstMatch(bodyText);
    expect(boardIdMatch?.group(1), '2');
  });

  test('檢舉個人檔案以好友碼當 target_id', () async {
    respondWith({'ok': true}, status: 201);

    await ForumService.report(
      targetType: 'profile',
      targetId: 'BBBB2345',
      reason: '不當暱稱',
    );

    final body = jsonDecode((seen.single as http.Request).body);
    expect(body['target_id'], 'BBBB2345');
  });
}
