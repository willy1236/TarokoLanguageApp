import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/app_colors.dart';
import '../../core/constants/app_icon_size.dart';
import '../../core/constants/app_spacing.dart';
import '../../core/constants/app_typography.dart';
import '../../core/network/api_client.dart';
import '../../core/platform/platform_features.dart';
import '../../models/shop_item.dart';
import '../../models/user_model.dart';
import '../../services/notification_summary_service.dart';
import '../../services/display_mode_controller.dart';
import '../../services/guest_mode_controller.dart';
import '../../services/shop_service.dart';
import '../../services/survey_service.dart';
import '../../services/user_service.dart';
import '../../shared/utils/export_my_data.dart';
import '../account/account_delete_screen.dart';
import '../admin/admin_error.dart';
import '../admin/admin_home_screen.dart';
import 'about_app_screen.dart';
import 'profile_info_screen.dart';
import 'widgets/display_mode_segmented.dart';
import 'widgets/guest_profile_hero.dart';
import 'widgets/profile_hero.dart';
import 'widgets/profile_logout_button.dart';
import 'widgets/profile_rows.dart';
import 'widgets/profile_stats.dart';
import 'avatar_crop_screen.dart';
import '../backpack/backpack_screen.dart';
import '../events/joined_events_screen.dart';
import '../events/my_events_screen.dart';
import '../forum/forum_hidden_posts_screen.dart';
import '../history/history_screen.dart';
import '../inbox/inbox_screen.dart';
import '../shop/shop_screen.dart';
import '../millet/millet_ledger_screen.dart';
import '../survey/survey_screen.dart';
import 'my_bookmarks_screen.dart';
import 'my_likes_screen.dart';
import '../terms/terms_consent_screen.dart';
import '../../shared/widgets/status_bar_scope.dart';

// 頭像檔案限制（後端規則：≤8MB，僅接受 JPEG/PNG/WebP/GIF），前端先擋掉明顯無效
// 的檔案以減少無效上傳。裁切後由 AvatarCropScreen 縮到邊長 1024，後端再縮成
// 512×512 WebP；GIF 不裁切、原檔上傳。
const int _kMaxAvatarBytes = 8 * 1024 * 1024;
const _kAllowedAvatarExtensions = {'jpg', 'jpeg', 'png', 'webp', 'gif'};

class ProfileScreen extends StatefulWidget {
  /// 由外層（合併分頁的膠囊切換）注入，顯示在頁面最上方。
  final Widget? topToggle;

  const ProfileScreen({super.key, this.topToggle});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  // 只在建立時讀一次，原因見 GuestGate。
  final bool _isGuest = guestModeController.isGuest;

  /// 有收件網址才顯示問卷入口。
  bool _surveyAvailable = false;
  UserModel? _user;

  // 後端 GET /api/shop/items 的合併目錄（頭像＋頭像框，含 image_url）；id → item，
  // 供渲染頭貼／頭像框用。空 map 代表尚未取得或功能未開放，此時直接顯示預設圖示。
  Map<String, ShopItem> _itemCatalogById = const {};

  @override
  void initState() {
    super.initState();
    if (_isGuest) return;
    _loadUser();
    _loadSurveyEntry();
    _loadItemCatalog();
    // 別處（背包配戴、商店購買、換頭像）寫回快取時同步本頁：本頁活在 IndexedStack
    // 內，initState 只會跑一次，不靠這條訂閱就只能等下次手動重抓。
    UserService.userNotifier.addListener(_onUserChanged);
  }

  @override
  void dispose() {
    UserService.userNotifier.removeListener(_onUserChanged);
    super.dispose();
  }

  void _onUserChanged() {
    final user = UserService.cachedUser;
    if (!mounted || user == null) return;
    setState(() => _user = user);
  }

  Future<void> _loadUser() async {
    try {
      final user = await UserService.fetchMe();
      if (!mounted) return;
      setState(() => _user = user);
    } catch (e, st) {
      debugPrint('Failed to fetch user: $e');
      debugPrintStack(stackTrace: st);
      // 讀取失敗時退回空白/預設 UserModel，避免整個個人頁面崩潰。
      if (!mounted) return;
      setState(
        () => _user = UserModel(uid: 0, email: '', createdAt: DateTime.now()),
      );
    }
  }

