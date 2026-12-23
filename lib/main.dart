import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/constants/app_colors.dart';
import 'core/constants/app_icon_size.dart';
import 'core/constants/app_typography.dart';
import 'core/theme/app_theme.dart';
import 'firebase_options.dart';
import 'screens/account/account_pending_screen.dart';
import 'core/navigation/route_stack.dart';
import 'screens/auth/birth_date_screen.dart';
import 'screens/auth/complete_profile_screen.dart';
import 'screens/auth/login_screen.dart';
import 'screens/backpack/backpack_screen.dart';
import 'screens/friends/friends_list_screen.dart';
import 'screens/friends/friend_push_navigation.dart';
import 'screens/home/home_screen.dart';
import 'screens/learn/learn_culture_screen.dart';
import 'screens/community/video_call_screen.dart';
import 'screens/content_push_navigation.dart';
import 'screens/events/widgets/event_detail_dialogs.dart';
import 'screens/friends/incoming_call_screen.dart';
import 'screens/plaza/plaza_event_screen.dart';
import 'screens/profile/profile_video_screen.dart';
import 'screens/shop/shop_screen.dart';
import 'screens/splash/splash_screen.dart';
import 'screens/survey/survey_screen.dart';
import 'screens/terms/terms_consent_screen.dart';
import 'core/network/api_client.dart';
import 'models/shop_item.dart';
import 'models/user_model.dart';
import 'services/account_lock_controller.dart';
import 'services/chat_socket_service.dart';
import 'services/checkin_service.dart';
import 'services/app_badge.dart';
import 'services/app_update/app_update_service.dart';
import 'services/fcm_service.dart';
import 'services/guest_mode_controller.dart';
import 'services/notification_summary_service.dart';
import 'services/display_mode_controller.dart';
import 'services/playback_rate_controller.dart';
import 'services/shop_service.dart';
import 'services/survey_service.dart';
import 'services/user_service.dart';
import 'services/video_call_service.dart';
import 'shared/widgets/app_update_prompt.dart';
import 'shared/widgets/guest_gate.dart';
import 'shared/widgets/scroll_to_top_scope.dart';
import 'shared/widgets/status_bar_scope.dart';
import 'shared/widgets/cross_fade_indexed_stack.dart';
import 'shared/widgets/truku_bottom_tab.dart';
import 'shared/widgets/confirm_dialog.dart';

final navigatorKey = GlobalKey<NavigatorState>();
final scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

