// 好友列表。入口：profile_screen「好友」卡片。
// 每列顯示暱稱/自我介紹、最後一則訊息或通話預覽與時間，右上角提供「加好友」
// 「邀請」「已封鎖名單」的入口。有聊過或打過電話的好友依最後活動新到舊排在
// 前面，其餘維持成為好友的順序。

import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../core/constants/app_icon_size.dart';
import '../../core/constants/app_typography.dart';
import '../../core/network/api_client.dart';
import '../../core/utils/date_format.dart';
import '../../models/friend_message_model.dart';
import '../../models/friend_model.dart';
import '../../models/shop_item.dart';
import '../../services/account_lock_controller.dart';
import '../../services/chat_socket_service.dart';
import '../../services/fcm_service.dart';
import '../../services/friend_service.dart';
import '../../services/notification_summary_service.dart';
import '../../services/display_mode_controller.dart';
import '../../services/shop_service.dart';
import '../../shared/widgets/truku_empty_state.dart';
import '../../shared/widgets/user_avatar.dart';
import '../chat/chat_screen.dart';
import 'add_friend_screen.dart';
import 'blocked_users_screen.dart';
import 'friend_requests_screen.dart';
import 'widgets/bond_level_badge.dart';
import 'widgets/showcase_chip.dart';
import '../../shared/widgets/app_back_button.dart';
import '../../shared/widgets/confirm_dialog.dart';
import '../../shared/widgets/nickname_text.dart';

/// 有活動的好友依 [Conversation.activityAt] 新到舊排在前面，沒有活動的排在後面、
/// 維持 [friends] 原本的順序（後端依成為好友時間新到舊）。不改動 [friends]。
List<Friendship> sortFriendsByActivity(
  List<Friendship> friends,
  Map<String, Conversation> conversationsByCode,
) {
  DateTime? at(Friendship f) =>
      conversationsByCode[f.friendCode.toUpperCase()]?.activityAt;
  final indexed = friends.indexed.toList()
    ..sort((a, b) {
      final x = at(a.$2), y = at(b.$2);
      if (x != null && y != null && x != y) return y.compareTo(x);
      if (x != null && y == null) return -1;
      if (x == null && y != null) return 1;
      return a.$1.compareTo(b.$1);
    });
  return [for (final (_, f) in indexed) f];
}

class FriendsListScreen extends StatefulWidget {
  /// 作為底部導航分頁時傳 false：沒有上一頁可回，不顯示返回鍵。
  final bool showBackButton;

  const FriendsListScreen({super.key, this.showBackButton = true});

  @override
  State<FriendsListScreen> createState() => _FriendsListScreenState();
}

class _FriendsListScreenState extends State<FriendsListScreen> {
  List<Friendship>? _friends;
  bool _loading = true;
  Map<String, ShopItem> _itemCatalogById = const {};
  Map<String, Conversation> _conversationsByCode = const {};

  @override
  void initState() {
    super.initState();
    chatController.connect();
    chatController.addListener(_onChatEvent);
    // 通話有了結果：更新最後活動、預覽與未讀數（紅點由 FcmService 重抓）。
    FcmService.friendCallActivity.addListener(_loadConversations);
    _load();
    _loadItemCatalog();
  }

  @override
  void dispose() {
    chatController.removeListener(_onChatEvent);
    FcmService.friendCallActivity.removeListener(_loadConversations);
    super.dispose();
  }

  void _onChatEvent() {
    final event = chatController.lastEvent;
    if (event == null) return;
    // connected：重連後補上斷線期間的最後一則與未讀數。
    if (event.type == ChatSocketEventType.message ||
        event.type == ChatSocketEventType.connected) {
      _loadConversations();
      NotificationSummaryService.refresh();
    }
  }

  /// 推播、即時連線與返回都可能同時觸發重抓，只採用最後發出的那次回應，
  /// 免得較早發出、較晚回來的舊資料蓋掉新的。
  int _conversationsRequest = 0;

  Future<void> _loadConversations() async {
    final request = ++_conversationsRequest;
    try {
      final conversations = await FriendService.getConversations();
      if (!mounted || request != _conversationsRequest) return;
      setState(() {
        _conversationsByCode = {
          for (final c in conversations) c.friendCode.toUpperCase(): c,
        };
      });
    } catch (e) {
      debugPrint('Failed to fetch conversations: $e');
    }
  }

