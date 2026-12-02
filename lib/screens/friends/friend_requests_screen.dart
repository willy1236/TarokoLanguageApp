// 我收到的待回覆好友邀請。接受/拒絕後回傳 true 讓上一頁刷新列表。

import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../core/constants/app_icon_size.dart';
import '../../core/constants/app_typography.dart';
import '../../core/network/api_client.dart';
import '../../models/friend_model.dart';
import '../../services/account_lock_controller.dart';
import '../../services/friend_service.dart';
import '../../services/display_mode_controller.dart';
import '../../shared/widgets/truku_empty_state.dart';
import '../../shared/widgets/app_back_button.dart';
import '../../shared/widgets/nickname_text.dart';

class FriendRequestsScreen extends StatefulWidget {
  const FriendRequestsScreen({super.key});

  @override
  State<FriendRequestsScreen> createState() => _FriendRequestsScreenState();
}

class _FriendRequestsScreenState extends State<FriendRequestsScreen> {
  List<FriendRequest>? _requests;
  bool _loading = true;
  bool _changed = false;
  final Set<String> _busyCodes = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final requests = await FriendService.getIncomingRequests();
      if (!mounted) return;
      setState(() {
        _requests = requests;
        _loading = false;
      });
    } catch (e, st) {
      debugPrint('Failed to fetch friend requests: $e');
      debugPrintStack(stackTrace: st);
      if (!mounted) return;
      setState(() {
        _requests = const [];
        _loading = false;
      });
    }
  }

  Future<void> _accept(FriendRequest r) async {
    if (blockIfReadOnly()) return;
    setState(() => _busyCodes.add(r.friendCode));
    try {
      await FriendService.acceptRequest(r.friendCode);
      _changed = true;
      if (!mounted) return;
      setState(() {
        _requests?.removeWhere(
          (e) => sameFriendCode(e.friendCode, r.friendCode),
        );
        _busyCodes.remove(r.friendCode);
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _busyCodes.remove(r.friendCode));
      _showError(e.message);
    } catch (e, st) {
      debugPrint('Failed to accept friend request: $e');
      debugPrintStack(stackTrace: st);
      if (!mounted) return;
      setState(() => _busyCodes.remove(r.friendCode));
      _showError('操作失敗，請稍後再試');
    }
  }

  Future<void> _decline(FriendRequest r) async {
    setState(() => _busyCodes.add(r.friendCode));
    try {
      await FriendService.declineRequest(r.friendCode);
      _changed = true;
      if (!mounted) return;
      setState(() {
        _requests?.removeWhere(
          (e) => sameFriendCode(e.friendCode, r.friendCode),
        );
        _busyCodes.remove(r.friendCode);
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _busyCodes.remove(r.friendCode));
      _showError(e.message);
    } catch (e, st) {
      debugPrint('Failed to decline friend request: $e');
      debugPrintStack(stackTrace: st);
      if (!mounted) return;
      setState(() => _busyCodes.remove(r.friendCode));
      _showError('操作失敗，請稍後再試');
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: displayModeController,
    builder: (context, _) => _buildScaffold(displayModeController.isSenior),
  );

  Widget _buildScaffold(bool seniorMode) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (didPop) return;
      Navigator.of(context).pop(_changed);
    },
    child: Scaffold(
      backgroundColor: AppColors.creamLight,
      body: SafeArea(
        child: Column(
          children: [
            _topBar(seniorMode),
            Expanded(child: _buildBody(seniorMode)),
          ],
        ),
      ),
    ),
  );

  Widget _topBar(bool seniorMode) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
    child: Row(
      children: [
        AppBackButton(onPressed: () => Navigator.of(context).pop(_changed)),
        Expanded(
          child: Text(
            '好友邀請',
            style: AppTypography.titleStyle(
              seniorMode: seniorMode,
              color: AppColors.ink,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _buildBody(bool seniorMode) {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      );
    }
    final requests = _requests ?? const [];
    if (requests.isEmpty) {
      return TrukuEmptyState(
        icon: Icons.mail_outline,
        message: '目前沒有待回覆的邀請',
        subtitle: '有人加你好友時會顯示在這裡',
        seniorMode: seniorMode,
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: requests.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, i) => _requestCard(requests[i], seniorMode),
    );
  }

  Widget _requestCard(FriendRequest r, bool seniorMode) {
    final busy = _busyCodes.contains(r.friendCode);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.creamDeep),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                NicknameText(
                  r.nickname?.isNotEmpty == true ? r.nickname! : '未命名旅人',
                  friendCode: r.friendCode,
                  style: AppTypography.bodyLargeStyle(
                    seniorMode: seniorMode,
                    color: AppColors.ink,
                  ),
                ),
                if (r.selfIntro != null && r.selfIntro!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    r.selfIntro!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.captionStyle(
                      seniorMode: seniorMode,
                      color: AppColors.inkMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (busy)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.primary,
                ),
              ),
            )
          else ...[
            IconButton(
              onPressed: () => _decline(r),
              iconSize: AppIconSize.action(seniorMode),
              icon: const Icon(Icons.close, color: AppColors.inkMuted),
              tooltip: '拒絕',
            ),
            IconButton(
              onPressed: () => _accept(r),
              iconSize: AppIconSize.action(seniorMode),
              icon: const Icon(Icons.check_circle, color: AppColors.primary),
              tooltip: '接受',
            ),
          ],
        ],
      ),
    );
  }
}
