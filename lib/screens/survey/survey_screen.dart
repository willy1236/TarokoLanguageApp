// 使用者回饋問卷。題目全部來自 survey_questions.dart，這裡只管呈現與送出。

import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../core/constants/app_radius.dart';
import '../../core/constants/app_spacing.dart';
import '../../core/constants/app_typography.dart';
import '../../services/display_mode_controller.dart';
import '../../services/survey_service.dart';
import '../../shared/utils/utf16_length_limit.dart';
import '../../shared/widgets/app_back_button.dart';
import '../../shared/widgets/app_toast.dart';
import '../../shared/widgets/confirm_dialog.dart';
import 'survey_questions.dart';

const _commentMaxLength = 2000;

enum _Phase { loading, form, thanks, alreadyDone }

class SurveyScreen extends StatefulWidget {
  const SurveyScreen({super.key});

  @override
  State<SurveyScreen> createState() => _SurveyScreenState();
}

class _SurveyScreenState extends State<SurveyScreen> {
  final _answers = <String, int>{};
  final _background = <String, String>{};
  final _comment = TextEditingController();
  _Phase _phase = _Phase.loading;
  bool _sending = false;

  static final _requiredCount =
      surveyLikertSections.fold(0, (n, s) => n + s.items.length) +
      surveyBackground.length;

  int get _missing => _requiredCount - _answers.length - _background.length;

  bool get _dirty =>
      _phase == _Phase.form &&
      (_answers.isNotEmpty ||
          _background.isNotEmpty ||
          _comment.text.trim().isNotEmpty);

  @override
  void initState() {
    super.initState();
    _comment.addListener(_onCommentChanged);
    SurveyService.hasSubmitted().then((done) {
      if (!mounted) return;
      setState(() => _phase = done ? _Phase.alreadyDone : _Phase.form);
    });
  }

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  // PopScope 的 canPop 看有沒有填東西，打字時也要跟著更新。
  void _onCommentChanged() => setState(() {});

  Future<void> _confirmLeave() async {
    final leave = await showConfirmDialog(
      context,
      message: '問卷還沒送出，離開後填過的內容不會保留。',
      confirmText: '離開',
      cancelText: '繼續填寫',
    );
    if (leave && mounted) Navigator.of(context).pop();
  }