/// App 唯一語系：台灣繁體中文。
///
/// 不可寫成帶 scriptCode 的 zh_Hant_TW：intl 沒有這組日期格式，
/// 會退回 zh（簡體「周」、一週從週一開始）。zh_TW 本身就對到繁中翻譯。
const appLocale = Locale('zh', 'TW');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  // Crashlytics 沒有 Web 實作；debug 版不上傳，避免開發中的錯誤混進正式報告。
  if (!kIsWeb) {
    await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(
      !kDebugMode,
    );
    FlutterError.onError = FirebaseCrashlytics.instance.recordFlutterFatalError;
    PlatformDispatcher.instance.onError = (error, stack) {
      // 漏接的非同步例外不會讓 App 閃退，記成 non-fatal，免得拉低 crash-free。
      FirebaseCrashlytics.instance.recordError(error, stack, fatal: false);
      return true;
    };
  }
  // 預設給米白底畫面用深色圖示；深色頂端的畫面用 StatusBarScope.onDark 個別改。
  SystemChrome.setSystemUIOverlayStyle(StatusBarScope.lightBackgroundStyle);

  // 點提醒/取消通知 → 導到該活動詳情頁（用全域 routeStack，不依賴當下 context）。
  FcmService.onReminderTapped = (eventId) {
    if (eventId != null) openEventPush(routeStack, eventId);
  };
  // 點「活動已被刪除」通知 → 活動已不存在，不導頁，只跳提示說明。
  FcmService.onEventDeletedTapped = (message) {
    final context = navigatorKey.currentContext;
    if (context == null) {
      debugPrint('FcmService.onEventDeletedTapped: navigatorKey 尚未掛上，提示被忽略');
      return;
    }
    unawaited(showEventDeletedDialog(context, message));
  };
  // 冷啟動/背景點擊 video_matched 通知 → 查目前 active session 並導到通話畫面。
  // FCM payload 只有 session_id/channel，權威資料一律重新查詢（見 fcm_service.dart
  // 檔頭註解），避免跟輪詢路徑組出不一致的 VideoSession。
  FcmService.onVideoMatchedColdStart = (sessionId, channel) async {
    if (sessionId == null) return;
    try {
      final session = (await VideoCallService.fetchCurrentSession()).session;
      if (session == null || session.id != sessionId) return;
      final navState = navigatorKey.currentState;
      if (navState == null) {
        debugPrint(
          'FcmService.onVideoMatchedColdStart: navigatorKey 尚未掛上，導頁被忽略',
        );
        return;
      }
      navState.push(
        MaterialPageRoute(builder: (_) => VideoCallScreen(session: session)),
      );
    } catch (e) {
      debugPrint('FcmService.onVideoMatchedColdStart: 查詢 session 失敗：$e');
    }
  };
  // 人正看著該貼文詳情頁時，前景推播不彈通知，改在頁內浮出「有新回覆」提示。
  FcmService.onForumReplyWhileOpen = (postId, type) =>
      showForumReplyInPage(routeStack, postId, type);
  // 點論壇回覆通知 → 導到該貼文詳情頁，捲到那則回覆。
  FcmService.onForumReplyTapped = (postId, commentId) =>
      openForumReplyPush(routeStack, postId, commentId: commentId);
  // 點帶案件的審核通知 → 處置詳情頁；點官方公告通知 → 收件匣的公告分頁。
  FcmService.onModerationCaseTapped = (caseId) =>
      openModerationCasePush(routeStack, caseId);
  FcmService.onInboxTapped = (category) => openInboxPush(routeStack, category);
  // 收到好友定向來電（前景推播、或背景點擊通知開啟）→ 導到響鈴畫面。
  FcmService.onFriendCallIncoming = (call) {
    navigatorKey.currentState?.push(
      MaterialPageRoute(builder: (_) => IncomingCallScreen(call: call)),
    );
  };
  // 即時連線收到的通話事件與推播走同一個入口，兩邊都到時只處理先到的。
  chatController.callEvents.listen(FcmService.handleSocketCallEvent);
  // 點好友相關通知（私訊、邀請、接受、連結展示）→ 導到對應畫面。
  FcmService.onFriendPushTapped = (type, friendCode) =>
      openFriendPush(routeStack, type, friendCode);
  // 還原訪客狀態。要在 FCM 掛載之前：推播 token 更換會立刻打 API。
  try {
    await guestModeController.load();
  } catch (e) {
    debugPrint('GuestModeController.load 失敗（不影響 App 啟動）：$e');
  }
  // FCM 掛載（掛前景/點擊監聽，通知權限延到首頁才問）。失敗不阻斷 App 啟動；token 上傳待登入後。
  try {
    await FcmService.init();
  } catch (e) {
    debugPrint('FcmService.init 失敗（不影響 App 啟動）：$e');
  }

  // 還原顯示模式；失敗不阻斷啟動，維持一般模式。
  try {
    await displayModeController.load();
  } catch (e) {
    debugPrint('DisplayModeController.load 失敗（不影響 App 啟動）：$e');
  }

  // 還原作答畫面的發音語速；失敗不阻斷啟動，維持預設 1.0 倍。
  try {
    await playbackRateController.load();
  } catch (e) {
    debugPrint('PlaybackRateController.load 失敗（不影響 App 啟動）：$e');
  }

  runApp(const KariTrukuApp());

  // 冷啟動檢查新版本；不等登入／條款流程，也不阻斷啟動。
  AppUpdateService.checkOnLaunch();
}

