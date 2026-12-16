// 冷啟動時檢查有沒有新版本（規格：docs/app-update-prompt-spec.md）。
//
// 先讀 Remote Config；只有它顯示可能要更新（最新版或最低版本高於目前版本）才查商店，
// 商店版本是上限：比商店新的版本視為還沒上架，不提醒也不強制。
// 查不到商店版本時照 Remote Config 判斷。任何失敗都安靜略過，不擋人。

import 'dart:async';
import 'dart:convert';

import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/platform/platform_features.dart';
import 'app_version.dart';

class AvailableUpdate {
  final AppVersion version;

  /// 商店／TestFlight 連結。只有強制更新時可能為 null（iOS 沒設 update_url_ios），
  /// 此時提示改請使用者自己到 TestFlight 或 App Store 更新。
  final String? url;

  /// 低於最低版本：不能略過或稍後，從商店回來也繼續擋著。
  final bool required;

  const AvailableUpdate({
    required this.version,
    required this.url,
    this.required = false,
  });
}

/// Remote Config 顯示可能要更新時才需要查商店確認；否則完全不查。
bool shouldCheckStore({
  required AppVersion current,
  AppVersion? remote,
  AppVersion? minimum,
}) =>
    (remote != null && remote > current) ||
    (minimum != null && minimum > current);

/// 決定要不要提示、提示成哪一種；不需提示時回傳 null。純函式，方便測試。
///
/// [store] 為 null 代表沒查商店或查不到，此時只看 Remote Config。
/// 查得到時它是上限：比商店新的版本視為還沒上架。
/// - 低於 [minimum] 且 [minimum] 已上架：強制更新，不看 [skipped]，沒有連結也照樣擋；
///   提示版本取已上架中最新者。
/// - 否則 [remote] 高於目前版本時提醒，提示版本為商店版本（查不到商店則為 [remote]）；
///   已略過的版本、沒有連結都不提示。
AvailableUpdate? decideUpdate({
  required AppVersion current,
  AppVersion? store,
  AppVersion? remote,
  AppVersion? minimum,
  String? skipped,
  String? url,
}) {
  if (!shouldCheckStore(current: current, remote: remote, minimum: minimum)) {
    return null;
  }
  // 商店只有版本名稱，同名視為商店已有該版。
  bool published(AppVersion v) => store == null || !(v > store);

  if (minimum != null && minimum > current && published(minimum)) {
    // 名稱相同時留有 build number 的那個，略過紀錄才分得出同名的不同 build。
    var version = minimum;
    for (final v in [store, remote]) {
      if (v == null || !published(v)) continue;
      final c = v.compareTo(version);
      if (c > 0 || (c == 0 && version.build == null)) version = v;
    }
    return AvailableUpdate(version: version, url: url, required: true);
  }

  if (remote == null || !(remote > current)) return null;
  final version = store ?? remote;
  if (!(version > current) || skipped == version.toString() || url == null) {
    return null;
  }
  return AvailableUpdate(version: version, url: url);
}

class AppUpdateService {
  AppUpdateService._();

  static const _skippedKey = 'app_update_skipped_version';
  static const _timeout = Duration(seconds: 10);

  // 3 秒涵蓋行動網路下 iTunes lookup 與 Play 頁面的一般回應時間，
  // 又不讓舊版 App 在查詢上多卡太久。
  static const _forcedStoreTimeout = Duration(seconds: 3);

  // Remote Config 參數名稱（Firebase 主控台需建立同名參數）。
  static const _rcAndroidVersion = 'latest_version_android';
  static const _rcIosVersion = 'latest_version_ios';
  static const _rcAndroidUrl = 'update_url_android';
  static const _rcIosUrl = 'update_url_ios';
  static const _rcAndroidMinVersion = 'min_version_android';
  static const _rcIosMinVersion = 'min_version_ios';

  /// 目前待提示的更新；由 App 最上層監聽並疊出提示。
  static final available = ValueNotifier<AvailableUpdate?>(null);

  static bool get _isIos => defaultTargetPlatform == TargetPlatform.iOS;

  /// 冷啟動呼叫一次。Web、Windows 不檢查；失敗一律吞掉。
  static Future<void> checkOnLaunch() => launchCheck = _checkOnLaunch();

  /// 啟動檢查完成的時機；要避開更新提示的畫面先等它。
  static Future<void>? launchCheck;

  static Future<void> _checkOnLaunch() async {
    if (!PlatformFeatures.isMobile) return;
    try {
      final update = await _check();
      if (update != null) available.value = update;
    } catch (e) {
      debugPrint('AppUpdateService.checkOnLaunch 略過：$e');
    }
  }

