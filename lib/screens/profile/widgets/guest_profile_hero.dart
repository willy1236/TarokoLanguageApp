// 訪客的個人頁頂部：沒有個人資料可顯示，改放登入入口。

import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_typography.dart';
import '../../../shared/widgets/guest_gate.dart';
import '../../../shared/widgets/truku_painters.dart';

class GuestProfileHero extends StatelessWidget {
  final bool seniorMode;

  /// 合併分頁的膠囊切換，放在深色底的最上方。
  final Widget? topToggle;

  const GuestProfileHero({super.key, required this.seniorMode, this.topToggle});

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.midnight,
      child: Stack(
        children: [
          const Positioned.fill(
            child: Opacity(
              opacity: 0.15,
              child: CustomPaint(
                painter: TrukuWeavePainter(
                  color: AppColors.gold,
                  opacity: 1.0,
                  scale: 0.8,
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              MediaQuery.paddingOf(context).top + 12,
              20,
              28,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ?topToggle,
                const SizedBox(height: 20),
                Text(
                  '訪客',
                  style: AppTypography.headlineStyle(
                    seniorMode: seniorMode,
                    color: AppColors.creamLight,
                  ),
                ),
                const SizedBox(height: 16),
                const GuestLoginButton(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
