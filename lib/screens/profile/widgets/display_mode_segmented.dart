import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_typography.dart';
import '../../../services/display_mode_controller.dart';
import '../../../shared/widgets/pressable.dart';

/// 個人頁的顯示模式分段切換：三格等寬放在 creamDeep 底槽裡，選中那格浮起成 creamLight。
class DisplayModeSegmented extends StatelessWidget {
  final DisplayMode value;
  final ValueChanged<DisplayMode> onChanged;
  final bool seniorMode;

  const DisplayModeSegmented({
    super.key,
    required this.value,
    required this.onChanged,
    this.seniorMode = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.creamDeep,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          for (final mode in DisplayMode.values)
            Expanded(
              child: Pressable(
                selected: mode == value,
                onTap: () => onChanged(mode),
                child: _Segment(
                  mode: mode,
                  selected: mode == value,
                  seniorMode: seniorMode,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  final DisplayMode mode;
  final bool selected;
  final bool seniorMode;

  const _Segment({
    required this.mode,
    required this.selected,
    required this.seniorMode,
  });

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.primary : AppColors.inkMuted;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      constraints: BoxConstraints(minHeight: seniorMode ? 48 : 40),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: selected ? AppColors.creamLight : Colors.transparent,
        borderRadius: BorderRadius.circular(11),
        boxShadow: selected
            ? [
                BoxShadow(
                  color: AppColors.ink.withValues(alpha: 0.12),
                  blurRadius: 4,
                  offset: const Offset(0, 1),
                ),
              ]
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(mode.icon, size: seniorMode ? 22 : 18, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              mode.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style:
                  AppTypography.captionStyle(
                    seniorMode: seniorMode,
                    color: color,
                  ).copyWith(
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