  static Future<AvailableUpdate?> _check() async {
    final info = await PackageInfo.fromPlatform();
    final current = AppVersion.tryParse('${info.version}+${info.buildNumber}');
    if (current == null) return null;

    final remote = await _orNull(_fetchRemoteConfig(), 'Remote Config 讀取');
    if (remote == null ||
        !shouldCheckStore(
          current: current,
          remote: remote.version,
          minimum: remote.minimum,
        )) {
      return null;
    }
    final url = remote.url.isNotEmpty
        ? remote.url
        : _defaultStoreUrl(info.packageName);

    // 強制更新要等商店結果才能判斷，但不能讓太舊的 App 趁查詢逾時的空檔走完登入與
    // 條款流程，所以等待上限縮短；逾時視為查不到，照 Remote Config 強制。
    final forced = remote.minimum != null && remote.minimum! > current;
    final store = await _orNull(
      _fetchStoreVersion(info.packageName)
          .timeout(forced ? _forcedStoreTimeout : _timeout),
      '商店版本查詢',
    );
    final prefs = await SharedPreferences.getInstance();
    return decideUpdate(
      current: current,
      store: store,
      remote: remote.version,
      minimum: remote.minimum,
      skipped: prefs.getString(_skippedKey),
      url: url,
    );
  }

  /// 按「略過此版本」：這一版不再提醒，之後更新的版本照常提醒。
  static Future<void> skip(AvailableUpdate update) async {
    available.value = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_skippedKey, update.version.toString());
  }

  static Future<T?> _orNull<T>(Future<T> future, String label) async {
    try {
      return await future;
    } catch (e) {
      debugPrint('AppUpdateService $label失敗：$e');
      return null;
    }
  }

  static void dismiss() => available.value = null;

  // iOS 測試期沒有 App Store 頁面，連結一定要由 Remote Config 提供。
  static String? _defaultStoreUrl(String packageName) => _isIos
      ? null
      : 'https://play.google.com/store/apps/details?id=$packageName';

  static Future<_RemoteValues> _fetchRemoteConfig() async {
    final rc = FirebaseRemoteConfig.instance;
    await rc.setConfigSettings(
      RemoteConfigSettings(
        fetchTimeout: _timeout,
        minimumFetchInterval: kDebugMode
            ? Duration.zero
            : const Duration(hours: 1),
      ),
    );
    await rc.setDefaults(const {
      _rcAndroidVersion: '',
      _rcIosVersion: '',
      _rcAndroidUrl: '',
      _rcIosUrl: '',
      _rcAndroidMinVersion: '',
      _rcIosMinVersion: '',
    });
    await rc.fetchAndActivate();
    return _RemoteValues(
      version: AppVersion.tryParse(
        rc.getString(_isIos ? _rcIosVersion : _rcAndroidVersion),
      ),
      url: rc.getString(_isIos ? _rcIosUrl : _rcAndroidUrl).trim(),
      minimum: AppVersion.tryParse(
        rc.getString(_isIos ? _rcIosMinVersion : _rcAndroidMinVersion),
      ),
    );
  }

  static Future<AppVersion?> _fetchStoreVersion(String packageName) => _isIos
      ? _fetchAppStoreVersion(packageName)
      : _fetchPlayVersion(packageName);

  static Future<AppVersion?> _fetchAppStoreVersion(String bundleId) async {
    final uri = Uri.https('itunes.apple.com', '/lookup', {
      'bundleId': bundleId,
      'country': 'tw',
    });
    final res = await http.get(uri).timeout(_timeout);
    if (res.statusCode != 200) return null;
    final results = (jsonDecode(res.body) as Map<String, dynamic>)['results'];
    if (results is! List || results.isEmpty) return null;
    return AppVersion.tryParse(results.first['version'] as String?);
  }

  // Play 沒有公開 API，只能從商店頁面內嵌的資料擷取版本名稱。
  // 頁面格式一變就會查不到，此時等同「商店查不到」，只剩 Remote Config。
  static Future<AppVersion?> _fetchPlayVersion(String packageName) async {
    final uri = Uri.https('play.google.com', '/store/apps/details', {
      'id': packageName,
      'hl': 'en',
    });
    final res = await http.get(uri).timeout(_timeout);
    if (res.statusCode != 200) return null;
    final match = RegExp(r'\[\[\["(\d+(?:\.\d+)+)"\]\],\[\[\[')
        .firstMatch(res.body);
    return AppVersion.tryParse(match?.group(1));
  }
}

class _RemoteValues {
  final AppVersion? version;
  final String url;
  final AppVersion? minimum;

  const _RemoteValues({
    required this.version,
    required this.url,
    required this.minimum,
  });
}