  Future<void> _submit() async {
    if (_sending || _missing > 0) return;
    if (!withinUtf16Limit(context, _comment.text, _commentMaxLength)) return;
    FocusScope.of(context).unfocus();
    setState(() => _sending = true);
    try {
      final result = await SurveyService.submit(
        answers: Map.of(_answers),
        background: Map.of(_background),
        comment: _comment.text,
      );
      if (!mounted) return;
      setState(() {
        _phase = result == SurveySubmitResult.success
            ? _Phase.thanks
            : _Phase.alreadyDone;
      });
    } catch (e) {
      debugPrint('SurveyScreen 送出失敗：$e');
      if (!mounted) return;
      showAppToast(context, '送出失敗，請檢查網路後再試一次');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: displayModeController,
      builder: (context, _) {
        final senior = displayModeController.isSenior;
        return PopScope(
          canPop: !_dirty,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _confirmLeave();
          },
          child: Scaffold(
            backgroundColor: AppColors.creamLight,
            appBar: AppBar(
              backgroundColor: AppColors.creamLight,
              surfaceTintColor: Colors.transparent,
              leading: const AppBackButton(),
              title: Text(
                '使用者回饋問卷',
                style: AppTypography.titleStyle(
                  seniorMode: senior,
                  color: AppColors.ink,
                ),
              ),
            ),
            body: SafeArea(
              top: false,
              child: switch (_phase) {
                _Phase.loading => const SizedBox.shrink(),
                _Phase.form => _buildForm(senior),
                _Phase.thanks => _buildMessage(senior, '謝謝你的回饋！'),
                _Phase.alreadyDone => _buildMessage(senior, '你已經填過了，謝謝你！'),
              },
            ),
          ),
        );
      },
    );
  }

  Widget _buildMessage(bool senior, String text) => Center(
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.check_circle_outline,
            size: senior ? 64 : 48,
            color: AppColors.primary,
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            text,
            textAlign: TextAlign.center,
            style: AppTypography.bodyLargeStyle(
              seniorMode: senior,
              color: AppColors.ink,
            ),
          ),
        ],
      ),
    ),
  );

  // 用 SingleChildScrollView 而非 ListView：只有二十幾題，全部建好捲動時
  // 輸入框內容與焦點不會因離開畫面被回收。
  Widget _buildForm(bool senior) {
    final body = AppTypography.bodyLargeStyle(
      seniorMode: senior,
      color: AppColors.ink,
    );
    final hint = AppTypography.captionStyle(
      seniorMode: senior,
      color: AppColors.inkMuted,
    );
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(top: AppSpacing.lg, bottom: AppSpacing.sm),
      child: Text(
        text,
        style: AppTypography.subtitleStyle(
          seniorMode: senior,
          color: AppColors.primary,
        ),
      ),
    );

    var number = 0;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            surveyIntro,
            style: AppTypography.bodyStyle(
              seniorMode: senior,
              color: AppColors.inkSoft,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            '$surveyScaleMin＝$surveyScaleMinLabel，'
            '$surveyScaleMax＝$surveyScaleMaxLabel',
            style: hint,
          ),
          for (final section in surveyLikertSections) ...[
            heading(section.title),
            for (final item in section.items)
              _question(
                '${++number}. ${item.text}',
                body,
                Column(
                  children: [
                    Row(
                      children: [
                        for (var v = surveyScaleMin; v <= surveyScaleMax; v++)
                          Expanded(child: _likertButton(item.id, v, senior)),
                      ],
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(surveyScaleMinLabel, style: hint),
                        Text(surveyScaleMaxLabel, style: hint),
                      ],
                    ),
                  ],
                ),
              ),
          ],
          heading('背景資料'),
          for (final item in surveyBackground)
            _question(
              item.text,
              body,
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  for (final option in item.options)
                    ChoiceChip(
                      key: ValueKey('survey_${item.id}_${option.code}'),
                      label: Text(option.label),
                      labelStyle: AppTypography.bodyStyle(
                        seniorMode: senior,
                        color: _background[item.id] == option.code
                            ? AppColors.creamLight
                            : AppColors.ink,
                      ),
                      selectedColor: AppColors.primary,
                      backgroundColor: AppColors.cream,
                      showCheckmark: false,
                      selected: _background[item.id] == option.code,
                      onSelected: _sending
                          ? null
                          : (_) => setState(
                              () => _background[item.id] = option.code,
                            ),
                    ),
                ],
              ),
            ),
          heading('其他意見或建議（選填）'),
          TextField(
            key: const ValueKey('survey_comment'),
            controller: _comment,
            enabled: !_sending,
            minLines: 3,
            maxLines: 8,
            style: body,
            inputFormatters: const [
              Utf16LengthLimitingTextInputFormatter(_commentMaxLength),
            ],
            buildCounter: utf16CounterBuilder(_comment, _commentMaxLength),
            decoration: const InputDecoration(border: OutlineInputBorder()),
          ),
          const SizedBox(height: AppSpacing.lg),
          if (_missing > 0)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Text(
                '還有 $_missing 題未填',
                textAlign: TextAlign.center,
                style: hint,
              ),
            ),
          FilledButton(
            key: const ValueKey('survey_submit'),
            onPressed: _missing > 0 || _sending ? null : _submit,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.creamLight,
              minimumSize: Size.fromHeight(senior ? 56 : 48),
            ),
            child: Text(_sending ? '送出中…' : '送出'),
          ),
        ],
      ),
    );
  }

  Widget _question(String text, TextStyle style, Widget input) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.lg),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(text, style: style),
        const SizedBox(height: AppSpacing.sm),
        input,
      ],
    ),
  );

  Widget _likertButton(String id, int value, bool senior) {
    final selected = _answers[id] == value;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: Semantics(
        button: true,
        selected: selected,
        inMutuallyExclusiveGroup: true,
        child: Material(
          color: selected ? AppColors.primary : AppColors.cream,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
            side: BorderSide(
              color: selected ? AppColors.primary : AppColors.mist,
            ),
          ),
          child: InkWell(
            key: ValueKey('survey_${id}_$value'),
            borderRadius: BorderRadius.circular(AppRadius.md),
            onTap: _sending ? null : () => setState(() => _answers[id] = value),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: senior ? 56 : 48),
              child: Center(
                child: Text(
                  '$value',
                  style: AppTypography.bodyLargeStyle(
                    seniorMode: senior,
                    color: selected ? AppColors.creamLight : AppColors.ink,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
