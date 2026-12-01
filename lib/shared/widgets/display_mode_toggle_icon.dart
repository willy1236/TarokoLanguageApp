// 首頁的顯示模式切換 icon：點開三選一面板，圖示依目前模式換樣式。
import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../core/constants/app_typography.dart';
import '../../services/display_mode_controller.dart';
import 'pressable.dart';

const _label = '切換顯示模式';

IconData _iconOf(DisplayMode mode) => switch (mode) {
  DisplayMode.standard => Icons.grid_view_rounded,
  DisplayMode.senior => Icons.accessibility_new_rounded,
  DisplayMode.kids => Icons.child_care_rounded,
};

class DisplayModeToggleIcon extends StatelessWidget {
  const DisplayModeToggleIcon({super.key});

  Future<void> _openSheet(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final picked = await showModalBottomSheet<DisplayMode>(
      context: context,
      builder: (_) => const _DisplayModeSheet(),
    );
    if (picked == null) return;
    await displayModeController.setMode(picked);
    messenger.showSnackBar(
      SnackBar(
        content: Text('已切換為${picked.label}模式'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: displayModeController,
    builder: (context, _) {
      final mode = displayModeController.mode;
      final highlighted = mode != DisplayMode.standard;
      return Tooltip(
        message: _label,
        child: Pressable(
          semanticLabel: _label,
          behavior: HitTestBehavior.opaque,
          onTap: () => _openSheet(context),
          child: Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: highlighted
                  ? AppColors.gold.withValues(alpha: 0.25)
                  : AppColors.fog.withValues(alpha: 0.15),
            ),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 280),
              transitionBuilder: (child, animation) => ScaleTransition(
                scale: animation,
                child: FadeTransition(opacity: animation, child: child),
              ),
              child: Icon(
                _iconOf(mode),
                key: ValueKey(mode),
                size: 22,
                color: highlighted ? AppColors.gold : AppColors.inkMuted,
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _DisplayModeSheet extends StatelessWidget {
  const _DisplayModeSheet();

  @override
  Widget build(BuildContext context) {
    final current = displayModeController.mode;
    final senior = displayModeController.isSenior;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final mode in DisplayMode.values)
              Pressable(
                selected: mode == current,
                onTap: () => Navigator.of(context).pop(mode),
                child: Container(
                  constraints: BoxConstraints(minHeight: senior ? 64 : 52),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Row(
                    children: [
                      Icon(
                        _iconOf(mode),
                        size: senior ? 28 : 24,
                        color: mode == current
                            ? AppColors.primary
                            : AppColors.inkMuted,
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Text(
                          mode.label,
                          style: AppTypography.bodyLargeStyle(
                            seniorMode: senior,
                            color: AppColors.ink,
                          ),
                        ),
                      ),
                      if (mode == current)
                        Icon(
                          Icons.check_rounded,
                          size: senior ? 28 : 24,
                          color: AppColors.primary,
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
}
