import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../core/network/api_client.dart';
import '../../services/account_lock_controller.dart';
import '../../services/auth_service.dart';
import '../../services/fcm_service.dart';
import '../../services/guest_mode_controller.dart';
import '../../services/session_service.dart';
import '../../services/terms_service.dart';
import '../../services/user_service.dart';
import '../../shared/widgets/truku_painters.dart';
import '../../shared/widgets/truku_widgets.dart';
import 'entry_route.dart';
import '../../core/constants/app_typography.dart';
import '../../shared/widgets/status_bar_scope.dart';

class LoginScreen extends StatefulWidget {
  /// Google 登入的來源；測試沒有 Google／Firebase SDK，換成假的。
  final Future<LoginResult> Function() signInWithGoogle;

  /// 同 [signInWithGoogle]，以訪客身分進入。
  final Future<LoginResult> Function() signInAsGuest;

  const LoginScreen({
    super.key,
    this.signInWithGoogle = AuthService.signInWithGoogle,
    this.signInAsGuest = AuthService.signInAsGuest,
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  /// 登入進行中的方式（'google'／'apple'／'guest'），null 表示閒置。
  String? _loggingProvider;

  /// 已換成新身分。底下可能還疊著訪客的畫面，之後就算卡在本頁也不能退回去。
  bool _signedIn = false;

  Future<void> _handleLogin(
    String provider,
    Future<LoginResult> Function() signIn,
  ) async {
    if (_loggingProvider != null) return;
    setState(() => _loggingProvider = provider);
    try {
      final result = await signIn();
      // 訪客登入成正式帳號時沒有經過登出，要在任何分流之前清掉訪客的資料。
      SessionService.clearUserState();
      _signedIn = true;
      if (!mounted) return;
      // 非 active 帳號的 token 打一般 API 都會被狀態閘擋下，不能照常進 App。
      if (result.isPendingDeletion) {
        Navigator.pushNamedAndRemoveUntil(
          context,
          '/account-pending',
          (_) => false,
          arguments: result.purgeAt,
        );
        return;
      }
      // 鎖定帳號照常進 App，只是切到唯讀模式（寫入端點會回 403 ACCOUNT_LOCKED）。
      accountLockController.setLocked(result.isLocked);
      if (!result.isActive && !result.isLocked) {
        await SessionService.signOut(unregisterDevice: false);
        if (!mounted) return;
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('此帳號目前無法使用，如有疑問請聯絡我們')));
        return;
      }
      // 登入成功才上傳 FCM token（需 JWT）。失敗不阻斷進首頁，故獨立 try/catch。
      try {
        await FcmService.registerDevice();
      } catch (_) {}
      if (!mounted) return;
      final user = await UserService.fetchMe();
      if (!mounted) return;
      var allConsented = true;
      if (user.profileCompleted) {
        try {
          final status = await TermsService.fetchStatus();
          allConsented = status.allConsented;
        } catch (e) {
          debugPrint('LoginScreen: fetchStatus 失敗，略過同意條款檢查：$e');
        }
      }
      if (!mounted) return;
      Navigator.pushNamedAndRemoveUntil(
        context,
        entryRouteFor(
          user,
          allConsented: allConsented,
          isGuest: guestModeController.isGuest,
        ),
        (_) => false,
      );
    } on ApiException catch (e) {
      // 未同意條款：ApiClient 已導去同意畫面，同意後由該畫面接續導頁，這裡不再報錯。
      if (e.isConsentRequired) return;
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } on AuthException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('登入發生未預期錯誤：$e')));
    } finally {
      if (mounted) setState(() => _loggingProvider = null);
    }
  }

  Widget _loadingIcon() => const SizedBox(
    width: 18,
    height: 18,
    child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.gold),
  );

  @override
  Widget build(BuildContext context) {
    return PopScope(canPop: !_signedIn, child: _buildPage());
  }

  Widget _buildPage() {
    return StatusBarScope.onDark(
      child: Scaffold(
        backgroundColor: AppColors.midnight,
        resizeToAvoidBottomInset: true,
        body: Stack(
          children: [
            // 漸層背景：midnight → primaryDeep → primary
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

            // 織紋紋理
            Positioned.fill(
              child: CustomPaint(
                painter: TrukuWeavePainter(
                  color: AppColors.gold,
                  opacity: 0.12,
                ),
              ),
            ),

            // 山脈剪影（底部）
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              height: 200,
              child: Opacity(
                opacity: 0.7,
                child: CustomPaint(
                  painter: TrukuMountainsPainter(
                    color: const Color(0xFF0E0604),
                    opacity: 0.8,
                  ),
                ),
              ),
            ),

            // 主要內容
            SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 0),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight,
                      ),
                      child: IntrinsicHeight(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            // Logo 區
                            _buildLogoSection(),
                            const SizedBox(height: 48),

                            // 表單區
                            _buildFormSection(),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLogoSection() {
    return Column(
      children: [
        // Logo 框
        Container(
          width: 100,
          height: 100,
          decoration: BoxDecoration(
            border: Border.all(
              color: AppColors.gold.withValues(alpha: 0.55),
              width: 1.5,
            ),
            borderRadius: BorderRadius.circular(24),
          ),
          padding: const EdgeInsets.all(20),
          child: Image.asset(
            'assets/icon/logo.png',
            color: AppColors.gold,
            colorBlendMode: BlendMode.srcIn,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'Kari Truku · Lnglungan',
          style: AppTypography.latin(
            fontStyle: FontStyle.italic,
            fontSize: AppTypography.body,
            color: AppColors.gold,
            letterSpacing: 2.5,
          ),
        ),
        const SizedBox(height: 10),
        const TrukuChain(count: 5, size: 8, color: AppColors.gold, gap: 5),
      ],
    );
  }

  Widget _buildFormSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // 問候語
        Text(
          'MHUWAY SU · 歡迎回來',
          textAlign: TextAlign.center,
          style: AppTypography.latin(
            fontStyle: FontStyle.italic,
            fontSize: AppTypography.caption,
            color: AppColors.gold,
            letterSpacing: 3.5,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '登入，繼續說我們的話',
          textAlign: TextAlign.center,
          style: AppTypography.serif(
            fontSize: AppTypography.title,
            fontWeight: FontWeight.w600,
            color: AppColors.creamLight,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 32),

        // 第三方登入
        Row(
          children: [
            _buildSocialButton(
              icon: _loggingProvider == 'apple'
                  ? _loadingIcon()
                  : const Icon(
                      Icons.apple,
                      color: AppColors.creamLight,
                      size: 20,
                    ),
              label: 'Apple',
              onTap: _loggingProvider != null
                  ? null
                  : () => _handleLogin('apple', AuthService.signInWithApple),
            ),
            const SizedBox(width: 10),
            _buildSocialButton(
              icon: _loggingProvider == 'google'
                  ? _loadingIcon()
                  : const Icon(
                      Icons.g_mobiledata_rounded,
                      color: AppColors.creamLight,
                      size: 24,
                    ),
              label: 'Google',
              onTap: _loggingProvider != null
                  ? null
                  : () => _handleLogin('google', widget.signInWithGoogle),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _buildGuestButton(),
      ],
    );
  }

  /// 從訪客畫面過來的人按了只是返回，不重新登入。
  Widget _buildGuestButton() {
    final returning =
        !_signedIn && guestModeController.isGuest && Navigator.canPop(context);
    return TextButton(
      onPressed: _loggingProvider != null
          ? null
          : returning
          ? () => Navigator.pop(context)
          : () => _handleLogin('guest', widget.signInAsGuest),
      style: TextButton.styleFrom(
        foregroundColor: AppColors.gold,
        minimumSize: const Size(140, 48),
      ),
      child: _loggingProvider == 'guest'
          ? _loadingIcon()
          : Text(
              returning ? '繼續逛逛' : '先逛逛',
              style: AppTypography.bodyLargeStyle(color: AppColors.gold),
            ),
    );
  }

  Widget _buildSocialButton({
    required Widget icon,
    required String label,
    VoidCallback? onTap,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 52,
          decoration: BoxDecoration(
            color: AppColors.creamLight.withValues(alpha: 0.05),
            border: Border.all(color: AppColors.cream.withValues(alpha: 0.18)),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              icon,
              const SizedBox(height: 3),
              Text(
                label,
                style: TextStyle(
                  fontSize: AppTypography.caption,
                  color: AppColors.cream.withValues(alpha: 0.8),
                  letterSpacing: 0.8,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