class KariTrukuApp extends StatelessWidget {
  const KariTrukuApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: displayModeController,
      builder: (context, _) => _buildApp(context),
    );
  }

  Widget _buildApp(BuildContext context) {
    return MaterialApp(
      navigatorKey: navigatorKey,
      navigatorObservers: [routeStack, routeObserver],
      scaffoldMessengerKey: scaffoldMessengerKey,
      title: 'KARI TRUKU',
      debugShowCheckedModeBanner: false,
      // 固定繁體中文：選擇器的月份、星期、按鈕與系統內建文字都走中文，
      // 一週從週日開始；不跟手機語系走，畫面文案本來就只有中文。
      locale: appLocale,
      supportedLocales: const [appLocale],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: AppTheme.light,
      builder: (context, child) {
        final mediaQuery = MediaQuery.of(context);
        final seniorMode = displayModeController.isSenior;
        return DisplayModeScope(
          notifier: displayModeController,
          child: MediaQuery(
            data: mediaQuery.copyWith(
              textScaler: AppTypography.clampTextScaler(
                mediaQuery.textScaler,
                seniorMode: seniorMode,
              ),
            ),
            // 全域預設的狀態列樣式放在樹的最外層：畫面上沒有任何 StatusBarScope 時
            // （例如從深色頂端的分頁切到米白底分頁），才會落回這個預設；不放的話
            // Flutter 不會重設，上一個畫面的圖示顏色會一直殘留。
            child: StatusBarScope.onLight(
              child: AppUpdatePromptLayer(
                child: _ReadOnlyBannerFrame(
                  child: _LargeScreenTheme(child: child!),
                ),
              ),
            ),
          ),
        );
      },
      initialRoute: '/splash',
      routes: {
        '/splash': (_) => const SplashScreen(),
        '/login': (_) => const LoginScreen(),
        '/complete-profile': (_) => const CompleteProfileScreen(),
        '/birth-date': (_) => const BirthDateScreen(),
        '/terms-consent': (_) => const TermsConsentScreen(),
        '/account-pending': (context) => AccountPendingScreen(
          purgeAt: ModalRoute.of(context)?.settings.arguments as DateTime?,
        ),
        '/home': (_) => const MainContainer(),
        '/shop': (_) => const ShopScreen(),
        '/backpack': (_) => const BackpackScreen(),
      },
    );
  }
}

/// 大螢幕上加寬所有 AppBar 的返回鍵欄位，讓觸控範圍跟著變大；手機維持原樣。
class _LargeScreenTheme extends StatelessWidget {
  final Widget child;

  const _LargeScreenTheme({required this.child});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Theme(
      data: AppIconSize.isLargeScreen(context)
          ? theme.copyWith(
              appBarTheme: theme.appBarTheme.copyWith(
                leadingWidth: AppIconSize.largeScreenLeadingWidth,
              ),
            )
          : theme,
      child: child,
    );
  }
}

/// 帳號唯讀時在所有路由頂端加一條橫幅（放在 MaterialApp.builder，推進來的
/// 詳情頁也看得到）。橫幅吃掉狀態列高度，下方畫面改成不再留頂部 padding。
class _ReadOnlyBannerFrame extends StatelessWidget {
  final Widget child;

  const _ReadOnlyBannerFrame({required this.child});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: accountLockController,
      child: child,
      builder: (context, child) {
        if (!accountLockController.locked) return child!;
        final topPadding = MediaQuery.paddingOf(context).top;
        return Column(
          children: [
            Material(
              color: AppColors.ink,
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, topPadding + 6, 16, 6),
                child: Row(
                  children: [
                    const Icon(
                      Icons.lock_outline,
                      size: 16,
                      color: AppColors.gold,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '帳號目前為唯讀狀態',
                        style: AppTypography.captionStyle(
                          color: AppColors.creamLight,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: MediaQuery.removePadding(
                context: context,
                removeTop: true,
                child: child!,
              ),
            ),
          ],
        );
      },
    );
  }
}

// ─── App Shell ─────────────────────────────────────────────────────────────

class MainContainer extends StatefulWidget {
  const MainContainer({super.key});

