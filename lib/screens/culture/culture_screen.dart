import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../core/constants/app_icon_size.dart';
import '../../core/constants/app_typography.dart';
import '../../models/article_models.dart';
import '../../models/content_category.dart';
import '../../models/video_models.dart';
import '../../services/article_refresh_notifier.dart';
import '../../services/article_service.dart';
import '../../services/category_service.dart';
import '../../services/display_mode_controller.dart';
import '../../services/video_service.dart';
import 'article_detail_screen.dart';
import 'article_search_screen.dart';
import 'video_detail_screen.dart';
import 'video_search_screen.dart';
import '../../shared/widgets/async_state_view.dart';
import 'widgets/culture_article_section.dart';
import 'widgets/culture_cards.dart';
import 'widgets/culture_featured_carousel.dart';

class CultureScreen extends StatefulWidget {
  /// 影音(0)/文章(1)。切換權在外層 LearnCultureScreen 固定在頂部的膠囊。
  final int cultureTabIndex;

  /// 使用者再次點擊底部「學習影音」時觸發：捲回頂部並重新整理目前分頁。
  final Listenable? reselectSignal;

  /// 本頁是否正顯示在畫面上（主分頁與子分頁都選中），決定精選輪播要不要自動翻頁。
  final bool active;

  const CultureScreen({
    super.key,
    this.cultureTabIndex = 0,
    this.reselectSignal,
    this.active = true,
  });

  @override
  State<CultureScreen> createState() => _CultureScreenState();
}

class _CultureScreenState extends State<CultureScreen> {
  static const _featuredCount = 5;

  // 0=影音, 1=文章——切換權在外層膠囊，本頁只跟著 widget 走。
  int get _tabIndex => widget.cultureTabIndex;

  /// 選中的影音分類 value，null 是「全部」。
  String? _selectedCategory;

  /// 後端的影音分類清單；還沒抓到（或第一次就失敗）時是 null，篩選列只有「全部」。
  List<ContentCategory>? _videoCategories;

  /// 最近一次載入分類的工作，精選輪播組 subtitle 前等它，名稱才會是後端的。
  Future<void> _videoCategoriesLoad = Future.value();
  String _sort = 'latest'; // latest | popular | weekly_popular
  late Future<VideoListResponse> _videosFuture;
  // 精選輪播的項目在資料抓回來時就組好存著：每次 build 重組會是新清單，
  // 輪播會以為資料換了而跳回第一張。
  List<CultureFeaturedItem>? _featuredVideos;
  List<CultureFeaturedItem>? _featuredArticles;
  final _scrollController = ScrollController();
  final _articleSectionKey = GlobalKey<CultureArticleSectionState>();

  static const _videoSortOptions = [
    ('latest', '最新影片', '最新'),
    ('popular', '熱門影片', '熱門'),
    ('weekly_popular', '本週熱門影片', '本週熱門'),
  ];

  @override
  void initState() {
    super.initState();
    _videosFuture = _fetchVideos();
    _loadVideoCategories(refresh: true);
    _loadFeaturedVideos();
    _loadFeaturedArticles();
    widget.reselectSignal?.addListener(_onReselect);
    ArticleRefreshNotifier.revision.addListener(_onArticlesChanged);
  }

  @override
  void didUpdateWidget(CultureScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reselectSignal != widget.reselectSignal) {
      oldWidget.reselectSignal?.removeListener(_onReselect);
      widget.reselectSignal?.addListener(_onReselect);
    }
    // 切進文化分頁時讀分類快取（沒有快取才打 API），不強制重抓。
    if (!oldWidget.active && widget.active) {
      _loadVideoCategories();
      _articleSectionKey.currentState?.loadCategories();
    }
    // 影音與文章共用同一條捲動，切分頁時回到頂部，不要停在另一頁的捲動位置。
    if (oldWidget.cultureTabIndex != widget.cultureTabIndex &&
        _scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
  }

  @override
  void dispose() {
    widget.reselectSignal?.removeListener(_onReselect);
    ArticleRefreshNotifier.revision.removeListener(_onArticlesChanged);
    _scrollController.dispose();
    super.dispose();
  }

  /// 管理員在 App 內編輯或下架了文章：精選輪播與文章分頁一起重抓。
  void _onArticlesChanged() {
    _loadFeaturedArticles();
    _articleSectionKey.currentState?.reload();
  }