  Future<void> _loadSurveyEntry() async {
    final url = await SurveyService.endpoint();
    if (!mounted || url == null) return;
    setState(() => _surveyAvailable = true);
  }

  void _openSurvey() =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => const SurveyScreen()));

  Future<void> _loadItemCatalog() async {
    try {
      final items = await ShopService.fetchShopItems();
      if (!mounted) return;
      setState(() {
        _itemCatalogById = {for (final i in items) i.id: i};
      });
    } catch (e) {
      // 取得失敗（含離線）：維持空 map，頭貼一律顯示預設圖示。
      debugPrint('ProfileScreen._loadItemCatalog failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: displayModeController,
      builder: (context, _) => _buildScaffold(displayModeController.isSenior),
    );
  }

  Widget _buildScaffold(bool seniorMode) {
    // 頂部是深色 hero，狀態列圖示改用淺色；往下捲時內容會跑到透明狀態列底下，
    // 所以狀態列區域另外蓋一條 hero 同色的底，圖示才不會疊在內容上。
    return StatusBarScope.onDark(
      child: Scaffold(
        backgroundColor: AppColors.creamLight,
        body: Stack(
          children: [
            ListView(
              padding: EdgeInsets.zero,
              children: _isGuest
                  ? _guestSections(seniorMode)
                  : [
                      ProfileHero(
                        user: _user,
                        itemCatalogById: _itemCatalogById,
                        seniorMode: seniorMode,
                        onAvatarTap: _openAvatarOptions,
                        onTribalNameTap: () =>
                            _openProfileInfo(editTribalName: true),
                        topToggle: widget.topToggle,
                      ),
                      ProfileCoinBanner(
                        user: _user,
                        seniorMode: seniorMode,
                        onTap: _openMilletLedger,
                      ),
                      ProfileStatsRow(user: _user, seniorMode: seniorMode),
                      _buildQuickLinksGrid(seniorMode: seniorMode),
                      _buildMoreSection(seniorMode: seniorMode),
                      _buildAppSettingsSection(seniorMode: seniorMode),
                      _buildOtherSection(seniorMode: seniorMode),
                      const ProfileLogoutButton(),
                      profileDangerRow(
                        icon: Icons.delete_forever_outlined,
                        label: '刪除帳號',
                        seniorMode: seniorMode,
                        onTap: _openDeleteAccount,
                      ),
                      const SizedBox(height: 40),
                    ],
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: MediaQuery.paddingOf(context).top,
              child: const ColoredBox(color: AppColors.midnight),
            ),
          ],
        ),
      ),
    );
  }

  /// 訪客只看得到不需要帳號的項目。
  List<Widget> _guestSections(bool seniorMode) => [
    GuestProfileHero(seniorMode: seniorMode, topToggle: widget.topToggle),
    _buildAppSettingsSection(seniorMode: seniorMode),
    _buildOtherSection(seniorMode: seniorMode),
    const SizedBox(height: 40),
  ];

  // ── 背包／小米幣 ──────────────────────────────────────────────────────────

  /// 前往背包頁面（統一查看已擁有的頭像／頭像框並配戴）；背包頁目前不會 pop 回
  /// 更新後的 UserModel，因此回到本頁後一律重新呼叫 fetchMe() 以取得最新的
  /// avatarId/frameId。
  Future<void> _openBackpack() async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const BackpackScreen()));
    if (!mounted) return;
    _loadUser();
  }

  /// 頭像編輯鉛筆入口：讓使用者選擇「從商店挑選內建頭像」或「上傳自己的照片」，
  /// 兩者互不衝突（上傳照片時後端會自動清空 avatar_id，見 uploadAvatar()）。
  Future<void> _openAvatarOptions() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.cream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(
                Icons.photo_library_outlined,
                color: Colors.black,
              ),
              title: const Text('上傳照片', style: TextStyle(color: Colors.black)),
              onTap: () => Navigator.pop(ctx, 'upload'),
            ),
            ListTile(
              leading: const Icon(
                Icons.inventory_2_outlined,
                color: Colors.black,
              ),
              title: const Text(
                '從商店選擇內建頭像',
                style: TextStyle(color: Colors.black),
              ),
              onTap: () => Navigator.pop(ctx, 'backpack'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'upload') {
      await _pickAndUploadAvatar();
    } else {
      await _openBackpack();
    }
  }

  Future<void> _pickAndUploadAvatar() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (picked == null) return;

    final ext = picked.name.split('.').last.toLowerCase();
    if (!_kAllowedAvatarExtensions.contains(ext)) {
      _showError('僅接受 JPEG／PNG／WebP／GIF 圖片');
      return;
    }

    if (!PlatformFeatures.hasFileSystem) {
      await _uploadAvatarWithoutFileSystem(picked, ext);
      return;
    }

    File file = File(picked.path);
    var mimeType = 'image/${ext == 'jpg' ? 'jpeg' : ext}';
    // 裁切產生的暫存目錄：無論成功、失敗或提早 return 都要刪掉，
    // 否則每換一次頭像就在裝置上多留一份圖。
    Directory? cropTempDir;

    try {
      // GIF 為動態圖，裁切會破壞動畫，跳過裁切步驟直接上傳原圖。
      if (ext != 'gif') {
        final originalBytes = await file.readAsBytes();
        if (!mounted) return;
        final croppedBytes = await Navigator.push<Uint8List>(
          context,
          MaterialPageRoute(
            builder: (_) => AvatarCropScreen(imageBytes: originalBytes),
          ),
        );
        if (croppedBytes == null) return; // 使用者取消裁切，中止整個上傳流程

        final tempDir = await Directory.systemTemp.createTemp('avatar_crop_');
        cropTempDir = tempDir;
        final croppedFile = File('${tempDir.path}/avatar.png');
        await croppedFile.writeAsBytes(croppedBytes);
        file = croppedFile;
        mimeType = 'image/png';
      }

      final size = await file.length();
      if (size > _kMaxAvatarBytes) {
        _showError('檔案大小不可超過 8MB');
        return;
      }

      final updated = await UserService.uploadAvatar(
        file,
        contentType: mimeType,
      );
      if (mounted) setState(() => _user = updated);
    } catch (e, st) {
      _showAvatarUploadError(e, st);
    } finally {
      try {
        await cropTempDir?.delete(recursive: true);
      } catch (e) {
        debugPrint('ProfileScreen: 刪除頭像裁切暫存檔失敗（忽略）：$e');
      }
    }
  }

  /// Web 版頭像上傳：沒有本機檔案系統，全程只處理 bytes、不寫暫存檔。
  Future<void> _uploadAvatarWithoutFileSystem(XFile picked, String ext) async {
    var mimeType = 'image/${ext == 'jpg' ? 'jpeg' : ext}';
    var filename = picked.name;

    try {
      var bytes = await picked.readAsBytes();
      // GIF 為動態圖，裁切會破壞動畫，跳過裁切步驟直接上傳原圖。
      if (ext != 'gif') {
        if (!mounted) return;
        final croppedBytes = await Navigator.push<Uint8List>(
          context,
          MaterialPageRoute(
            builder: (_) => AvatarCropScreen(imageBytes: bytes),
          ),
        );
        if (croppedBytes == null) return; // 使用者取消裁切，中止整個上傳流程
        bytes = croppedBytes;
        mimeType = 'image/png';
        filename = 'avatar.png';
      }

      if (bytes.length > _kMaxAvatarBytes) {
        _showError('檔案大小不可超過 8MB');
        return;
      }

      final updated = await UserService.uploadAvatarBytes(
        bytes,
        filename: filename,
        contentType: mimeType,
      );
      if (mounted) setState(() => _user = updated);
    } catch (e, st) {
      _showAvatarUploadError(e, st);
    }
  }

  void _showAvatarUploadError(Object e, StackTrace st) {
    if (e is ApiException) {
      if (e.isFileTooLarge) {
        _showError('檔案大小不可超過 8MB');
      } else if (e.isInvalidFileType) {
        _showError('僅接受 JPEG／PNG／WebP／GIF 圖片');
      } else {
        _showError(e.message);
      }
    } else {
      debugPrint('Failed to upload avatar: $e');
      debugPrintStack(stackTrace: st);
      _showError('頭像上傳失敗，請稍後再試');
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// 前往商店頁面兌換新道具；商店頁不會 pop 回更新後的 UserModel，
  /// 因此回到本頁後一律重新呼叫 fetchMe() 以取得最新的 millet/owned 清單。
  Future<void> _openShop() async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const ShopScreen()));
    if (!mounted) return;
    _loadUser();
  }

  Future<void> _openMilletLedger() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const MilletLedgerScreen()));
    if (!mounted) return;
    _loadUser();
  }

  Future<void> _openBookmarks() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const MyBookmarksScreen()));
    if (!mounted) return;
    _loadUser();
  }

  // ── 快速入口（收件匣／背包／商店／收藏）───────────────────────────────────
  // 好友在底部導覽列已有分頁，這裡不重複放。

  Widget _buildQuickLinksGrid({required bool seniorMode}) {
    final links = [
      ProfileQuickLink(
        icon: Icons.inbox_outlined,
        label: '收件匣',
        onTap: _openInbox,
      ),
      ProfileQuickLink(
        icon: Icons.inventory_2_outlined,
        label: '背包',
        onTap: _openBackpack,
      ),
      ProfileQuickLink(
        icon: Icons.storefront_outlined,
        label: '商店',
        onTap: _openShop,
      ),
      ProfileQuickLink(
        icon: Icons.bookmark_outline,
        label: '收藏',
        onTap: _openBookmarks,
      ),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: ValueListenableBuilder<NotificationSummary>(
                  valueListenable: NotificationSummaryService.notifier,
                  builder: (context, summary, _) => profileQuickLinkCard(
                    links[0],
                    seniorMode: seniorMode,
                    badgeCount: summary.inbox.total,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: profileQuickLinkCard(links[1], seniorMode: seniorMode),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: profileQuickLinkCard(links[2], seniorMode: seniorMode),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: profileQuickLinkCard(links[3], seniorMode: seniorMode),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── 更多（活動／按讚）────────────────────────────────────────────────────

  Widget _buildMoreSection({required bool seniorMode}) {
    // 監聽快取的使用者：角色被調整（推播、重抓 /api/me）後入口即時出現或消失。
    return ValueListenableBuilder<UserModel?>(
      valueListenable: UserService.userNotifier,
      builder: (context, user, _) =>
          _moreSection(seniorMode: seniorMode, isAdmin: user?.isAdmin ?? false),
    );
  }

  Widget _moreSection({required bool seniorMode, required bool isAdmin}) {
    return profileSection('SMRATUC · 更多', [
      profileNavRow(
        icon: Icons.person_outline,
        label: '個人資料設定',
        seniorMode: seniorMode,
        onTap: _openProfileInfo,
      ),
      const Divider(height: 1, color: AppColors.creamDeep),
      profileNavRow(
        icon: Icons.event_note_outlined,
        label: '我發起的活動',
        seniorMode: seniorMode,
        onTap: () => Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => const MyEventsScreen())),
      ),
      const Divider(height: 1, color: AppColors.creamDeep),
      profileNavRow(
        icon: Icons.event_available_outlined,
        label: '我參加的活動',
        seniorMode: seniorMode,
        onTap: () => Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const JoinedEventsScreen())),
      ),
      const Divider(height: 1, color: AppColors.creamDeep),
      profileNavRow(
        icon: Icons.favorite_border,
        label: '我按讚的內容',
        seniorMode: seniorMode,
        onTap: () =>
            Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const MyLikesScreen())),
      ),
      const Divider(height: 1, color: AppColors.creamDeep),
      profileNavRow(
        icon: Icons.history,
        label: '測驗紀錄',
        seniorMode: seniorMode,
        onTap: () =>
            Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const HistoryScreen())),
      ),
      if (isAdmin) ...[
        const Divider(height: 1, color: AppColors.creamDeep),
        profileNavRow(
          icon: Icons.admin_panel_settings_outlined,
          label: '管理後台',
          seniorMode: seniorMode,
          onTap: () => pushAdmin(context, const AdminHomeScreen()),
        ),
      ],
    ], seniorMode: seniorMode);
  }

  Widget _buildAppSettingsSection({required bool seniorMode}) {
    return profileSection('PUSU · App 設定', [
      Padding(
        padding: EdgeInsets.symmetric(
          horizontal: 16,
          vertical: seniorMode ? AppSpacing.lg : 14,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '顯示模式',
              style: AppTypography.serif(
                fontSize: AppTypography.size(
                  AppTypography.body,
                  seniorMode: seniorMode,
                ),
                fontWeight: FontWeight.w600,
                color: AppColors.ink,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 10),
            DisplayModeSegmented(
              value: displayModeController.mode,
              onChanged: displayModeController.setMode,
              seniorMode: seniorMode,
            ),
          ],
        ),
      ),
    ], seniorMode: seniorMode);
  }

  // ── 其他 ──────────────────────────────────────────────────────────────────

  Widget _buildOtherSection({required bool seniorMode}) {
    final items = <(String, VoidCallback)>[
      if (_surveyAvailable) ('使用者回饋問卷', _openSurvey),
      ('聯絡我們／回報不當內容', _openContactEmail),
      ('關於語見太魯閣', _openAboutApp),
      if (!_isGuest) ('已隱藏的貼文', _openHiddenPosts),
      ('服務條款與隱私權政策', _openTermsView),
      if (!_isGuest) ('下載我的資料', () => exportMyData(context)),
    ];
    return profileSection(
      'DUMA · 其他',
      List.generate(items.length, (i) {
        final (label, onTap) = items[i];
        return Column(
          children: [
            InkWell(
              onTap: onTap,
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: seniorMode ? AppSpacing.lg : 14,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      label,
                      style: AppTypography.serif(
                        fontSize: AppTypography.size(
                          AppTypography.body,
                          seniorMode: seniorMode,
                        ),
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                        letterSpacing: 0.5,
                      ),
                    ),
                    Icon(
                      Icons.chevron_right,
                      color: AppColors.inkMuted,
                      size: AppIconSize.chevron(seniorMode),
                    ),
                  ],
                ),
              ),
            ),
            if (i < items.length - 1)
              const Divider(
                height: 1,
                color: AppColors.creamDeep,
                indent: 16,
                endIndent: 16,
              ),
          ],
        );
      }),
      seniorMode: seniorMode,
    );
  }

  /// 個人資料設定獨立成頁；頁內寫入會同步 UserService.userNotifier，
  /// 本頁的 _onUserChanged 會跟著更新，不必等返回值。
  void _openProfileInfo({bool editTribalName = false}) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ProfileInfoScreen(editTribalNameOnOpen: editTribalName),
      ),
    );
  }

  /// 論壇、活動、審核、官方公告的通知；看完回來重抓未讀數。
  Future<void> _openInbox() async {
    await Navigator.of(context).push(InboxScreen.route());
    NotificationSummaryService.refresh();
  }

  void _openAboutApp() {
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const AboutAppScreen()));
  }

  void _openDeleteAccount() {
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const AccountDeleteScreen()));
  }

  void _openHiddenPosts() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const ForumHiddenPostsScreen()));
  }

  void _openTermsView() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const TermsConsentScreen(readOnly: true),
      ),
    );
  }

  Future<void> _openContactEmail() async {
    final uri = Uri(
      scheme: 'mailto',
      path: 'yujiantailuge@gmail.com',
      query: 'subject=【語見太魯閣】回報',
    );
    final launched = await launchUrl(uri);
    if (!launched && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('無法開啟郵件應用程式')));
    }
  }
}
