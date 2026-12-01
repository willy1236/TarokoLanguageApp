// 首次登入完善個人資料（issue #43）。
// 登入後端回傳 profile_completed=false 時導向此畫面，填妥必填欄位並呼叫
// POST /api/me/complete-profile 後才能進入首頁。

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../core/network/api_client.dart';
import '../../models/tribe_model.dart';
import '../../models/user_model.dart';
import '../../services/display_mode_controller.dart';
import '../../services/user_service.dart';
import '../../shared/utils/utf16_length_limit.dart';
import '../../shared/widgets/birth_date_field.dart';
import '../../shared/widgets/pressable.dart';
import '../../shared/widgets/truku_painters.dart';
import '../../shared/widgets/tribe_picker_sheet.dart';
import '../../core/constants/app_typography.dart';
import '../../shared/widgets/status_bar_scope.dart';

// 目前僅太魯閣族一個族群，勾選「是否原住民」時固定送這個族群，見
// profile_screen.dart 的 _defaultEthnicGroup 同款規則。
const String _defaultEthnicGroup = '太魯閣族';

String? _firebaseDisplayName() =>
    FirebaseAuth.instance.currentUser?.displayName;

class CompleteProfileScreen extends StatefulWidget {
  /// 預填姓名的來源，預設讀 Google 帳號名稱；widget test 沒有 Firebase，換成假的。
  final String? Function() readGoogleName;

  const CompleteProfileScreen({
    super.key,
    this.readGoogleName = _firebaseDisplayName,
  });

  @override
  State<CompleteProfileScreen> createState() => _CompleteProfileScreenState();
}

class _CompleteProfileScreenState extends State<CompleteProfileScreen> {
  final _displayNameController = TextEditingController();
  final _videoNicknameController = TextEditingController();
  final _tribalNameController = TextEditingController();
  bool _isIndigenous = false;
  Tribe? _tribe;
  DateTime? _birthDate;
  bool _submitting = false;
  // 生日確認框開著：同一幀連點完成時擋住第二次，不疊兩個確認框、不送兩次。
  // 只當守衛用，不必重建畫面（確認框的遮罩已蓋住完成鈕）。
  bool _confirming = false;
  // 後端 INVALID_NICKNAME 的說明，顯示在公開暱稱欄位下方，一改字就清掉。
  String? _nicknameError;

  @override
  void initState() {
    super.initState();
    // 預填 Google 帳號名稱，讓使用者可直接確認或修改，不用從空白開始打。
    final googleName = widget.readGoogleName();
    if (googleName != null && googleName.isNotEmpty) {
      _displayNameController.text = googleName;
    }
  }

  @override
  void dispose() {
    _displayNameController.dispose();
    _videoNicknameController.dispose();
    _tribalNameController.dispose();
    super.dispose();
  }