  void _onReselect() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOut,
      );
    }
    if (_tabIndex == 0) {
      _loadVideoCategories(refresh: true);
      _loadFeaturedVideos();
      _reloadVideos();
    } else {
      _loadFeaturedArticles();
      _articleSectionKey.currentState?.reload();
    }
  }

  // 後端無獨立「精選」欄位/endpoint，改用本週熱門前幾名當本週精選輪播。
  Future<void> _loadFeaturedVideos() async {
    try {
      final res = await VideoService.fetchVideos(
        sort: 'weekly_popular',
        limit: _featuredCount,
      );
      // 等分類名稱回來再組 subtitle：組好的清單之後不再重組，免得輪播跳回第一張。
      await _videoCategoriesLoad;
      if (mounted) {
        setState(
          () => _featuredVideos = res.videos.map(_featuredVideoItem).toList(),
        );
      }
    } catch (e) {
      debugPrint('CultureScreen._loadFeaturedVideos failed: $e');
      if (mounted) setState(() => _featuredVideos = const []);
    }
  }

  Future<void> _loadFeaturedArticles() async {
    try {
      final res = await ArticleService.fetchArticles(
        sort: 'weekly_popular',
        limit: _featuredCount,
      );
      await _articleSectionKey.currentState?.categoriesLoad;
      if (mounted) {
        setState(
          () => _featuredArticles = res.articles
              .map(_featuredArticleItem)
              .toList(),
        );
      }
    } catch (e) {
      debugPrint('CultureScreen._loadFeaturedArticles failed: $e');
      if (mounted) setState(() => _featuredArticles = const []);
    }
  }

  /// 載入影音分類清單。失敗時保留上次的篩選列與選擇；回傳的 Future 不會失敗。
  Future<void> _loadVideoCategories({bool refresh = false}) {
    return _videoCategoriesLoad = _doLoadVideoCategories(refresh);
  }

  Future<void> _doLoadVideoCategories(bool refresh) async {
    final List<ContentCategory> list;
    try {
      list = await CategoryService.fetch(
        CategoryModule.videos,
        refresh: refresh,
      );
    } catch (e) {
      debugPrint('CultureScreen._loadVideoCategories failed: $e');
      return;
    }
    if (!mounted) return;
    // 選中的分類已不在篩選列（被刪或沒有影片了）：切回「全部」並重查。
    final selected = _selectedCategory;
    final dropped =
        selected != null &&
        !_visibleCategories(list).any((c) => c.value == selected);
    setState(() {
      _videoCategories = list;
      if (dropped) _selectedCategory = null;
    });
    if (dropped) _reloadVideos();
  }

  /// 篩選列只顯示有影片的分類，照後端順序。
  static List<ContentCategory> _visibleCategories(List<ContentCategory> list) =>
      list.where((c) => c.count > 0).toList();

  Future<VideoListResponse> _fetchVideos() {
    return VideoService.fetchVideos(category: _selectedCategory, sort: _sort);
  }

  void _reloadVideos() {
    setState(() {
      _videosFuture = _fetchVideos();
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: displayModeController,
      builder: (context, _) => _buildScaffold(displayModeController.isSenior),
    );
  }

  Widget _buildScaffold(bool seniorMode) {
    return ColoredBox(
      color: AppColors.midnight,
      child: CustomScrollView(
        controller: _scrollController,
        slivers: [
          SliverToBoxAdapter(child: _buildFeatured(seniorMode)),
          if (_tabIndex == 0) ...[
            SliverToBoxAdapter(child: _buildChips(seniorMode)),
            SliverToBoxAdapter(child: _buildVideoSectionHeader(seniorMode)),
            SliverToBoxAdapter(child: _buildVideoList(seniorMode)),
          ],
          // 文章分頁常駐（只是隱藏），切回來時分類、排序與已載入的清單都還在。
          SliverToBoxAdapter(
            child: Offstage(
              offstage: _tabIndex != 1,
              child: CultureArticleSection(
                key: _articleSectionKey,
                seniorMode: seniorMode,
              ),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 120)),
        ],
      ),
    );
  }

  // ── 本週精選輪播 ──────────────────────────────────────────────────────────

  // onTap 用的是 State 的 context，存起來重用不會失效。
  CultureFeaturedItem _featuredVideoItem(VideoSummary v) => CultureFeaturedItem(
    imageUrl: v.thumbnailUrl,
    title: v.title,
    subtitle:
        '${VideoCategory.label(v.category)}　|　本週 ${v.weeklyViewCount} 次觀看',
    onTap: () => Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => VideoDetailScreen(videoId: v.id))),
  );

  CultureFeaturedItem _featuredArticleItem(
    ArticleSummary a,
  ) => CultureFeaturedItem(
    imageUrl: a.coverImageUrl,
    title: a.title,
    subtitle:
        '${ArticleCategory.label(a.category)}　|　本週 ${a.weeklyViewCount} 次閱讀',
    onTap: () => Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ArticleDetailScreen(articleId: a.id)),
    ),
  );

  Widget _buildFeatured(bool seniorMode) {
    final isArticles = _tabIndex == 1;
    return CultureFeaturedCarousel(
      key: ValueKey(isArticles ? 'featured_articles' : 'featured_videos'),
      seniorMode: seniorMode,
      active: widget.active,
      action: _buildSearchButton(seniorMode),
      items: isArticles ? _featuredArticles : _featuredVideos,
    );
  }

  // 搜尋鈕沿用原本 hero 的位置：疊在精選卡右上角，不跟著輪播翻頁。
  Widget _buildSearchButton(bool seniorMode) {
    final size = seniorMode ? 48.0 : 40.0;
    return GestureDetector(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => _tabIndex == 0
              ? const VideoSearchScreen()
              : const ArticleSearchScreen(),
        ),
      ),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.black.withValues(alpha: 0.3),
          border: Border.all(color: AppColors.gold.withValues(alpha: 0.25)),
        ),
        child: Center(
          child: Icon(
            Icons.search,
            size: AppIconSize.action(seniorMode),
            color: AppColors.gold,
          ),
        ),
      ),
    );
  }

  // ── Category Chips ────────────────────────────────────────────────────────

  Widget _buildChips(bool seniorMode) {
    // 第一顆固定是「全部」（value null），其後照後端順序。
    final chips = <(String?, String)>[
      (null, '全部'),
      for (final c in _visibleCategories(_videoCategories ?? const []))
        (c.value, c.label),
    ];
    return CultureChipsRow(
      chips: Row(
        children: List.generate(chips.length, (i) {
          final (value, label) = chips[i];
          final active = _selectedCategory == value;
          return Padding(
            padding: EdgeInsets.only(right: i < chips.length - 1 ? 8 : 0),
            child: GestureDetector(
              onTap: () {
                setState(() => _selectedCategory = value);
                _reloadVideos();
              },
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: seniorMode ? 12 : 8,
                ),
                decoration: BoxDecoration(
                  color: active ? AppColors.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(20),
                  border: active
                      ? null
                      : Border.all(
                          color: AppColors.cream.withValues(alpha: 0.19),
                        ),
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: AppTypography.size(
                      AppTypography.body,
                      seniorMode: seniorMode,
                    ),
                    color: active ? AppColors.creamLight : AppColors.cream,
                    letterSpacing: 2.0,
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  // ── Video Section ────────────────────────────────────────────────────────

  Widget _buildVideoSectionHeader(bool seniorMode) {
    final title = _videoSortOptions.firstWhere((opt) => opt.$1 == _sort).$2;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
      // 窄螢幕（精簡模式字級放大後）標題與排序放不下一行時，排序換到下一行。
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.end,
        alignment: WrapAlignment.spaceBetween,
        runSpacing: 8,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: AppTypography.serif(
                  fontSize: AppTypography.size(
                    AppTypography.bodyLarge,
                    seniorMode: seniorMode,
                  ),
                  fontWeight: FontWeight.w600,
                  color: AppColors.cream,
                  letterSpacing: 1.5,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'patas hngak',
                style: AppTypography.latin(
                  fontStyle: FontStyle.italic,
                  fontSize: AppTypography.size(
                    AppTypography.caption,
                    seniorMode: seniorMode,
                  ),
                  color: AppColors.fog,
                  letterSpacing: 3.6,
                ),
              ),
            ],
          ),
          CultureSortLabels(
            options: [for (final opt in _videoSortOptions) (opt.$1, opt.$3)],
            selected: _sort,
            seniorMode: seniorMode,
            onChanged: (value) {
              setState(() => _sort = value);
              _reloadVideos();
            },
          ),
        ],
      ),
    );
  }

  Widget _buildVideoList(bool seniorMode) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: FutureBuilder<VideoListResponse>(
        future: _videosFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const TrukuLoadingView(topPadding: 40);
          }
          if (snapshot.hasError) {
            return TrukuErrorView(
              error: snapshot.error,
              onRetry: _reloadVideos,
              seniorMode: seniorMode,
              fallback: '影片載入失敗，請稍後再試',
              topPadding: 24,
            );
          }
          final videos = snapshot.data!.videos;
          if (videos.isEmpty) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 40),
              child: Center(
                child: Text(
                  '目前沒有影片',
                  style: TextStyle(
                    color: AppColors.fog,
                    fontSize: AppTypography.size(
                      AppTypography.body,
                      seniorMode: seniorMode,
                    ),
                  ),
                ),
              ),
            );
          }
          return Column(
            children: [
              for (final v in videos)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: CultureVideoCard(video: v, seniorMode: seniorMode),
                ),
            ],
          );
        },
      ),
    );
  }
}