  @override
  State<MainContainer> createState() => _MainContainerState();
}

class _MainContainerState extends State<MainContainer>
    with WidgetsBindingObserver {
  // 分頁 index 需與 IndexedStack、TrukuBottomTab._keys、home_screen 的 _modeTabIndex 一致。
  static const int _learnCultureIndex = 1;
  static const int _plazaEventIndex = 2;
  static const int _friendsIndex = 3;
  static const int _profileVideoIndex = 4;
  static const int _tabCount = 5;

  // 只在建立時讀一次，原因見 GuestGate。
  final bool _isGuest = guestModeController.isGuest;

  int _currentIndex = 0;
  // 精簡模式首頁省略「族語學習」卡，學習影音分頁預設改開文化影音（1）。
  late bool _seniorMode = displayModeController.isSenior;
  late int _learnCultureSubTab = _defaultLearnCultureSubTab(_seniorMode);
  int _plazaEventSubTab = 0;
  int _profileVideoSubTab = 0;
  final _learnCultureReselect = _ReselectSignal();
  // 每個底部分頁一個「捲回最上面」訊號，順序同 IndexedStack。
  final _scrollToTopSignals = List.generate(
    _tabCount,
    (_) => _ReselectSignal(),
  );
  String? _displayName;
  int? _millet;
  String? _avatarId;
  String? _avatarUrl;
  Map<String, ShopItem> _itemCatalogById = const {};
  bool _checkedInToday = false;
  int _checkinStreak = 0;
  int _weeklyCheckinCount = 0;
  bool _weeklyBonusEarned = false;

  /// 簽到狀態每次寫入就遞增。狀態查詢回來時如果期間已經寫入過（例如回前景
  /// 查詢還沒回來就按了簽到），查到的是舊狀態，丟掉不用。
  int _checkinVersion = 0;

  @override
  void initState() {
    super.initState();
    AppBadge.clear();
    WidgetsBinding.instance.addObserver(this);
    displayModeController.addListener(_onSeniorModeChanged);
    UserService.userNotifier.addListener(_onUserChanged);
    NotificationSummaryService.notifier.addListener(_onSummaryChanged);
    // 以下都是會員才有的資料與推播。
    if (_isGuest) return;
    _fetchUserSummary();
    _loadItemCatalog();
    _loadCheckinStatus();
    NotificationSummaryService.refresh();
    // 通知權限放在進首頁時才問：大多數情況首頁在同意條款之後才進得來。
    // 例外是登入時條款狀態查詢失敗（login_screen.dart 的 fetchStatus），或在
    // 別台裝置重新啟用帳號後直接回首頁（account_pending_screen.dart 的
    // _refreshStatus）；這時首頁的 API 會被 CONSENT_REQUIRED 擋下並導去條款頁，
    // 權限框可能和條款頁同時出現。
    FcmService.requestPermission().catchError(
      (Object e) => debugPrint('FcmService.requestPermission 失敗：$e'),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    displayModeController.removeListener(_onSeniorModeChanged);
    UserService.userNotifier.removeListener(_onUserChanged);
    NotificationSummaryService.notifier.removeListener(_onSummaryChanged);
    _learnCultureReselect.dispose();
    for (final signal in _scrollToTopSignals) {
      signal.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || _isGuest) return;
    NotificationSummaryService.refresh();
    // 背景過夜回來要能簽到。每次回前景都查，不在前端判斷跨日：裝置時區與
    // 後端換日時間不一定一致。
    _loadCheckinStatus();
    _maybeInviteSurvey();
    // 推播會把未讀總數設成 App 圖示紅點（iOS aps.badge），回前景時要自己歸零。
    AppBadge.clear();
    // 解鎖推播在背景收到卻沒點開時，唯讀狀態靠這裡恢復。
    accountLockController.refreshIfLocked();
  }

  void _onSummaryChanged() {
    if (mounted) setState(() {});
  }

  static int _defaultLearnCultureSubTab(bool seniorMode) => seniorMode ? 1 : 0;

  // 只在精簡模式真的切換時重設子分頁，避免無關 notify 蓋掉使用者手動切的分頁。
  void _onSeniorModeChanged() {
    final enabled = displayModeController.isSenior;
    if (enabled == _seniorMode) return;
    setState(() {
      _seniorMode = enabled;
      _learnCultureSubTab = _defaultLearnCultureSubTab(enabled);
    });
  }

  // 個人頁改名、換頭像、商店購買等都會寫回 UserService 快取，這裡同步刷新首頁頂部。
  void _onUserChanged() {
    final user = UserService.userNotifier.value;
    if (user == null || !mounted) return;
    _applyUserSummary(user);
  }

  void _applyUserSummary(UserModel user) {
    setState(() {
      _displayName = user.displayName;
      _millet = user.millet;
      _avatarId = user.avatarId;
      _avatarUrl = user.avatarUrl;
    });
  }

  // 簽到只回傳部分欄位，合併回快取讓其他畫面讀到的小米數一致。
  void _syncCheckinToCache(CheckinStatus status) {
    final cached = UserService.cachedUser;
    if (cached == null) return;
    UserService.cacheUser(
      cached.copyWith(
        millet: status.millet,
        checkedInToday: status.checkedInToday,
        checkinStreak: status.checkinStreak,
      ),
    );
  }

  Future<void> _fetchUserSummary() async {
    try {
      final user = await UserService.fetchMe();
      if (mounted) {
        _applyUserSummary(user);
        _maybeInviteSurvey();
      }
    } catch (e, st) {
      debugPrint('Failed to fetch user summary: $e');
      debugPrintStack(stackTrace: st);
    }
  }

  bool _checkingSurveyInvite = false;

  /// 使用一段時間後跳一次問卷邀請。條件與「只跳一次」在 [SurveyService]。
  Future<void> _maybeInviteSurvey() async {
    final user = UserService.cachedUser;
    if (user == null || _checkingSurveyInvite) return;
    _checkingSurveyInvite = true;
    try {
      // 更新檢查還沒回來就跳邀請，強制更新提示會把它蓋掉。
      await AppUpdateService.launchCheck;
      final invite = await SurveyService.claimInvite(
        user: user,
        kidsMode: displayModeController.isKids,
        // 首頁上疊著別的畫面、對話框或版本更新提示時留到下次。
        canShow: () =>
            mounted &&
            (ModalRoute.of(context)?.isCurrent ?? false) &&
            AppUpdateService.available.value == null,
      );
      if (!invite || !mounted) return;
      final accepted = await showConfirmDialog(
        context,
        title: '邀請你填寫回饋問卷',
        message: '你已經用了一陣子，願意花約 3 分鐘告訴我們使用感受嗎？之後也能從「我的」分頁填寫。',
        confirmText: '填寫問卷',
        cancelText: '不用了',
        barrierDismissible: false,
      );
      if (!accepted || !mounted) return;
      await Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => const SurveyScreen()));
    } catch (e) {
      debugPrint('問卷邀請略過：$e');
    } finally {
      _checkingSurveyInvite = false;
    }
  }

