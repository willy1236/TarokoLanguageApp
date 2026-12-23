import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../core/constants/app_density.dart';
import '../../core/constants/app_typography.dart';
import '../../models/shop_item.dart';
import '../../services/display_mode_controller.dart';
import '../../shared/widgets/truku_painters.dart';
import '../../shared/widgets/truku_widgets.dart';
import '../../shared/widgets/mode_card.dart';
import '../../shared/widgets/millet_coin_icon.dart';
import '../../shared/widgets/display_mode_toggle_icon.dart';
import '../profile/about_app_screen.dart';
import '../../core/constants/app_motion.dart';
import '../../shared/widgets/animated_count.dart';
import '../shop/shop_screen.dart';

// 五張模式卡資料（依設計稿）
const List<ModeData> _modes = [
  ModeData(
    key: 'learn',
    zh: '族語學習',
    truku: 'Kari Truku',
    sub: '一天一句·從問候開始',
    bg: AppColors.primary,
    fg: AppColors.creamLight,
    accent: AppColors.gold,
    icon: 'lesson',
  ),
  ModeData(
    key: 'culture',
    zh: '文化影音',
    truku: 'Lnglungan',
    sub: '部落故事與傳統知識',
    bg: AppColors.midnight,
    fg: AppColors.creamLight,
    accent: AppColors.gold,
    icon: 'film',
  ),
  ModeData(
    key: 'video',
    zh: '視訊',
    truku: 'Pgkala',
    sub: '和 rudan 一對一',
    bg: AppColors.moss,
    fg: AppColors.creamLight,
    accent: AppColors.gold,
    icon: 'comm',
  ),
  ModeData(
    key: 'plaza',
    zh: '廣場',
    truku: 'Alang',
    sub: '族人的動態',
    bg: AppColors.creamLight,
    fg: AppColors.primary,
    accent: AppColors.primary,
    icon: 'plaza',
  ),
  ModeData(
    key: 'event',
    zh: '活動',
    truku: 'Smratuc',
    sub: '部落聚會與走讀',
    bg: AppColors.gold,
    fg: AppColors.ink,
    accent: AppColors.primary,
    icon: 'event',
  ),
];

// 兒童模式的卡片文案（zh, sub），依 docs/tickets/2026-12-01_兒童模式_文案對照.md「首頁」段。
const Map<String, (String, String)> _kidsModeText = {
  'learn': ('學族語', '每天學一句，先從打招呼開始'),
  'culture': ('看影片', '聽部落的故事'),
  'video': ('視訊聊天', '跟 rudan 聊聊天'),
  'plaza': ('廣場', '看看大家在做什麼'),
  'event': ('活動', '一起去部落玩'),
};

List<ModeData> _modesFor({required bool kids}) => [
  for (final m in _modes)
    if (kids)
      m.withText(zh: _kidsModeText[m.key]!.$1, sub: _kidsModeText[m.key]!.$2)
    else
      m,
];

// ModeData.key → MainContainer 的分頁 index（見 lib/main.dart 的 IndexedStack 順序）。
// learn/culture 共用「學習影音」分頁、plaza/event 共用「廣場活動」分頁、
// 視訊配對在「我的」分頁內，落在哪個子分頁由 _modeSubTab 決定。
const Map<String, int> _modeTabIndex = {
  'learn': 1,
  'culture': 1,
  'plaza': 2,
  'event': 2,
  'video': 4,
};

// learn/culture 的子分頁（LearnCultureScreen: 0=學習,1=影音,2=文章）、
// plaza/event 的子分頁（PlazaEventScreen: 0=廣場,1=活動）、
// video 的子分頁（ProfileVideoScreen: 0=個人資料,1=視訊配對）。
const Map<String, int> _modeSubTab = {
  'learn': 0,
  'culture': 1,
  'plaza': 0,
  'event': 1,
  'video': 1,
};

