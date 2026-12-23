// 影片的授權到期日：點選從日曆挑日期，可清除成沒有期限。當天仍可播，隔天凌晨後端自動下架。

import 'package:flutter/material.dart';

import '../../../core/constants/picker_themes.dart';
import '../../../core/utils/date_format.dart';
import '../../../shared/utils/birth_date.dart';
import '../../../shared/widgets/pick_field.dart';

/// 可選到幾年後。
const _maxYears = 50;

class AdminLicenseUntilField extends StatelessWidget {
  /// null＝沒有期限。
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  final bool seniorMode;

  const AdminLicenseUntilField({
    super.key,
    required this.value,
    required this.onChanged,
    this.seniorMode = false,
  });

  Future<void> _pick(BuildContext context) async {
    final today = taiwanToday();
    final current = value;
    // 已過期的日期不在可選範圍，日曆停在今天。
    final picked = await showDatePicker(
      context: context,
      initialDate: current == null || current.isBefore(today) ? today : current,
      firstDate: today,
      lastDate: DateTime(today.year + _maxYears, 12, 31),
      helpText: '授權到期日',
      builder: PickerThemes.builder,
    );
    if (picked != null) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final date = value;
    return PickField(
      icon: Icons.event_outlined,
      label: '授權到期日',
      value: date == null ? null : formatDate(date),
      placeholder: '沒有期限',
      clearTooltip: '清除授權到期日',
      onTap: () => _pick(context),
      onClear: () => onChanged(null),
      seniorMode: seniorMode,
    );
  }
}