  Future<void> _loadItemCatalog() async {
    try {
      final items = await ShopService.fetchShopItems();
      if (!mounted) return;
      setState(() {
        _itemCatalogById = {for (final i in items) i.id: i};
      });
    } catch (e) {
      // 取得失敗（含離線）：維持空 map，頭貼一律顯示預設圖示。
      debugPrint('_MainContainerState._loadItemCatalog failed: $e');
    }
  }

  void _applyCheckinStatus(CheckinStatus status) {
    _checkinVersion++;
    _syncCheckinToCache(status);
    setState(() {
      _checkedInToday = status.checkedInToday;
      _checkinStreak = status.checkinStreak;
      _millet = status.millet;
      _weeklyCheckinCount = status.weeklyCheckinCount;
      _weeklyBonusEarned = status.weeklyBonusEarned;
    });
  }

  Future<void> _loadCheckinStatus() async {
    final version = _checkinVersion;
    try {
      final status = await CheckinService.fetchStatus();
      if (!mounted || version != _checkinVersion) return;
      _applyCheckinStatus(status);
    } catch (e) {
      // 功能尚未開放或發生錯誤：維持現狀，簽到按鈕保持預設（可點）樣式。
      debugPrint('Failed to load checkin status: $e');
    }
  }

  Future<void> _checkin() async {
    try {
      final status = await CheckinService.checkin();
      if (!mounted) return;
      _applyCheckinStatus(status);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            status.weeklyBonusEarned ? '簽到成功，+50 小米・週全勤再 +50！' : '簽到成功，+50 小米',
          ),
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'ALREADY_CHECKED_IN') {
        _checkinVersion++;
        setState(() => _checkedInToday = true);
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('今日已簽到')));
        return;
      }
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('簽到失敗，請稍後再試')));
    }
  }

  // 底部導航再次點擊目前所在的分頁：整個分頁（含膠囊沒顯示的那塊）直接跳回
  // 最上面。「學習影音」另外重新整理；該頁原本的捲回動畫因已在頂端而不再出現。
  void _onBottomTabTap(int index) {
    if (index == _currentIndex) {
      _scrollToTopSignals[index].notifyListeners();
      if (index == _learnCultureIndex) _learnCultureReselect.notifyListeners();
      return;
    }
    _navigate(index);
  }

  // 換到另一個分頁時，該分頁（含膠囊切換沒顯示的那塊）從最上面開始；
  // 只動捲動位置，分類、排序等 State 保留。
  void _navigate(int index, {int? subTab}) {
    if (index != _currentIndex) _scrollToTopSignals[index].notifyListeners();
    setState(() {
      _currentIndex = index;
      if (subTab != null) {
        if (index == _learnCultureIndex) _learnCultureSubTab = subTab;
        if (index == _plazaEventIndex) _plazaEventSubTab = subTab;
        if (index == _profileVideoIndex) _profileVideoSubTab = subTab;
      }
    });
  }

  // 順序同 _learnCultureIndex 等常數與 TrukuBottomTab。
  // 捲回頂端訊號依 _tabCount 預先建好，分頁數不符時在 debug 直接擋下。
  List<Widget> _buildTabs() {
    final tabs = _tabList();
    assert(
      tabs.length == _tabCount,
      '分頁有 ${tabs.length} 個，_tabCount 卻是 $_tabCount',
    );
    return tabs;
  }

  List<Widget> _tabList() => [
    HomeScreen(
      isGuest: _isGuest,
      displayName: _displayName,
      millet: _millet,
      avatarId: _avatarId,
      avatarUrl: _avatarUrl,
      itemCatalogById: _itemCatalogById,
      checkedInToday: _checkedInToday,
      checkinStreak: _checkinStreak,
      weeklyCheckinCount: _weeklyCheckinCount,
      weeklyBonusEarned: _weeklyBonusEarned,
      onCheckin: _checkin,
      onShowProfile: () => _navigate(_profileVideoIndex, subTab: 0),
      onNavigateToTab: _navigate,
    ),
    LearnCultureScreen(
      key: ValueKey('learn_culture_$_learnCultureSubTab'),
      initialTabIndex: _learnCultureSubTab,
      reselectSignal: _learnCultureReselect,
      active: _currentIndex == _learnCultureIndex,
    ),
    GuestGate(
      child: PlazaEventScreen(
        key: ValueKey('plaza_event_$_plazaEventSubTab'),
        initialTabIndex: _plazaEventSubTab,
      ),
    ),
    const GuestGate(child: FriendsListScreen(showBackButton: false)),
    ProfileVideoScreen(
      key: ValueKey('profile_video_$_profileVideoSubTab'),
      initialTabIndex: _profileVideoSubTab,
    ),
  ];

  Future<void> _handleBack() async {
    if (_currentIndex != 0) {
      _navigate(0);
      return;
    }
    await _confirmExit();
  }

  Future<void> _confirmExit() async {
    final shouldExit = await showConfirmDialog(
      context,
      title: '離開',
      message: '確定要關閉 App 嗎？',
      cancelText: '取消',
      confirmText: '離開',
    );
    if (shouldExit == true) {
      await SystemNavigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: displayModeController,
      builder: (context, _) {
        final seniorMode = displayModeController.isSenior;
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, result) {
            if (didPop) return;
            _handleBack();
          },
          child: Scaffold(
            extendBody: false,
            body: CrossFadeIndexedStack(
              index: _currentIndex,
              children: [
                for (final (i, tab) in _buildTabs().indexed)
                  ScrollToTopScope(signal: _scrollToTopSignals[i], child: tab),
              ],
            ),
            bottomNavigationBar: TrukuBottomTab(
              currentIndex: _currentIndex,
              onTap: _onBottomTabTap,
              seniorMode: seniorMode,
              badges: {
                _plazaEventIndex:
                    NotificationSummaryService.notifier.value.plaza,
                _friendsIndex:
                    NotificationSummaryService.notifier.value.friends,
                _profileVideoIndex:
                    NotificationSummaryService.notifier.value.profile,
              },
            ),
          ),
        );
      },
    );
  }
}

/// 純事件訊號（無值），給「再次點擊底部分頁」這類一次性通知用。
class _ReselectSignal extends ChangeNotifier {
  @override
  void notifyListeners() => super.notifyListeners();
}