class HomeScreen extends StatelessWidget {
  final VoidCallback? onShowProfile;
  final void Function(int tabIndex, {int? subTab})? onNavigateToTab;
  final String? displayName;
  final int? millet;
  final String? avatarId;
  final String? avatarUrl;
  final Map<String, ShopItem> itemCatalogById;
  final bool checkedInToday;
  final int checkinStreak;
  final int weeklyCheckinCount;
  final bool weeklyBonusEarned;
  final VoidCallback? onCheckin;

  /// 訪客沒有簽到與小米幣，不顯示進度卡。
  final bool isGuest;

  const HomeScreen({
    super.key,
    this.isGuest = false,
    this.onShowProfile,
    this.onNavigateToTab,
    this.displayName,
    this.millet,
    this.avatarId,
    this.avatarUrl,
    this.itemCatalogById = const {},
    this.checkedInToday = false,
    this.checkinStreak = 0,
    this.weeklyCheckinCount = 0,
    this.weeklyBonusEarned = false,
    this.onCheckin,
  });

  void _onModeTap(ModeData mode) {
    final index = _modeTabIndex[mode.key];
    if (index != null) {
      onNavigateToTab?.call(index, subTab: _modeSubTab[mode.key]);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: displayModeController,
    builder: (context, _) => _buildPage(
      context,
      displayModeController.isSenior,
      _modesFor(kids: context.isKidsMode),
    ),
  );

  // 一般模式首頁一頁完整顯示（見 _buildFittedPage）。精簡模式字放大後可能塞不下，2x2 模式卡
  // 仍吃滿剩餘高度，但畫面太矮時整頁可捲動。
  Widget _buildPage(
    BuildContext context,
    bool seniorMode,
    List<ModeData> modes,
  ) {
    return ColoredBox(
      color: AppColors.creamLight,
      child: SafeArea(
        bottom: false,
        child: seniorMode
            ? CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildTopStrip(),
                        _buildHeader(context, seniorMode),
                      ],
                    ),
                  ),
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _buildSeniorModeGrid(modes),
                  ),
                ],
              )
            : _buildFittedPage(context, modes),
      ),
    );
  }

  // 一般模式首頁永遠一頁完整顯示、不捲動，並讓不同長寬比的畫面看起來一致：
  // - 畫面太矮（web 矮視窗、橫向、分割畫面）：以 _designMinHeight
  //   為基準排版後整頁等比縮小，版面比例不變、不會出現半截捲動區。
  // - 系統字級放大（textScale > 1）：不縮小，改為整頁可捲動，字才真的放大。
  // - 畫面太高（細長手機）：模式卡列高封頂，多出的空間平均分到進度卡與模式卡
  //   之間、以及模式卡下方，避免卡片被拉得過長。
  static const _designMinHeight = 680.0;
  static const _modeRowMaxHeight = 190.0;
  static const _modeRowGap = 12.0;

  Widget _buildFittedPage(BuildContext context, List<ModeData> modes) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final textScale = MediaQuery.textScalerOf(context).scale(1.0);
        final minHeight = _designMinHeight * textScale;
        final page = _buildPageColumn(context, textScale, modes);
        if (constraints.maxHeight >= minHeight) return page;
        // 系統字級放大時不縮小整頁（縮小會把放大的字抵銷掉），改成以 minHeight 排版、
        // 超出畫面的部分上下捲動。
        if (textScale > 1.0) {
          return SingleChildScrollView(
            child: SizedBox(height: minHeight, child: page),
          );
        }
        // 一般字級：以 minHeight 排版，寬度同比例放大，再由 FittedBox 等比縮回可用空間。
        final scale = constraints.maxHeight / minHeight;
        return FittedBox(
          fit: BoxFit.contain,
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: constraints.maxWidth / scale,
            height: minHeight,
            child: page,
          ),
        );
      },
    );
  }

  Widget _buildPageColumn(
    BuildContext context,
    double textScale,
    List<ModeData> modes,
  ) {
    return Column(
      children: [
        _buildTopStrip(),
        _buildHeader(context, false),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              const bottomPad = 12.0;
              // 平板寬度下卡片本身就寬，列高上限跟著寬度放大，避免中間留大片空白；
              // 手機寬度算出來低於 _modeRowMaxHeight，行為不變。
              final pairCellWidth =
                  (constraints.maxWidth - 48 - _modeRowGap) / 2;
              final rowMax = math.max(
                _modeRowMaxHeight * textScale,
                pairCellWidth * 0.6,
              );
              final gridMax = rowMax * 3 + _modeRowGap * 2;
              final extra = constraints.maxHeight - bottomPad - gridMax;
              if (extra <= 0) return _buildModeGrid(modes);
              return Column(
                children: [
                  SizedBox(height: extra / 2),
                  SizedBox(
                    height: gridMax + bottomPad,
                    child: _buildModeGrid(modes),
                  ),
                  SizedBox(height: extra / 2),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  // 精簡模式只列 AppDensity.maxHomeSections 張卡，排成 2x2；「族語學習」省略，
  // 仍可從導航列「學習影音」進入。
  static const _seniorModeKeys = ['plaza', 'event', 'video', 'culture'];

  Widget _buildSeniorModeGrid(List<ModeData> allModes) {
    final modes = [
      for (final key in _seniorModeKeys.take(AppDensity.maxHomeSections))
        allModes.firstWhere((m) => m.key == key),
    ];
    Widget cell(int i) => Expanded(
      child: i < modes.length
          ? ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 120),
              child: ModeCard(
                mode: modes[i],
                seniorMode: true,
                onTap: () => _onModeTap(modes[i]),
              ),
            )
          : const SizedBox.shrink(),
    );
    Widget row(int start) => Expanded(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [cell(start), const SizedBox(width: 12), cell(start + 1)],
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
      child: Column(children: [row(0), const SizedBox(height: 12), row(2)]),
    );
  }

  // ① 頂部色條（6px）
  Widget _buildTopStrip() {
    return SizedBox(
      height: 6,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.none,
        children: [
          const ColoredBox(color: AppColors.primary),
          Opacity(
            opacity: 0.4,
            child: CustomPaint(
              painter: const TrukuWeavePainter(
                color: AppColors.gold,
                opacity: 1.0,
                scale: 0.4,
              ),
            ),
          ),
          // 上方對稱菱形裝飾，呼應下方今日進度卡右上角的菱形
          Positioned(
            top: -14,
            right: 16,
            child: Opacity(
              opacity: 0.18,
              child: TrukuDiamond(
                size: 40,
                color: AppColors.gold,
                strokeWidth: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ② 標頭 + ③ 今日進度卡
  Widget _buildHeader(BuildContext context, bool seniorMode) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 問候列 + Logo（取代原本的個人資料頭像）
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 精簡模式隱藏族語問候眉標，只留中文主標。
                    if (!seniorMode) ...[
                      Text(
                        'Embiyax su hug · 你好',
                        style: AppTypography.latin(
                          fontStyle: FontStyle.italic,
                          fontSize: AppTypography.body,
                          color: AppColors.inkMuted,
                          letterSpacing: 2.0,
                        ),
                      ),
                      const SizedBox(height: 2),
                    ],
                    // 與廣場、活動主標一致：保持一行，寬度不足時縮小字級而非換行或截字。
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '${isGuest ? '訪客' : displayName ?? 'Yudaw'}${context.modeText('，今天學什麼？', kids: '，今天想學什麼呢？')}',
                        maxLines: 1,
                        style: AppTypography.serif(
                          fontSize: seniorMode
                              ? AppTypography.display28
                              : AppTypography.display24,
                          fontWeight: FontWeight.w600,
                          color: AppColors.ink,
                          letterSpacing: 1.0,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const DisplayModeToggleIcon(),
              const SizedBox(width: 10),
              GestureDetector(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const AboutAppScreen()),
                ),
                child: Image.asset(
                  'assets/icon/logo.png',
                  width: 48,
                  height: 48,
                ),
              ),
            ],
          ),

          // ③ 今日進度卡（暗色）
          if (!isGuest) ...[
            const SizedBox(height: 18),
            _TodayProgressCard(
              millet: millet,
              checkedInToday: checkedInToday,
              checkinStreak: checkinStreak,
              weeklyCheckinCount: weeklyCheckinCount,
              weeklyBonusEarned: weeklyBonusEarned,
              seniorMode: seniorMode,
              onCheckin: onCheckin,
            ),
          ],
        ],
      ),
    );
  }

  // ④ 模式卡格（第一張全寬，後四張兩欄），三列平分給定高度。
  // 高度下限由 _buildFittedPage 的等比縮放保證，上限由 _buildPageColumn 封頂。
  //
  // Scaffold(extendBody: false) 已經把導覽列的高度從 body 可用空間中扣除，
  // 這裡不需要再手動預留底部間距。
  Widget _buildModeGrid(List<ModeData> modes) {
    final rows = [
      _modeRowLarge(modes[3]),
      _modeRowPair(modes[1], modes[2]),
      _modeRowPair(modes[0], modes[4]),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const SizedBox(height: _modeRowGap),
            Expanded(child: rows[i]),
          ],
        ],
      ),
    );
  }

  Widget _modeRowLarge(ModeData mode) =>
      ModeCard(mode: mode, large: true, onTap: () => _onModeTap(mode));

  Widget _modeRowPair(ModeData left, ModeData right) => Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(
        child: ModeCard(mode: left, onTap: () => _onModeTap(left)),
      ),
      const SizedBox(width: _modeRowGap),
      Expanded(
        child: ModeCard(mode: right, onTap: () => _onModeTap(right)),
      ),
    ],
  );
}