  Future<void> _loadItemCatalog() async {
    try {
      final catalog = await ShopService.fetchItemCatalogCached();
      if (!mounted) return;
      setState(() => _itemCatalogById = catalog);
    } catch (e) {
      debugPrint('Failed to fetch item catalog: $e');
    }
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final friends = await FriendService.getFriends();
      if (!mounted) return;
      setState(() {
        _friends = friends;
        _loading = false;
      });
    } catch (e, st) {
      debugPrint('Failed to fetch friends: $e');
      debugPrintStack(stackTrace: st);
      if (!mounted) return;
      setState(() {
        _friends = const [];
        _loading = false;
      });
    }
    _loadConversations();
  }

  Future<void> _openAddFriend() async {
    final added = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => const AddFriendScreen()));
    if (added == true) _load();
  }

  Future<void> _openRequests() async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const FriendRequestsScreen()),
    );
    if (changed == true) _load();
  }

  void _openBlockedUsers() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const BlockedUsersScreen()));
  }

  /// 聊天室裡可以再進對方的公開檔案，在那邊封鎖或刪好友都會改變這份清單，
  /// 所以回來一律重載，而不是靠回傳值判斷。
  Future<void> _chatWithFriend(Friendship f) async {
    await Navigator.of(context).push(
      ChatScreen.route(
        friendCode: f.friendCode,
        partnerNickname: f.nickname,
        partnerAvatarUrl: f.avatarUrl,
        avatarId: f.avatarId,
        frameId: f.frameId,
      ),
    );
    if (mounted) _load();
  }

  Future<void> _toggleShowcase(Friendship f) async {
    final friends = _friends;
    if (friends == null || blockIfReadOnly()) return;
    final idx = friends.indexOf(f);
    if (idx == -1) return;
    if (f.showcase.mutual) {
      final confirmed = await showConfirmDialog(
        context,
        title: '取消顯示羈絆？',
        message: '對方檔案上將立即看不到你們的羈絆等級。',
        cancelText: '返回',
        confirmText: '取消顯示',
      );
      if (confirmed != true || !mounted) return;
    }
    final previous = List<Friendship>.from(friends);
    final requesting = !f.showcase.mine;
    setState(() {
      _friends = List<Friendship>.from(friends)
        ..[idx] = f.copyWith(
          showcase: requesting
              ? Showcase(mine: true, theirs: f.showcase.theirs, mutual: false)
              : Showcase.none,
        );
    });
    try {
      if (requesting) {
        final result = await FriendService.setShowcase(f.friendCode);
        if (!mounted) return;
        setState(() {
          final current = _friends;
          if (current == null) return;
          final i = current.indexWhere(
            (e) => sameFriendCode(e.friendCode, f.friendCode),
          );
          if (i == -1) return;
          _friends = List<Friendship>.from(current)
            ..[i] = current[i].copyWith(showcase: result);
        });
      } else {
        await FriendService.unsetShowcase(f.friendCode);
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _friends = previous);
      _showError(e.message);
    } catch (e, st) {
      debugPrint('Failed to toggle showcase: $e');
      debugPrintStack(stackTrace: st);
      if (!mounted) return;
      setState(() => _friends = previous);
      _showError('操作失敗，請稍後再試');
    }
  }

  /// 帳號暫時無法使用的好友進不了公開檔案，解除好友只能從列表這裡做。
  Future<void> _removeUnavailableFriend(Friendship f) async {
    final confirmed = await showConfirmDialog(
      context,
      title: '刪除這位好友？',
      message: '對方帳號目前無法使用。刪除後若要再當好友，需要重新送出邀請。',
      cancelText: '取消',
      confirmText: '刪除',
    );
    if (confirmed != true || !mounted) return;
    try {
      await FriendService.removeFriend(f.friendCode);
      if (!mounted) return;
      setState(() {
        _friends = _friends
            ?.where((e) => !sameFriendCode(e.friendCode, f.friendCode))
            .toList();
      });
    } on ApiException catch (e) {
      _showError(e.message);
    } catch (e, st) {
      debugPrint('Failed to remove unavailable friend: $e');
      debugPrintStack(stackTrace: st);
      _showError('操作失敗，請稍後再試');
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: displayModeController,
    builder: (context, _) => _buildScaffold(displayModeController.isSenior),
  );

  Widget _buildScaffold(bool seniorMode) => Scaffold(
    backgroundColor: AppColors.creamLight,
    body: SafeArea(
      child: Column(
        children: [
          _topBar(seniorMode),
          Expanded(child: _buildBody(seniorMode)),
        ],
      ),
    ),
  );

  Widget _topBar(bool seniorMode) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
    child: Row(
      children: [
        if (widget.showBackButton)
          const AppBackButton()
        else
          const SizedBox(width: 12),
        Expanded(
          child: Text(
            '好友',
            style: AppTypography.titleStyle(
              seniorMode: seniorMode,
              color: AppColors.ink,
            ),
          ),
        ),
        ValueListenableBuilder<NotificationSummary>(
          valueListenable: NotificationSummaryService.notifier,
          builder: (context, summary, _) => IconButton(
            onPressed: _openRequests,
            iconSize: AppIconSize.action(seniorMode),
            icon: Badge(
              isLabelVisible: summary.friendRequests > 0,
              label: Text(badgeLabel(summary.friendRequests)),
              backgroundColor: AppColors.primary,
              child: const Icon(Icons.mail_outline, color: AppColors.primary),
            ),
            tooltip: '好友邀請',
          ),
        ),
        IconButton(
          onPressed: _openBlockedUsers,
          iconSize: AppIconSize.action(seniorMode),
          icon: const Icon(Icons.block, color: AppColors.inkMuted),
          tooltip: '已封鎖名單',
        ),
        IconButton(
          onPressed: _openAddFriend,
          iconSize: AppIconSize.action(seniorMode),
          icon: const Icon(Icons.person_add_alt_1, color: AppColors.primary),
          tooltip: '加好友',
        ),
      ],
    ),
  );

  Widget _buildBody(bool seniorMode) {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      );
    }
    final friends = sortFriendsByActivity(
      _friends ?? const [],
      _conversationsByCode,
    );
    if (friends.isEmpty) {
      return TrukuEmptyState(
        icon: Icons.people_outline,
        message: '還沒有好友',
        subtitle: '輸入對方的好友碼即可加好友',
        seniorMode: seniorMode,
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      color: AppColors.primary,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        itemCount: friends.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, i) => _friendCard(friends[i], seniorMode),
      ),
    );
  }

  Widget _friendCard(Friendship f, bool seniorMode) {
    final conversation = _conversationsByCode[f.friendCode.toUpperCase()];
    // 好友列表與對話列表各自帶 unavailable，任一邊說不能用就照不能用顯示。
    if (f.unavailable || (conversation?.unavailable ?? false)) {
      return _unavailableFriendCard(
        f,
        seniorMode,
        // 只有對話列表說不能用時，好友列表的暱稱還是本名，改用對話列表給的替代文字。
        nickname: f.unavailable ? f.nickname : conversation?.nickname,
        hasHistory:
            conversation?.lastMessage != null || conversation?.lastCall != null,
      );
    }
    // 整列點擊直接進聊天室（原本是進公開檔案，另有一顆聊天鈕，兩者重複且
    // 小按鈕在實機容易誤觸）。要看公開檔案改從聊天室標題列的暱稱進入。
    return GestureDetector(
      onTap: () => _chatWithFriend(f),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.cream,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.creamDeep),
        ),
        child: Row(
          children: [
            _avatar(
              nickname: f.nickname,
              avatarId: f.avatarId,
              avatarUrl: f.avatarUrl,
              frameId: f.frameId,
              seniorMode: seniorMode,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  NicknameText(
                    f.nickname?.isNotEmpty == true ? f.nickname! : '未命名旅人',
                    friendCode: f.friendCode,
                    style: AppTypography.bodyLargeStyle(
                      seniorMode: seniorMode,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      BondLevelBadge(
                        level: f.bondLevel.level,
                        name: f.bondLevel.name,
                        seniorMode: seniorMode,
                      ),
                      ShowcaseChip(
                        showcase: f.showcase,
                        seniorMode: seniorMode,
                        onTap: () => _toggleShowcase(f),
                      ),
                    ],
                  ),
                  if (conversation != null)
                    ..._preview(conversation, seniorMode),
                ],
              ),
            ),
            if (conversation != null) ..._activity(conversation, seniorMode),
            Icon(
              Icons.chevron_right,
              color: AppColors.inkMuted,
              size: AppIconSize.chevron(seniorMode),
            ),
          ],
        ),
      ),
    );
  }

  /// 最後一則的預覽：通話「[視訊通話]」、未接來電「未接視訊通話」紅字，
  /// 訊息照舊（自己的加「你：」）。
  List<Widget> _preview(Conversation c, bool seniorMode) {
    final message = c.lastMessage;
    final String text;
    var color = AppColors.inkMuted;
    if (c.lastIsCall) {
      final missed = c.lastCall!.kind == FriendCallKind.missed;
      text = missed ? '未接視訊通話' : '[視訊通話]';
      if (missed) color = AppColors.dangerDark;
    } else if (message != null) {
      text = message.mine ? '你：${message.body}' : message.body;
    } else {
      return const [];
    }
    return [
      const SizedBox(height: 4),
      Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTypography.bodyStyle(seniorMode: seniorMode, color: color),
      ),
    ];
  }

  /// 右側的最後活動時間與其下的未讀數。
  List<Widget> _activity(Conversation c, bool seniorMode) {
    final at = c.activityAt;
    if (at == null && c.unreadCount <= 0) return const [];
    return [
      Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (at != null)
            Text(
              formatActivityTime(at),
              style: AppTypography.captionStyle(
                seniorMode: seniorMode,
                color: AppColors.inkMuted,
              ),
            ),
          if (c.unreadCount > 0) ...[
            const SizedBox(height: 4),
            _unreadBadge(c.unreadCount, seniorMode),
          ],
        ],
      ),
      const SizedBox(width: 4),
    ];
  }

  /// 帳號刪除中／被鎖的好友：灰階顯示、不能開檔案／傳訊／切換羈絆展示，
  /// 保留在列表避免使用者誤會被刪好友（後端決策 #17）。
  /// [hasHistory] 為 true 時可點進聊天室看歷史訊息（輸入列在聊天室內停用）。
  Widget _unavailableFriendCard(
    Friendship f,
    bool seniorMode, {
    String? nickname,
    bool hasHistory = false,
  }) {
    return GestureDetector(
      onTap: hasHistory ? () => _chatWithUnavailable(f) : null,
      child: Opacity(
        opacity: 0.55,
        child: _unavailableCardBody(
          f,
          nickname?.isNotEmpty == true ? nickname! : '暫時無法使用',
          seniorMode,
        ),
      ),
    );
  }

  /// 對方的暱稱、頭像已被後端換成替代值，不帶進聊天室，由聊天室自己讀 partner。
  Future<void> _chatWithUnavailable(Friendship f) async {
    await Navigator.of(
      context,
    ).push(ChatScreen.route(friendCode: f.friendCode));
    if (mounted) _load();
  }

  Widget _unavailableCardBody(Friendship f, String nickname, bool seniorMode) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.creamDeep),
      ),
      child: Row(
        children: [
          // 一律用預設頭像：後端對無法使用的帳號不給頭像。
          _avatar(nickname: nickname, seniorMode: seniorMode),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 對方帳號已無法使用，暱稱是後端的替代文字，不附末碼。
                Text(
                  nickname,
                  style: AppTypography.bodyLargeStyle(
                    seniorMode: seniorMode,
                    color: AppColors.inkMuted,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '對方帳號目前無法使用',
                  style: AppTypography.bodyStyle(
                    seniorMode: seniorMode,
                    color: AppColors.inkMuted,
                  ),
                ),
              ],
            ),
          ),
          // 沒有好友碼就無從指定對象，不給按（後端 2026-09-29 起都會給）。
          if (f.friendCode.isNotEmpty)
            IconButton(
              tooltip: '刪除好友',
              onPressed: () => _removeUnavailableFriend(f),
              iconSize: AppIconSize.action(seniorMode),
              icon: const Icon(
                Icons.person_remove_outlined,
                color: AppColors.ink,
              ),
            ),
        ],
      ),
    );
  }

  Widget _unreadBadge(int count, bool seniorMode) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: AppColors.primary,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Text(
      count > 99 ? '99+' : '$count',
      style: AppTypography.captionStyle(
        seniorMode: seniorMode,
        color: Colors.white,
      ),
    ),
  );

  Widget _avatar({
    required String? nickname,
    String? avatarId,
    String? avatarUrl,
    String? frameId,
    required bool seniorMode,
  }) {
    final size = seniorMode ? 52.0 : 44.0;
    return Container(
      decoration: frameId == null
          ? BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.gold, width: 1.5),
            )
          : null,
      child: FramedUserAvatar(
        avatarId: avatarId,
        avatarUrl: avatarUrl,
        frameId: frameId,
        itemCatalogById: _itemCatalogById,
        size: size,
        fallbackIconColor: AppColors.gold,
        fallback: DecoratedBox(
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.ink,
          ),
          child: Center(
            child: Text(
              nickname?.characters.firstOrNull ?? '?',
              style: AppTypography.bodyLargeStyle(color: AppColors.gold),
            ),
          ),
        ),
      ),
    );
  }
}
