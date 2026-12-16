// 回饋問卷：送到 Google Apps Script Web App（tool/survey-apps-script/），不經
// Truku_backend。網址放在 Remote Config 的 survey_url，空值代表停止收件。
//
// 去識別化：不送 uid、email，只送 Firebase uid 加固定 salt 的 SHA-256 供擋重複填。
// 「已填」「已邀請」「進首頁日期」都依同一個雜湊分開記在本機。

import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/platform/platform_features.dart';
import '../models/user_model.dart';
import '../shared/utils/birth_date.dart';

enum SurveySubmitResult { success, duplicate }

class SurveyException implements Exception {
  final String reason;
  const SurveyException(this.reason);

  @override
  String toString() => 'SurveyException: $reason';
}

class SurveyService {
  SurveyService._();

  // 改掉會讓填過的人雜湊不同、能再填一次。
  static const _salt = 'taroko-survey-v1';
  static const _remoteConfigKey = 'survey_url';
  static const _timeout = Duration(seconds: 20);

  static const inviteAccountAge = Duration(days: 7);
  static const inviteDistinctDays = 3;

  // 以下三個供測試替換。
  static Future<String> Function() endpointLoader = _loadFromRemoteConfig;
  static http.Client httpClient = _DeferredClient();
  static String? Function() userIdProvider = _firebaseUserId;

  static String? _firebaseUserId() => FirebaseAuth.instance.currentUser?.uid;

  static Future<String> _loadFromRemoteConfig() async {
    final rc = FirebaseRemoteConfig.instance;
    await rc.setConfigSettings(
      RemoteConfigSettings(
        fetchTimeout: const Duration(seconds: 10),
        minimumFetchInterval: kDebugMode
            ? Duration.zero
            : const Duration(hours: 1),
      ),
    );
    try {
      await rc.fetchAndActivate();
    } catch (e) {
      // 離線或抓取失敗：沿用上次啟用的值。
      debugPrint('SurveyService Remote Config 抓取失敗：$e');
    }
    return rc.getString(_remoteConfigKey);
  }

  /// 收件網址；沒設定、不是 https 或讀取失敗回 null（不顯示入口、不邀請）。
  static Future<String?> endpoint() async {
    try {
      final url = (await endpointLoader()).trim();
      final uri = Uri.tryParse(url);
      if (uri == null || !uri.isScheme('https') || uri.host.isEmpty) {
        return null;
      }
      return url;
    } catch (e) {
      debugPrint('SurveyService 讀取問卷網址失敗：$e');
      return null;
    }
  }

  static String respondentHash(String userId) =>
      sha256.convert(utf8.encode('$_salt:$userId')).toString();

  static Map<String, Object?> buildPayload({
    required String userId,
    required String appVersion,
    required String platform,
    required DateTime submittedAt,
    required Map<String, int> answers,
    required Map<String, String> background,
    required String comment,
  }) => {
    'respondent_hash': respondentHash(userId),
    'submitted_at': submittedAt.toUtc().toIso8601String(),
    'app_version': appVersion,
    'platform': platform,
    'answers': answers,
    'background': background,
    'comment': comment.trim(),
  };

  static String? _key(String name) {
    final userId = userIdProvider();
    return userId == null ? null : 'survey_${name}_${respondentHash(userId)}';
  }

  static Future<bool> hasSubmitted() async {
    final key = _key('submitted');
    if (key == null) return false;
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(key) ?? false;
  }