  Future<void> _pickTribe() async {
    final tribe = await showModalBottomSheet<Tribe>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => const TribePickerSheet(
        ethnicGroup: _defaultEthnicGroup,
        allowClear: false,
      ),
    );
    if (tribe == null) return;
    setState(() => _tribe = tribe);
  }

  Future<void> _submit() async {
    if (_submitting || _confirming) return;
    final displayName = _displayNameController.text.trim();
    if (displayName.isEmpty) {
      _showError('請輸入中文姓名');
      return;
    }
    final videoNickname = _videoNicknameController.text.trim();
    if (videoNickname.isEmpty) {
      _showError('請輸入公開暱稱');
      return;
    }
    final tribalName = _tribalNameController.text.trim();
    if (!withinUtf16Limit(
          context,
          displayName,
          ProfileFieldLimits.displayName,
          label: '中文姓名',
        ) ||
        !withinUtf16Limit(
          context,
          videoNickname,
          ProfileFieldLimits.videoNickname,
          label: '公開暱稱',
        ) ||
        !withinUtf16Limit(
          context,
          tribalName,
          ProfileFieldLimits.tribalName,
          label: '族語名字',
        )) {
      return;
    }
    if (_isIndigenous && _tribe == null) {
      _showError('請選擇部落');
      return;
    }
    final birthDate = _birthDate;
    if (birthDate == null) {
      _showError('請選擇出生日期');
      return;
    }
    _confirming = true;
    final bool confirmed;
    try {
      confirmed = await confirmBirthDate(context, birthDate);
    } finally {
      _confirming = false;
    }
    if (!confirmed || !mounted) return;
    setState(() => _submitting = true);
    try {
      await UserService.completeProfile(
        displayName: displayName,
        isIndigenous: _isIndigenous,
        videoNickname: videoNickname,
        birthDate: birthDate,
        ethnicGroup: _isIndigenous ? _defaultEthnicGroup : null,
        tribeId: _isIndigenous ? _tribe?.id : null,
        tribalName: tribalName.isEmpty ? null : tribalName,
      );
      if (!mounted) return;
      Navigator.pushReplacementNamed(context, '/home');
    } on ApiException catch (e) {
      if (e.code == 'INVALID_NICKNAME') {
        if (mounted) setState(() => _nicknameError = e.message);
      } else {
        _showError(e.message);
      }
    } catch (e) {
      _showError('送出失敗，請稍後再試：$e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return StatusBarScope.onDark(
      child: Scaffold(
        resizeToAvoidBottomInset: true,
        body: Stack(
          children: [
            Positioned.fill(
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      AppColors.midnight,
                      AppColors.primaryDeep,
                      AppColors.primary,
                    ],
                    stops: [0.0, 0.55, 1.0],
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: CustomPaint(
                painter: TrukuWeavePainter(
                  color: AppColors.gold,
                  opacity: 0.12,
                ),
              ),
            ),
            SafeArea(
              child: ListenableBuilder(
                listenable: displayModeController,
                builder: (context, _) => LayoutBuilder(
                  builder: (context, constraints) {
                    final seniorMode = displayModeController.isSenior;
                    return SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(24, 32, 24, 32),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: constraints.maxHeight - 64, // 扣掉上下 padding
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              'MHUWAY SU · 歡迎加入',
                              style: AppTypography.latin(
                                fontStyle: FontStyle.italic,
                                fontSize: AppTypography.size(
                                  AppTypography.caption,
                                  seniorMode: seniorMode,
                                ),
                                color: AppColors.gold,
                                letterSpacing: 3.5,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '完善你的個人資料',
                              style: AppTypography.serif(
                                fontSize: AppTypography.size(
                                  AppTypography.title,
                                  seniorMode: seniorMode,
                                ),
                                fontWeight: FontWeight.w600,
                                color: AppColors.creamLight,
                                letterSpacing: 1.2,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '這些資料會用於配對語伴與活動報名資格判斷',
                              style: TextStyle(
                                fontSize: AppTypography.size(
                                  AppTypography.caption,
                                  seniorMode: seniorMode,
                                ),
                                color: AppColors.cream.withValues(alpha: 0.7),
                              ),
                            ),
                            const SizedBox(height: 24),
                            _buildTextField(
                              controller: _displayNameController,
                              labelTriku: 'HANGAN · 中文姓名',
                              hint: '請輸入姓名',
                              maxLength: ProfileFieldLimits.displayName,
                              seniorMode: seniorMode,
                            ),
                            const SizedBox(height: 16),
                            _buildTextField(
                              controller: _videoNicknameController,
                              labelTriku: 'NGALAN · 公開暱稱',
                              hint: '論壇、視訊、好友都會顯示這個名字',
                              maxLength: ProfileFieldLimits.videoNickname,
                              seniorMode: seniorMode,
                              errorText: _nicknameError,
                              onChanged: (_) {
                                if (_nicknameError != null) {
                                  setState(() => _nicknameError = null);
                                }
                              },
                            ),
                            const SizedBox(height: 16),
                            BirthDateField(
                              value: _birthDate,
                              onChanged: (d) => setState(() => _birthDate = d),
                              seniorMode: seniorMode,
                            ),
                            const SizedBox(height: 16),
                            _buildSwitchRow(seniorMode),
                            if (_isIndigenous) ...[
                              const SizedBox(height: 16),
                              _buildTribeRow(seniorMode),
                              const SizedBox(height: 16),
                              _buildTextField(
                                controller: _tribalNameController,
                                labelTriku: '族語名字（選填）',
                                hint: '例如 Apyang Imiq',
                                maxLength: ProfileFieldLimits.tribalName,
                                seniorMode: seniorMode,
                              ),
                            ],
                            const SizedBox(height: 16),
                            _buildDisplayModeRow(),
                            const SizedBox(height: 28),
                            SizedBox(
                              width: double.infinity,
                              height: seniorMode ? 60 : 52,
                              child: ElevatedButton(
                                onPressed: _submitting ? null : _submit,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.gold,
                                  foregroundColor: AppColors.ink,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  elevation: 0,
                                ),
                                child: _submitting
                                    ? const SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: AppColors.ink,
                                        ),
                                      )
                                    : Text(
                                        '完　成',
                                        style: AppTypography.serif(
                                          fontSize: AppTypography.size(
                                            AppTypography.bodyLarge,
                                            seniorMode: seniorMode,
                                          ),
                                          fontWeight: FontWeight.w600,
                                          letterSpacing: 4,
                                          color: AppColors.ink,
                                        ),
                                      ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String labelTriku,
    required String hint,
    required int maxLength,
    bool seniorMode = false,
    String? errorText,
    ValueChanged<String>? onChanged,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.creamLight.withValues(alpha: 0.08),
        border: Border.all(color: AppColors.cream.withValues(alpha: 0.18)),
        borderRadius: BorderRadius.circular(12),
      ),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            labelTriku,
            style: TextStyle(
              fontSize: AppTypography.size(
                AppTypography.caption,
                seniorMode: seniorMode,
              ),
              color: AppColors.cream.withValues(alpha: 0.65),
              letterSpacing: 2.5,
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: controller,
            onChanged: onChanged,
            inputFormatters: [Utf16LengthLimitingTextInputFormatter(maxLength)],
            buildCounter: utf16CounterBuilder(
              controller,
              maxLength,
              color: AppColors.cream.withValues(alpha: 0.5),
            ),
            style: TextStyle(
              fontSize: AppTypography.size(
                AppTypography.bodyLarge,
                seniorMode: seniorMode,
              ),
              color: AppColors.creamLight,
              letterSpacing: 0.8,
            ),
            decoration: InputDecoration(
              isDense: true,
              contentPadding: EdgeInsets.zero,
              border: InputBorder.none,
              errorText: errorText,
              errorMaxLines: 3,
              errorStyle: AppTypography.captionStyle(
                seniorMode: seniorMode,
                color: AppColors.rose,
              ),
              hintText: hint,
              hintStyle: TextStyle(
                color: AppColors.cream.withValues(alpha: 0.35),
                fontSize: AppTypography.size(
                  AppTypography.bodyLarge,
                  seniorMode: seniorMode,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSwitchRow(bool seniorMode) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.creamLight.withValues(alpha: 0.08),
        border: Border.all(color: AppColors.cream.withValues(alpha: 0.18)),
        borderRadius: BorderRadius.circular(12),
      ),
      padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '是否為原住民',
                  style: TextStyle(
                    fontSize: AppTypography.size(
                      AppTypography.body,
                      seniorMode: seniorMode,
                    ),
                    color: AppColors.creamLight,
                  ),
                ),
              ),
              Switch(
                value: _isIndigenous,
                activeThumbColor: AppColors.gold,
                inactiveThumbColor: AppColors.fog,
                inactiveTrackColor: AppColors.inkSoft,
                trackOutlineColor: const WidgetStatePropertyAll(AppColors.fog),
                onChanged: (v) => setState(() {
                  _isIndigenous = v;
                  if (!v) {
                    _tribe = null;
                    _tribalNameController.clear();
                  }
                }),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 2, bottom: 4),
            child: Text(
              '設定後無法自行更改，如需更正請聯繫管理員',
              style: TextStyle(
                fontSize: AppTypography.size(
                  AppTypography.caption,
                  seniorMode: seniorMode,
                ),
                color: AppColors.cream.withValues(alpha: 0.55),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDisplayModeRow() {
    final seniorMode = displayModeController.isSenior;
    final current = displayModeController.mode;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.creamLight.withValues(alpha: 0.08),
        border: Border.all(color: AppColors.cream.withValues(alpha: 0.18)),
        borderRadius: BorderRadius.circular(12),
      ),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '顯示模式',
            style: TextStyle(
              fontSize: AppTypography.size(
                AppTypography.body,
                seniorMode: seniorMode,
              ),
              color: AppColors.creamLight,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (final mode in DisplayMode.values) ...[
                if (mode != DisplayMode.values.first) const SizedBox(width: 8),
                Expanded(
                  child: Pressable(
                    selected: mode == current,
                    onTap: () => displayModeController.setMode(mode),
                    child: Container(
                      constraints: BoxConstraints(
                        minHeight: seniorMode ? 52 : 44,
                      ),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        color: mode == current
                            ? AppColors.gold.withValues(alpha: 0.18)
                            : Colors.transparent,
                        border: Border.all(
                          color: mode == current
                              ? AppColors.gold
                              : AppColors.cream.withValues(alpha: 0.3),
                          width: mode == current ? 1.5 : 1,
                        ),
                      ),
                      child: Text(
                        mode.label,
                        style: TextStyle(
                          fontSize: AppTypography.size(
                            AppTypography.body,
                            seniorMode: seniorMode,
                          ),
                          fontWeight: mode == current
                              ? FontWeight.w700
                              : FontWeight.w400,
                          color: mode == current
                              ? AppColors.gold
                              : AppColors.creamLight,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 2),
            child: Text(
              '之後可在個人頁更改',
              style: TextStyle(
                fontSize: AppTypography.size(
                  AppTypography.caption,
                  seniorMode: seniorMode,
                ),
                color: AppColors.cream.withValues(alpha: 0.55),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTribeRow(bool seniorMode) {
    return InkWell(
      onTap: _pickTribe,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.creamLight.withValues(alpha: 0.08),
          border: Border.all(color: AppColors.cream.withValues(alpha: 0.18)),
          borderRadius: BorderRadius.circular(12),
        ),
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '部落',
              style: TextStyle(
                fontSize: AppTypography.size(
                  AppTypography.caption,
                  seniorMode: seniorMode,
                ),
                color: AppColors.cream.withValues(alpha: 0.65),
                letterSpacing: 2.5,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _tribe?.name ?? '請選擇部落',
                    style: TextStyle(
                      fontSize: AppTypography.size(
                        AppTypography.bodyLarge,
                        seniorMode: seniorMode,
                      ),
                      color: _tribe == null
                          ? AppColors.cream.withValues(alpha: 0.35)
                          : AppColors.creamLight,
                    ),
                  ),
                ),
                Icon(
                  Icons.chevron_right,
                  color: AppColors.cream.withValues(alpha: 0.5),
                  size: seniorMode ? 22 : 18,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
