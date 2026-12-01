// 看板貼文列表。下拉刷新、觸底分頁、按讚與收藏的樂觀更新都在這裡。
//
// 資料來源以 callback 注入而不是直接呼叫 ForumService：測試才能在沒有網路的
// 情況下驅動分頁與回滾，同一個元件也能被「我的收藏」與搜尋結果重複使用。

import 'package:flutter/material.dart';
import '../../shared/widgets/async_state_view.dart';

import '../../core/constants/app_colors.dart';
import '../../core/network/api_client.dart';
import '../../models/forum_models.dart';
import '../../models/shop_item.dart';
import '../../services/account_lock_controller.dart';
import '../../services/block_refresh_notifier.dart';
import '../../services/display_mode_controller.dart';
import '../../services/shop_service.dart';
import '../../shared/widgets/truku_empty_state.dart';
import 'widgets/forum_post_card.dart';
import '../../shared/widgets/app_toast.dart';

typedef ForumPageLoader =
    Future<ForumPostPage> Function({String? cursor, int? after});
typedef ForumLikeToggler =
    Future<({bool liked, int likeCount})> Function(
      int postId, {
      required bool like,
    });
typedef ForumBookmarkToggler =
    Future<bool> Function(int postId, {required bool add});

class ForumBoardView extends StatefulWidget {
  final ForumPageLoader loadPage;
  final ForumLikeToggler toggleLike;
  final ForumBookmarkToggler toggleBookmark;

  /// 開啟貼文詳情。[imageIndex] 不為 null 時代表使用者是點附圖進來的，
  /// 詳情頁會直接疊上全螢幕圖片檢視，返回時剛好落在內文頁。
  final void Function(ForumPost post, {int? imageIndex}) onOpenPost;
  final String emptyMessage;

  /// 空狀態的副標。預設引導發文，不適合發文的清單（例如已隱藏的貼文）自行換掉。
  final String emptySubtitle;
  final bool prependOnRefresh;

  /// 資料來源的身分識別。closure 之間永遠不會相等（即使程式碼相同），
  /// 所以是否要整份重載改用這個值比對，而不是比較 loadPage 本身。
  /// null 代表這個畫面不需要身分驅動的重載（例如收藏頁）。
  final String? reloadKey;

  /// 下拉刷新時一併執行的額外工作（例如廣場頁要重載近期活動與未讀數）。
  /// 使用者下拉時預期的是「整頁更新」，只更新貼文會與這個直覺不符。
  final Future<void> Function()? onRefresh;

  /// 貼文列表上方要一起捲動的內容（標題、篩選 tab 等）。放進同一個 ListView
  /// 而不是外層另一個 Column，這樣才會跟著貼文一起往上捲，而不是浮在畫面上。
  /// 不論載入中／失敗／空清單都會顯示，避免捲動內容忽有忽無。
  final Widget? header;

  /// 通知時整份重載。下拉刷新只補比第一篇更新的貼文，舊貼文重新變得可見
  /// （例如在別頁取消隱藏）時不會回來，得靠這條訂閱；廣場活在 IndexedStack 內，
  /// 不會自己重抓。null 代表不需要。
  final Listenable? reloadListenable;

  /// 每張卡片 footer 的額外動作，交給 [ForumPostCard.footerAction]。
  /// 回傳 null 代表這張卡片不需要。
  final Widget? Function(ForumPost post)? cardAction;

  const ForumBoardView({
    super.key,
    required this.loadPage,
    required this.toggleLike,
    required this.toggleBookmark,
    required this.onOpenPost,
    this.emptyMessage = '這個看板還沒有貼文',
    this.emptySubtitle = '下拉重新整理，或成為第一位分享的人。',
    this.prependOnRefresh = true,
    this.reloadKey,
    this.onRefresh,
    this.header,
    this.reloadListenable,
    this.cardAction,
  });

  @override
  State<ForumBoardView> createState() => ForumBoardViewState();
}

class ForumBoardViewState extends State<ForumBoardView> {
  final _scrollController = ScrollController();
  final List<ForumPost> _pinned = [];
  final List<ForumPost> _posts = [];

  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  String? _nextCursor;
  Map<String, ShopItem> _itemCatalogById = const {};

  /// 請求世代：_load（切換看板/篩選、下拉刷新）每次遞增，_load/_loadMore
  /// 的回應套用前比對，過期回應整段忽略。
  int _reqGen = 0;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _load();
    _loadItemCatalog();
    BlockRefreshNotifier.revision.addListener(_load);
    widget.reloadListenable?.addListener(_load);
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

