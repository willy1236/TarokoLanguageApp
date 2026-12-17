// 訪客不能用的功能的兩種擋法：整個畫面用 GuestGate，單一動作用 blockIfGuest。

import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../services/display_mode_controller.dart';
import '../../services/guest_mode_controller.dart';
import 'confirm_dialog.dart';
import 'truku_empty_state.dart';

/// 訪客時以「登入後可使用」取代 [child]，且不建立它，所以 [child] 不會打 API。
///
/// 只在建立時讀一次訪客狀態：登入途中身分先切換、導頁在後，跟著重建會讓舊畫面
/// 搶先載入會員資料。身分切換後一律靠導頁重建。
class GuestGate extends StatefulWidget {
  final Widget child;

  /// 原本由 [child] 畫在頂端的膠囊切換；被擋時改由這裡畫，才切得回其他分頁。
  final Widget? topToggle;

  const GuestGate({super.key, required this.child, this.topToggle});

  @override
  State<GuestGate> createState() => _GuestGateState();
}

class _GuestGateState extends State<GuestGate> {
  final bool _blocked = guestModeController.isGuest;

  @override
  Widget build(BuildContext context) {
    if (!_blocked) return widget.child;
    return ColoredBox(
      color: AppColors.creamLight,
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            if (widget.topToggle case final toggle?)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: toggle,
              ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: ListenableBuilder(
                    listenable: displayModeController,
                    builder: (context, _) => Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TrukuEmptyState(
                          icon: Icons.lock_outline,
                          message: '登入後可使用',
                          subtitle: '用 Google 或 Apple 帳號登入',
                          seniorMode: displayModeController.isSenior,
                          scrollable: false,
                        ),
                        const SizedBox(height: 20),
                        const GuestLoginButton(),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 訪客前往登入頁的按鈕。登入頁疊在目前畫面上，返回即可繼續逛。
class GuestLoginButton extends StatelessWidget {
  const GuestLoginButton({super.key});

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: () => Navigator.pushNamed(context, '/login'),
    style: FilledButton.styleFrom(
      backgroundColor: AppColors.primary,
      foregroundColor: AppColors.creamLight,
      minimumSize: const Size(160, 48),
    ),
    child: const Text('登入／註冊'),
  );
}

/// 訪客時詢問要不要登入並回 true，給被擋動作的 onTap 開頭用：
/// `if (blockIfGuest(context)) return;`
bool blockIfGuest(BuildContext context) {
  if (!guestModeController.isGuest) return false;
  unawaited(_askToLogin(context));
  return true;
}

Future<void> _askToLogin(BuildContext context) async {
  final login = await showConfirmDialog(
    context,
    message: '登入後才能使用此功能',
    confirmText: '登入',
    cancelText: '先不用',
  );
  if (login && context.mounted) {
    await Navigator.pushNamed(context, '/login');
  }
}
