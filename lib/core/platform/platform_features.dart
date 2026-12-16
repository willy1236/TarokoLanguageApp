// 各平台可用功能的集中判斷。App 以 Android/iOS 為主，Web/桌面版部分套件
// 沒有實作（FCM、better_player_plus、Agora 權限流程…），畫面與 service 只查
// 這裡決定要不要啟用或改顯示降級提示，不要在各處自己寫 kIsWeb 判斷。

import 'package:flutter/foundation.dart';

import '../constants/maps_config.dart';

class PlatformFeatures {
  PlatformFeatures._();

  static bool get isMobile =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// FCM 推播 + 系統通知列。Web 需另設 service worker，桌面版 FCM 無實作。
  static bool get supportsPush => isMobile;

  /// Agora 視訊通話（含相機/麥克風權限流程）。
  static bool get supportsVideoCall => isMobile;

  static const videoCallUnsupportedMessage = '視訊通話目前僅支援手機 App';

  /// add_2_calendar 開系統日曆的新增事件畫面；其餘平台改開 Google Calendar 網址。
  static bool get supportsNativeCalendar => isMobile;

  /// 活動發布的地圖選點（google_maps_flutter＋Places SDK）。桌面版沒有實作；
  /// 該平台還沒設定 Maps 金鑰時也不顯示，發起人照樣手打地址。
  static bool get supportsMapPicker =>
      (isMobile || kIsWeb) && MapsConfig.apiKey.isNotEmpty;

  /// better_player_plus HLS 播放器。
  static bool get supportsHlsPlayer => isMobile;

  /// Web 版以 `<video>` + hls.js（web/vendor/hls.min.js）內嵌播放 HLS。
  static bool get supportsWebHlsPlayer => kIsWeb;

  /// youtube_player_iframe 官方 IFrame 播放器（行動平台走 WebView）。其餘平台改外開
  /// watch_url：Windows 沒有實作；Web 的播放器放在 srcdoc iframe，會繼承網站的
  /// CSP，它每支影片不同的 inline script 與 eval 會被擋下。
  static bool get supportsYoutubeEmbed => isMobile;

  /// 有本機檔案系統可寫暫存檔（Web 沒有，改傳 bytes）。
  static bool get hasFileSystem => !kIsWeb;

  /// 問卷送出內容的平台欄位；所有平台都有值。
  static String get platformName =>
      kIsWeb ? 'web' : defaultTargetPlatform.name.toLowerCase();

  /// 後端 POST /api/devices 的 platform 欄位。只在 [supportsPush] 為 true
  /// 時有意義；Web/桌面沒有對應值，呼叫前必須先確認 [supportsPush]。
  static String get devicePlatform {
    assert(isMobile, 'devicePlatform 只能在行動平台使用（先檢查 supportsPush）');
    return defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';
  }
}