  @override
  void didUpdateWidget(covariant ForumBoardView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // reloadKey 代表資料來源的身分；closure 本身即使程式碼相同也永遠不相等，
    // 比較它會在無關的 setState（例如父層更新未讀數）時誤觸發整份重載。
    if (oldWidget.reloadKey != widget.reloadKey) _load();
    if (oldWidget.reloadListenable != widget.reloadListenable) {
      oldWidget.reloadListenable?.removeListener(_load);
      widget.reloadListenable?.addListener(_load);
    }
  }

  @override
  void dispose() {
    BlockRefreshNotifier.revision.removeListener(_load);
    widget.reloadListenable?.removeListener(_load);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 300) _loadMore();
  }

  Future<void> _load() async {
    final gen = ++_reqGen;
    setState(() {
      _loading = true;
      // 飛行中的分頁請求已過期：不清掉旗標的話它回來會把舊游標的貼文
      // append 進剛清空的新清單，造成清單混雜、游標錯亂。
      _loadingMore = false;
      _error = null;
    });
    try {
      final page = await widget.loadPage();
      if (!mounted || gen != _reqGen) return;
      setState(() {
        _pinned
          ..clear()
          ..addAll(page.pinned);
        _posts
          ..clear()
          ..addAll(page.posts);
        _nextCursor = page.pageInfo.nextCursor;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted || gen != _reqGen) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (e) {
      // 非 ApiException（解析錯誤等）原本會逸出，讓 _loading 永遠停在 true。
      debugPrint('ForumBoardView._load failed: $e');
      if (!mounted || gen != _reqGen) return;
      setState(() {
        _error = '載入失敗，請稍後再試';
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _nextCursor == null) return;
    final gen = _reqGen;
    setState(() => _loadingMore = true);
    try {
      final page = await widget.loadPage(cursor: _nextCursor);
      if (!mounted || gen != _reqGen) return;
      setState(() {
        _posts.addAll(page.posts);
        _nextCursor = page.pageInfo.nextCursor;
        _loadingMore = false;
      });
    } on ApiException catch (e) {
      if (!mounted || gen != _reqGen) return;
      setState(() => _loadingMore = false);
      _toast(e.message);
    }
  }

  /// 下拉刷新：貼文與呼叫端的額外工作並行，兩者都完成才收起轉圈動畫。
  Future<void> refresh() async {
    final extra = widget.onRefresh?.call();
    await Future.wait([_refreshPosts(), ?extra]);
  }

  /// 用 after 只取斷層後的新貼文，接在最前面。
  /// 列表為空、或呼叫端表示沒有「比某 id 新」語意（如收藏頁）時，退回整份重載。
  Future<void> _refreshPosts() async {
    if (_posts.isEmpty || !widget.prependOnRefresh) return _load();
    try {
      final page = await widget.loadPage(after: _posts.first.id);
      if (!mounted) return;
      setState(() {
        // 後端只在第一頁回傳 pinned，帶 after 時一律是空陣列，
        // 直接覆蓋會讓置頂區在下拉一次後消失。只有真的有帶回來才更新。
        if (page.pinned.isNotEmpty) {
          _pinned
            ..clear()
            ..addAll(page.pinned);
        }
        _posts.insertAll(0, page.posts);
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      _toast(e.message);
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    showAppToast(context, message);
  }

  /// 就地替換一筆貼文（置頂區與一般區都找）。
  void _replace(ForumPost post) {
    final pinnedIndex = _pinned.indexWhere((p) => p.id == post.id);
    if (pinnedIndex >= 0) _pinned[pinnedIndex] = post;
    final index = _posts.indexWhere((p) => p.id == post.id);
    if (index >= 0) _posts[index] = post;
  }

  Future<void> _like(ForumPost post) async {
    // 唯讀帳號只擋「按讚」，取消讚後端放行。
    if (!post.isLiked && blockIfReadOnly()) return;
    final original = post;
    setState(() => _replace(post.toggledLike()));
    try {
      final result = await widget.toggleLike(post.id, like: !post.isLiked);
      if (!mounted) return;
      // 以後端算出的真實計數校正，不沿用樂觀值。
      setState(
        () => _replace(
          original.copyWith(isLiked: result.liked, likeCount: result.likeCount),
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _replace(original));
      _handleActionError(e);
    }
  }

  /// 403 BLOCKED：與作者有封鎖關係（列表還沒重新整理時會發生），提示後重載列表。
  void _handleActionError(ApiException e) {
    if (!e.isBlocked) return _toast(e.message);
    _toast('無法與此使用者互動');
    _load();
  }

  Future<void> _bookmark(ForumPost post) async {
    final original = post;
    setState(() => _replace(post.toggledBookmark()));
    try {
      final added = await widget.toggleBookmark(
        post.id,
        add: !post.isBookmarked,
      );
      if (!mounted) return;
      setState(() => _replace(original.copyWith(isBookmarked: added)));
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _replace(original));
      _handleActionError(e);
    }
  }

  /// 貼文被刪除（詳情頁回報 404 或作者本人刪除）時從列表移除。
  void removePost(int postId) {
    setState(() {
      _pinned.removeWhere((p) => p.id == postId);
      _posts.removeWhere((p) => p.id == postId);
    });
  }

  /// 詳情頁把更新後的貼文（讚數、留言數、收藏狀態…）帶回來時，就地替換這一筆。
  void replacePost(ForumPost post) {
    setState(() => _replace(post));
  }

  /// 別的畫面（收藏頁、搜尋頁）改了收藏狀態時同步這一筆。
  /// 只有收藏欄位會變，其餘沿用本地既有的值——那些畫面沒有更新的計數可帶回來。
  void setBookmarked(int postId, bool bookmarked) {
    ForumPost? found;
    final pinnedIndex = _pinned.indexWhere((p) => p.id == postId);
    if (pinnedIndex >= 0) found = _pinned[pinnedIndex];
    final index = _posts.indexWhere((p) => p.id == postId);
    if (index >= 0) found = _posts[index];
    if (found == null) return;
    final updated = found.copyWith(isBookmarked: bookmarked);
    setState(() => _replace(updated));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: displayModeController,
    builder: (context, _) => RefreshIndicator(
      color: AppColors.primary,
      onRefresh: refresh,
      // 所有狀態都包在同一個可捲動容器裡：載入中、載入失敗、空清單也要能下拉。
      // 失敗時尤其重要——那正是最需要重試的時候。
      // 空清單時頁首固定在頂端，只有 TrukuEmptyState 在剩餘空間垂直置中——
      // 整欄一起置中會把頁首往下推，切到空分類時標題跟著跳。
      child: _isEmptyState
          ? CustomScrollView(
              controller: _scrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                if (widget.header != null)
                  SliverToBoxAdapter(child: widget.header),
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 100),
                    child: Center(
                      child: _buildEmptyState(displayModeController.isSenior),
                    ),
                  ),
                ),
              ],
            )
          : ListView(
              controller: _scrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 100),
              children: _buildBody(displayModeController.isSenior),
            ),
    ),
  );

  bool get _isEmptyState =>
      !_loading && _error == null && _pinned.isEmpty && _posts.isEmpty;

  Widget _buildEmptyState(bool seniorMode) => TrukuEmptyState(
    icon: Icons.forum_outlined,
    message: widget.emptyMessage,
    subtitle: widget.emptySubtitle,
    seniorMode: seniorMode,
    scrollable: false,
  );

  List<Widget> _buildBody(bool seniorMode) {
    final header = widget.header;

    if (_loading) {
      return [
        ?header,
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 60),
          child: Center(
            child: CircularProgressIndicator(color: AppColors.primary),
          ),
        ),
      ];
    }
    if (_error != null) {
      return [
        ?header,
        TrukuErrorView(
          message: _error!,
          onRetry: _load,
          seniorMode: seniorMode,
          topPadding: 60,
        ),
      ];
    }

    final all = [..._pinned, ..._posts];
    return [
      ?header,
      // 上方留白讓第一張卡片與上面的內容分開，不會黏在一起。
      const SizedBox(height: 14),
      for (final post in all)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: ForumPostCard(
            post: post,
            onTap: () => widget.onOpenPost(post),
            onImageTap: (i) => widget.onOpenPost(post, imageIndex: i),
            onLike: () => _like(post),
            onBookmark: () => _bookmark(post),
            itemCatalogById: _itemCatalogById,
            onAuthorProfileReturn: _load,
            footerAction: widget.cardAction?.call(post),
          ),
        ),
      if (_loadingMore)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 16),
          child: Center(
            child: SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.primary,
              ),
            ),
          ),
        ),
    ];
  }
}
