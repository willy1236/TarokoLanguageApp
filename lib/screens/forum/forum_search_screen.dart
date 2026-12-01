// 關鍵字搜尋。
//
// 後端用 pg_trgm 做子字串比對，沒有相關度排序，結果依 id 遞減，
// 所以介面不宣稱「最相關」，只說「搜尋結果」。

import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import 'forum_theme.dart';
import '../../core/constants/app_typography.dart';
import '../../models/forum_models.dart';
import '../../models/tribe_model.dart';
import '../../services/forum_service.dart';
import '../../services/display_mode_controller.dart';
import '../../services/search_assist_service.dart';
import '../../shared/widgets/module_search_bar.dart';
import '../../shared/widgets/search_suggestions.dart';
import 'forum_board_view.dart';
import 'forum_detail_screen.dart';
import '../../shared/widgets/filter_pill.dart';

class ForumSearchScreen extends StatefulWidget {
  final List<ForumBoard> boards;

  /// 在搜尋結果裡改了收藏狀態時回報，讓推開這一頁的列表同步書籤圖示。
  final void Function(int postId, bool bookmarked)? onBookmarkChanged;

  const ForumSearchScreen({
    super.key,
    this.boards = const [],
    this.onBookmarkChanged,
  });

  @override
  State<ForumSearchScreen> createState() => _ForumSearchScreenState();
}

class _ForumSearchScreenState extends State<ForumSearchScreen> {
  final _controller = TextEditingController();
  final _boardViewKey = GlobalKey<ForumBoardViewState>();
  String? _query;
  String? _boardSlug;
  String? _range;
  Tribe? _tribe;
  String? _hint;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _controller.text.trim();
    if (text.length < ForumService.searchMin ||
        text.length > ForumService.searchMax) {
      setState(() {
        _hint = '請輸入 ${ForumService.searchMin}-${ForumService.searchMax} 字的關鍵字';
        _query = null;
      });
      return;
    }
    setState(() {
      _hint = null;
      _query = text;
    });
  }

  void _onTribeSelected(Tribe? tribe) {
    setState(() => _tribe = tribe);
  }

  void _setRange(String? range) {
    setState(() => _range = range);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: displayModeController,
    builder: (context, _) => Theme(
      data: forumTheme(context),
      child: _buildScaffold(context, displayModeController.isSenior),
    ),
  );

  Widget _buildScaffold(BuildContext context, bool seniorMode) {
    final query = _query;
    return Scaffold(
      backgroundColor: AppColors.creamLight,
      appBar: ModuleSearchAppBar(
        controller: _controller,
        hint: '搜尋貼文',
        onSubmit: _submit,
        palette: SearchBarPalette.light,
        seniorMode: seniorMode,
        titleFontSize: AppTypography.bodyLarge + AppTypography.seniorStep,
      ),
      body: Column(
        children: [
          ModuleSearchFilterRow(
            range: _range,
            onRangeSelected: _setRange,
            tribe: _tribe,
            onTribeSelected: _onTribeSelected,
            palette: SearchBarPalette.light,
            seniorMode: seniorMode,
            leading: widget.boards.isEmpty
                ? const []
                : [
                    _chip('全部看板', null, seniorMode),
                    for (final board in widget.boards)
                      _chip(board.name, board.slug, seniorMode),
                    const VerticalDivider(width: 16, indent: 12, endIndent: 12),
                  ],
          ),
          if (_hint != null)
            Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                _hint!,
                style: TextStyle(
                  color: AppColors.inkMuted,
                  fontSize: seniorMode
                      ? AppTypography.bodyLarge + AppTypography.seniorStep
                      : null,
                ),
              ),
            ),
          if (query == null && _hint == null)
            SearchSuggestions(
              module: SearchModule.forum,
              palette: SearchBarPalette.light,
              seniorMode: seniorMode,
              placeholder: '輸入關鍵字開始搜尋',
              onSelected: (q) {
                _controller.text = q;
                _submit();
              },
            ),
          if (query != null)
            Expanded(
              child: ForumBoardView(
                key: _boardViewKey,
                reloadKey: '$query|$_boardSlug|$_range|${_tribe?.id}',
                emptyMessage: '找不到符合的貼文',
                // 搜尋沒有「比某 id 新」語意，下拉刷新一律整份重載，
                // 所以 loadPage 只需按 cursor 分頁。
                prependOnRefresh: false,
                loadPage: ({cursor, after}) => ForumService.search(
                  query,
                  board: _boardSlug,
                  range: _range,
                  tribeId: _tribe?.id,
                  cursor: cursor,
                ),
                toggleLike: ForumService.likePost,
                toggleBookmark: (postId, {required add}) async {
                  final result = await ForumService.bookmarkPost(
                    postId,
                    add: add,
                  );
                  widget.onBookmarkChanged?.call(postId, result);
                  return result;
                },
                onOpenPost: (post, {imageIndex}) async {
                  final result = await Navigator.push<ForumDetailResult>(
                    context,
                    ForumDetailScreen.route(
                      postId: post.id,
                      initialImageIndex: imageIndex,
                      onPostChanged: (p) {
                        _boardViewKey.currentState?.replacePost(p);
                        widget.onBookmarkChanged?.call(p.id, p.isBookmarked);
                      },
                    ),
                  );
                  if (result == null) return;
                  if (result.removesFromFeed) {
                    _boardViewKey.currentState?.removePost(post.id);
                  }
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _chip(String label, String? slug, bool seniorMode) => Padding(
    padding: const EdgeInsets.only(right: 8, top: 6, bottom: 6),
    child: FilterPill(
      label: label,
      selected: _boardSlug == slug,
      seniorMode: seniorMode,
      onTap: () => setState(() => _boardSlug = slug),
    ),
  );
}
