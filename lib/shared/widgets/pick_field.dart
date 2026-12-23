// 點一下另開選單挑值的選填欄位（相關部落、授權到期日）：左邊圖示與名稱，右邊目前的值；
// 有值時可清除。

import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../core/constants/app_typography.dart';

class PickField extends StatelessWidget {
  static const double radius = 12;
  static const Color borderColor = AppColors.creamDeep;

  final IconData icon;
  final String label;

  /// null＝沒選，顯示 [placeholder]。
  final String? value;
  final String placeholder;
  final String clearTooltip;
  final VoidCallback onTap;
  final VoidCallback onClear;
  final bool seniorMode;

  const PickField({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.placeholder,
    required this.clearTooltip,
    required this.onTap,
    required this.onClear,
    this.seniorMode = false,
  });

  @override
  Widget build(BuildContext context) {
    final selected = value;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(radius),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: 14,
          vertical: seniorMode ? 14 : 10,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: borderColor),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: seniorMode ? 22 : 18,
              color: selected != null ? AppColors.primary : AppColors.inkMuted,
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: AppTypography.serif(
                fontSize: AppTypography.size(
                  AppTypography.body,
                  seniorMode: seniorMode,
                ),
                color: AppColors.ink,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                selected ?? placeholder,
                textAlign: TextAlign.end,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.serif(
                  fontSize: AppTypography.size(
                    AppTypography.caption,
                    seniorMode: seniorMode,
                  ),
                  fontWeight: selected != null
                      ? FontWeight.w600
                      : FontWeight.w400,
                  color: selected != null
                      ? AppColors.primary
                      : AppColors.inkMuted,
                ),
              ),
            ),
            if (selected != null)
              IconButton(
                tooltip: clearTooltip,
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  Icons.close,
                  size: seniorMode ? 22 : 16,
                  color: AppColors.inkMuted,
                ),
                onPressed: onClear,
              )
            else
              const Icon(Icons.chevron_right, color: AppColors.inkMuted),
          ],
        ),
      ),
    );
  }
}