  /// 送出問卷。重複填寫回 [SurveySubmitResult.duplicate]；兩種結果都記為已填。
  /// 其他失敗一律丟 [SurveyException]，呼叫端保留答案讓使用者重送。
  static Future<SurveySubmitResult> submit({
    required Map<String, int> answers,
    required Map<String, String> background,
    required String comment,
  }) async {
    final url = await endpoint();
    final userId = userIdProvider();
    if (url == null) throw const SurveyException('沒有收件網址');
    if (userId == null) throw const SurveyException('尚未登入');

    final SurveySubmitResult result;
    try {
      final info = await PackageInfo.fromPlatform();
      final payload = buildPayload(
        userId: userId,
        appVersion: '${info.version}+${info.buildNumber}',
        platform: PlatformFeatures.platformName,
        submittedAt: DateTime.now(),
        answers: answers,
        background: background,
        comment: comment,
      );
      result = await _post(
        Uri.parse(url),
        jsonEncode(payload),
      ).timeout(_timeout);
    } on SurveyException {
      rethrow;
    } catch (e) {
      throw SurveyException('$e');
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('survey_submitted_${respondentHash(userId)}', true);
    return result;
  }

  static Future<SurveySubmitResult> _post(Uri uri, String body) async {
    // text/plain 讓 Web 版不觸發 CORS preflight（Apps Script 不回應 OPTIONS）。
    var response = await httpClient.post(
      uri,
      headers: {'Content-Type': 'text/plain;charset=utf-8'},
      body: body,
    );
    // Apps Script 以 302 把結果放在另一個網址；dart:io 不會替 POST 跟隨，
    // 瀏覽器則自己跟完了。
    final location = response.headers['location'];
    if ((response.statusCode == 302 || response.statusCode == 303) &&
        location != null) {
      response = await httpClient.get(uri.resolve(location));
    }
    if (response.statusCode != 200) {
      throw SurveyException('HTTP ${response.statusCode}');
    }
    final json = jsonDecode(utf8.decode(response.bodyBytes));
    if (json is Map && json['ok'] == true) return SurveySubmitResult.success;
    if (json is Map && json['error'] == 'duplicate') {
      return SurveySubmitResult.duplicate;
    }
    throw const SurveyException('收件端回覆失敗');
  }

  /// 邀請條件（不含本機旗標以外的畫面狀態）。
  static bool meetsInviteCriteria({
    required UserModel user,
    required DateTime now,
    required int distinctDays,
    required bool kidsMode,
  }) {
    final birthDate = user.birthDate;
    return !kidsMode &&
        birthDate != null &&
        isAdultOn(birthDate, taiwanToday(now: now)) &&
        now.difference(user.createdAt) >= inviteAccountAge &&
        distinctDays >= inviteDistinctDays;
  }

  /// 進首頁時呼叫：記下今天，回傳現在該不該跳邀請。回 true 時同時記為已邀請，
  /// 之後不再跳。[canShow] 回 false 代表畫面現在不適合跳，留到下次。
  static Future<bool> claimInvite({
    required UserModel user,
    required bool kidsMode,
    DateTime? now,
    bool Function()? canShow,
  }) async {
    final daysKey = _key('days');
    final invitedKey = _key('invited');
    if (daysKey == null || invitedKey == null) return false;
    final at = now ?? DateTime.now();
    final prefs = await SharedPreferences.getInstance();

    final days = prefs.getStringList(daysKey) ?? <String>[];
    final today = formatApiDate(taiwanToday(now: at));
    if (days.length < inviteDistinctDays && !days.contains(today)) {
      days.add(today);
      await prefs.setStringList(daysKey, days);
    }

    if ((prefs.getBool(invitedKey) ?? false) || await hasSubmitted()) {
      return false;
    }
    if (!meetsInviteCriteria(
      user: user,
      now: at,
      distinctDays: days.length,
      kidsMode: kidsMode,
    )) {
      return false;
    }
    if (await endpoint() == null) return false;
    // 上面等過網路，畫面可能已經換了；蓋住時不消耗這次唯一的邀請。
    if (canShow != null && !canShow()) return false;
    await prefs.setBool(invitedKey, true);
    return true;
  }
}

/// 第一次送出才建真正的 client：測試讀取預設值時不能先開 HttpClient。
class _DeferredClient extends http.BaseClient {
  late final http.Client _inner = http.Client();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      _inner.send(request);
}