// ─── 今日進度卡 ──────────────────────────────────────────────────────────────

class _TodayProgressCard extends StatelessWidget {
  final int? millet;
  final bool checkedInToday;
  final int checkinStreak;
  final int weeklyCheckinCount;
  final bool weeklyBonusEarned;
  final bool seniorMode;
  final VoidCallback? onCheckin;

  const _TodayProgressCard({
    this.millet,
    this.checkedInToday = false,
    this.checkinStreak = 0,
    this.weeklyCheckinCount = 0,
    this.weeklyBonusEarned = false,
    this.seniorMode = false,
    this.onCheckin,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.hardEdge,
      decoration: BoxDecoration(
        color: AppColors.ink,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Stack(
        children: [
          // 右上角菱形背景裝飾
          Positioned(
            right: -10,
            top: -10,
            child: Opacity(
              opacity: 0.18,
              child: TrukuDiamond(
                size: 120,
                color: AppColors.gold,
                strokeWidth: 1.5,
              ),
            ),
          ),

          // 卡片內容
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 標籤列 + 小米幣 chip
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // 精簡模式隱藏英文／族語眉標，小米幣 chip 仍靠右。
                    if (seniorMode)
                      const SizedBox.shrink()
                    else
                      // 窄螢幕時與小米幣 chip 搶寬度，縮小眉標而非 overflow。
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'TODAY · SAYANG',
                            style: AppTypography.latin(
                              fontStyle: FontStyle.italic,
                              fontSize: AppTypography.caption,
                              color: AppColors.gold,
                              letterSpacing: 3.2,
                            ),
                          ),
                        ),
                      ),
                    // 小米幣 chip
                    GestureDetector(
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const ShopScreen(),
                        ),
                      ),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(6, 4, 10, 4),
                        decoration: BoxDecoration(
                          color: AppColors.gold.withValues(alpha: 0.18),
                          border: Border.all(
                            color: AppColors.gold.withValues(alpha: 0.5),
                          ),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            MilletCoinIcon(size: seniorMode ? 24 : 18),
                            const SizedBox(width: 4),
                            AnimatedCount(
                              value: millet,
                              style: AppTypography.serif(
                                fontSize: AppTypography.size(
                                  AppTypography.body,
                                  seniorMode: seniorMode,
                                ),
                                fontWeight: FontWeight.w700,
                                color: AppColors.gold,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 6),

                // 「本週簽到 N/7 天」
                RichText(
                  text: TextSpan(
                    style: AppTypography.serif(
                      fontSize: AppTypography.size(
                        AppTypography.headline,
                        seniorMode: seniorMode,
                      ),
                      fontWeight: FontWeight.w600,
                      color: AppColors.creamLight,
                      height: 1.3,
                    ),
                    children: [
                      TextSpan(text: context.modeText('本週簽到 ', kids: '這星期打卡 ')),
                      TextSpan(
                        text: '$weeklyCheckinCount',
                        style: const TextStyle(color: AppColors.gold),
                      ),
                      const TextSpan(text: '/7 天'),
                    ],
                  ),
                ),

                const SizedBox(height: 10),

                // 七格進度條：亮起的格數 = 本週已簽到天數（非星期幾）
                Row(
                  children: List.generate(
                    7,
                    (i) => Expanded(
                      child: AnimatedContainer(
                        duration: AppMotion.normal(context),
                        curve: AppMotion.curve,
                        height: 6,
                        margin: EdgeInsets.only(right: i < 6 ? 4 : 0),
                        decoration: BoxDecoration(
                          color: i < weeklyCheckinCount
                              ? AppColors.gold
                              : Colors.white.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ),
                ),

                // 說明文字：精簡模式省略週全勤獎勵細節，只留簽到主流程。
                if (!seniorMode) ...[
                  const SizedBox(height: 8),
                  Opacity(
                    opacity: 0.85,
                    child: Text(
                      weeklyBonusEarned
                          ? context.modeText(
                              '本週已集滿 7 天 · 已獲得 +50 小米幣',
                              kids: '這星期 7 天都打卡了！拿到 +50 小米幣',
                            )
                          : context.modeText(
                              '再簽到 ${7 - weeklyCheckinCount} 天，本週集滿再得 +50 小米幣',
                              kids:
                                  '再打卡 ${7 - weeklyCheckinCount} 天，就能多拿 +50 小米幣',
                            ),
                      style: AppTypography.sans(
                        fontSize: AppTypography.caption,
                        color: AppColors.creamLight,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ],

                const SizedBox(height: 14),

                // 每日簽到：精簡模式字大，說明與按鈕改上下排列避免折行。
                if (seniorMode) ...[
                  _buildCheckinText(context),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: _buildCheckinButton(context),
                  ),
                ] else
                  Row(
                    children: [
                      Expanded(child: _buildCheckinText(context)),
                      const SizedBox(width: 8),
                      _buildCheckinButton(context),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCheckinText(BuildContext context) {
    return Text(
      checkinStreak > 0
          ? context.modeText(
              '每日簽到 +50 · 已連續 $checkinStreak 天',
              kids: '每天打卡 +50，已經連續 $checkinStreak 天了',
            )
          : context.modeText('每日簽到 +50 小米幣', kids: '每天打卡拿 +50 小米幣'),
      style: AppTypography.sans(
        fontSize: AppTypography.size(
          AppTypography.caption,
          seniorMode: seniorMode,
        ),
        color: AppColors.creamLight.withValues(alpha: 0.85),
        letterSpacing: 0.5,
      ),
    );
  }

  Widget _buildCheckinButton(BuildContext context) {
    return GestureDetector(
      onTap: checkedInToday ? null : onCheckin,
      child: Container(
        constraints: BoxConstraints(minHeight: seniorMode ? 48 : 0),
        alignment: seniorMode ? Alignment.center : null,
        padding: EdgeInsets.symmetric(
          horizontal: seniorMode ? 18 : 14,
          vertical: 8,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(seniorMode ? 24 : 16),
          border: Border.all(
            color: checkedInToday
                ? AppColors.gold.withValues(alpha: 0.4)
                : AppColors.gold,
          ),
        ),
        child: Text(
          checkedInToday
              ? context.modeText('已簽到', kids: '今天打卡了')
              : context.modeText('立即簽到', kids: '打卡'),
          style: AppTypography.serif(
            fontSize: AppTypography.size(
              AppTypography.caption,
              seniorMode: seniorMode,
            ),
            fontWeight: FontWeight.w600,
            color: checkedInToday
                ? AppColors.gold.withValues(alpha: 0.4)
                : AppColors.gold,
            letterSpacing: 1,
          ),
        ),
      ),
    );
  }
}
