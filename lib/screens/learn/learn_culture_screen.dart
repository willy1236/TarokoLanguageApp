import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../services/display_mode_controller.dart';
import '../../shared/widgets/pill_segmented_toggle.dart';
import '../../shared/widgets/swipe_segment_switcher.dart';
import '../../shared/widgets/truku_painters.dart';
import '../culture/culture_screen.dart';
import 'learn_screen.dart';
import '../../shared/widgets/status_bar_scope.dart';

/// 「學習」「影音」「文章」合併分頁：底部導航列只佔一格，內部用膠囊三格切換。
/// 影音/文章原本是文化頁內的第二層 tab，實機回報要點兩次才到文章，故把那一層
/// 併進這裡的膠囊，讓三塊內容都是一次點擊可達。
///
/// 膠囊固定在頂部、不跟內容捲動：原本各分頁把膠囊放在高度不同的 hero 下方，
/// 切換時膠囊會上下跳，組員回報看了不舒服。
class LearnCultureScreen extends StatefulWidget {
  final int initialTabIndex; // 0=學習, 1=影音, 2=文章

  /// 使用者再次點擊底部「學習影音」時觸發，由目前分頁捲回頂部並重新整理。
  final Listenable? reselectSignal;

  /// 本分頁是否為底部導航目前選中的那格。
  final bool active;

  const LearnCultureScreen({
    super.key,
    this.initialTabIndex = 0,
    this.reselectSignal,
    this.active = true,
  });

  @override
  State<LearnCultureScreen> createState() => _LearnCultureScreenState();
}

class _LearnCultureScreenState extends State<LearnCultureScreen> {
  late int _tabIndex = widget.initialTabIndex;
  final _headerKey = GlobalKey();
  double _headerHeight = 0;

  // 左右滑動進度只給膠囊預移色塊用，不經 setState，免得每一幀重建整頁內容。
  final _dragProgress = ValueNotifier<double>(0);

  @override
  void dispose() {
    _dragProgress.dispose();
    super.dispose();
  }

  void _select(int index) => setState(() => _tabIndex = index);

  // 頂部高度隨狀態列、精簡模式字級而變，量出實際高度讓學習頭卡的織紋接得上。
  void _measureHeader() {
    final height = _headerKey.currentContext?.size?.height;
    if (height != null && height != _headerHeight && mounted) {
      setState(() => _headerHeight = height);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLearn = _tabIndex == 0;
    WidgetsBinding.instance.addPostFrameCallback((_) => _measureHeader());
    return StatusBarScope.onDark(
      child: Scaffold(
        backgroundColor: isLearn ? AppColors.primary : AppColors.midnight,
        body: Column(
          children: [
            _buildHeader(context, isLearn),
            Expanded(
              child: SwipeSegmentSwitcher(
                index: _tabIndex,
                count: 3,
                onChanged: _select,
                onDragProgress: (p) => _dragProgress.value = p,
                // 影音(1)與文章(2)同屬 CultureScreen，只是把子分頁索引往下傳。
                child: IndexedStack(
                  index: isLearn ? 0 : 1,
                  sizing: StackFit.expand,
                  children: [
                    LearnScreen(
                      reselectSignal: isLearn ? widget.reselectSignal : null,
                      weaveOffsetY: _headerHeight,
                    ),
                    CultureScreen(
                      cultureTabIndex: isLearn ? 0 : _tabIndex - 1,
                      reselectSignal: isLearn ? null : widget.reselectSignal,
                      active: widget.active && !isLearn,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // 底色跟著分頁走（學習紅、文化深色），膠囊本身的位置與大小三頁完全一致。
  // 學習分頁的織紋從螢幕頂端起算，下方頭卡以本區高度為位移接續，兩塊接成一片。
  Widget _buildHeader(BuildContext context, bool isLearn) {
    return AnimatedContainer(
      key: _headerKey,
      duration: const Duration(milliseconds: 200),
      clipBehavior: Clip.hardEdge,
      decoration: BoxDecoration(
        color: isLearn ? AppColors.primary : AppColors.midnight,
      ),
      child: Stack(
        children: [
          if (isLearn)
            Positioned.fill(
              child: Opacity(
                opacity: 0.2,
                child: CustomPaint(
                  painter: TrukuWeavePainter(
                    color: AppColors.gold,
                    opacity: 1.0,
                    scale: 0.7,
                  ),
                ),
              ),
            ),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
              child: ValueListenableBuilder<double>(
                valueListenable: _dragProgress,
                builder: (context, dragProgress, _) => PillSegmentedToggle(
                  index: _tabIndex,
                  onChanged: _select,
                  dragProgress: dragProgress,
                  backgroundColor: Colors.black.withValues(alpha: 0.2),
                  selectedColor: AppColors.gold,
                  selectedTextColor: AppColors.ink,
                  unselectedTextColor: AppColors.creamLight,
                  items: [
                    const PillSegmentedItem(label: '學習', subtitle: 'SLHAYAN'),
                    PillSegmentedItem(
                      label: context.modeText('影音', kids: '影片'),
                      subtitle: 'LNGLUNGAN',
                    ),
                    PillSegmentedItem(
                      label: context.modeText('文章', kids: '故事'),
                      subtitle: 'PATAS KARI',
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
