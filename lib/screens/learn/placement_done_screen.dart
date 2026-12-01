// 分級測驗已做過時的畫面（單字/聽力共用）。每個帳號只能做一次，後端不保留可重看的
// 逐題結果，所以這裡只顯示已完成與目前的建議等級。
//
// 兩種進入方式：學習頁已知做過就直接推這頁；或測驗頁開始時後端回 ALREADY_PLACED
// （學習頁資料過時），由 QuizFlowView 的 errorBuilder 換成 [PlacementDoneView]。
// 內容不多，不套結果頁的酒紅頂部（下方會大片留白），改成整頁置中＋按鈕貼底。

import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../core/constants/app_typography.dart';
import '../../models/user_model.dart';
import '../../services/display_mode_controller.dart';
import '../../services/user_service.dart';
import '../../shared/widgets/app_back_button.dart';

class PlacementDoneScreen extends StatelessWidget {
  final String title; // '單字分級測驗' | '聽力分級測驗'
  final String? suggestedLevel;
  final String? Function(UserModel user) levelOf;

  const PlacementDoneScreen({
    super.key,
    required this.title,
    required this.levelOf,
    this.suggestedLevel,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.creamLight,
      body: SafeArea(
        bottom: false,
        child: PlacementDoneView(
          title: title,
          levelOf: levelOf,
          suggestedLevel: suggestedLevel,
        ),
      ),
    );
  }
}

/// 不含 Scaffold 的本體，讓測驗頁的錯誤狀態也能直接嵌入。
class PlacementDoneView extends StatefulWidget {
  final String title;

  /// 已知的建議等級；null 時向後端重抓 /me，再用 [levelOf] 取出對應欄位。
  final String? suggestedLevel;
  final String? Function(UserModel user) levelOf;

  const PlacementDoneView({
    super.key,
    required this.title,
    required this.levelOf,
    this.suggestedLevel,
  });

  static const backLabel = '返回';

  @override
  State<PlacementDoneView> createState() => _PlacementDoneViewState();
}

class _PlacementDoneViewState extends State<PlacementDoneView> {
  String? _level;

  @override
  void initState() {
    super.initState();
    _level = widget.suggestedLevel;
    if (_level == null) _loadLevel();
  }

  Future<void> _loadLevel() async {
    try {
      final user = await UserService.fetchMe(forceRefresh: true);
      if (!mounted) return;
      setState(() => _level = widget.levelOf(user));
    } catch (_) {
      // 抓不到就不顯示等級，仍可返回。
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: displayModeController,
      builder: (context, _) {
        final seniorMode = displayModeController.isSenior;
        // 內容不多，整頁置中、按鈕貼底；字放大或螢幕矮時可捲動。
        return CustomScrollView(
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                      child: AppBackButton(
                        onPressed: () => Navigator.of(context).maybePop(),
                      ),
                    ),
                  ),
                  const Spacer(),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: _buildContent(context, seniorMode),
                  ),
                  const Spacer(),
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      20,
                      24,
                      20,
                      20 + MediaQuery.paddingOf(context).bottom,
                    ),
                    child: _buildButton(context, seniorMode),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildContent(BuildContext context, bool seniorMode) {
    final level = _level;
    final badgeSize = seniorMode ? 88.0 : 76.0;
    return Column(
      children: [
        Container(
          width: badgeSize,
          height: badgeSize,
          decoration: const BoxDecoration(
            color: AppColors.primary,
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.check_rounded,
            size: badgeSize * 0.55,
            color: AppColors.creamLight,
          ),
        ),
        const SizedBox(height: 20),
        Text(
          widget.title,
          textAlign: TextAlign.center,
          style: AppTypography.latin(
            fontSize: AppTypography.size(
              AppTypography.caption,
              seniorMode: seniorMode,
            ),
            fontStyle: FontStyle.italic,
            color: AppColors.primary,
            letterSpacing: 2.0,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          context.modeText('已完成', kids: '完成了！'),
          textAlign: TextAlign.center,
          style: AppTypography.serif(
            fontSize: AppTypography.display36,
            fontWeight: FontWeight.w700,
            color: AppColors.ink,
          ),
        ),
        if (level != null && level.isNotEmpty) ...[
          const SizedBox(height: 24),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
            decoration: BoxDecoration(
              color: AppColors.cream,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                Text(
                  context.modeText('建議起始等級', kids: '建議你從這關開始'),
                  style: AppTypography.bodyStyle(
                    seniorMode: seniorMode,
                    color: AppColors.inkMuted,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  level,
                  style: AppTypography.serif(
                    fontSize: AppTypography.size(
                      AppTypography.headline,
                      seniorMode: seniorMode,
                    ),
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary,
                    letterSpacing: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        Text(
          context.modeText(
            '分級測驗每個帳號只做一次。建議等級只是參考，你隨時可以手動選擇其他等級開始測驗。',
            kids: '這個挑戰只能玩一次。你也可以自己選別的關卡來玩。',
          ),
          textAlign: TextAlign.center,
          style: AppTypography.bodyStyle(
            seniorMode: seniorMode,
            color: AppColors.inkMuted,
          ),
        ),
      ],
    );
  }

  Widget _buildButton(BuildContext context, bool seniorMode) {
    return FilledButton(
      onPressed: () => Navigator.of(context).maybePop(),
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.creamLight,
        minimumSize: Size.fromHeight(seniorMode ? 56 : 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      child: Text(
        PlacementDoneView.backLabel,
        style: AppTypography.titleStyle(
          seniorMode: seniorMode,
          color: AppColors.creamLight,
        ),
      ),
    );
  }
}
