import 'package:better_player_plus/better_player_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import '../../core/constants/app_colors.dart';
import '../../core/constants/app_spacing.dart';
import '../../core/constants/app_typography.dart';
import '../../core/network/api_client.dart';
import '../../core/platform/platform_features.dart';
import '../../models/video_models.dart';
import '../../services/account_lock_controller.dart';
import '../../services/display_mode_controller.dart';
import '../../services/video_service.dart';
import '../../shared/widgets/engagement_icon_button.dart';
import '../../shared/widgets/guest_gate.dart';
import '../../shared/widgets/hls_web_player/hls_web_player.dart';
import '../../shared/widgets/app_back_button.dart';

class VideoDetailScreen extends StatefulWidget {
  final int videoId;
  const VideoDetailScreen({super.key, required this.videoId});

  @override
  State<VideoDetailScreen> createState() => _VideoDetailScreenState();
}

/// 播放器外框：寬度撐滿，高度跟著影片比例。直式影片（比例小於 1）高度不超過
/// [maxHeight]，才不會把標題擠出第一屏，超過時左右留黑邊置中；橫式影片不設上限，
/// 手機橫放時也維持全寬。
class VideoPlayerFrame extends StatelessWidget {
  final double aspectRatio;
  final double maxHeight;
  final Widget child;

  const VideoPlayerFrame({
    super.key,
    required this.aspectRatio,
    required this.maxHeight,
    required this.child,
  });

  /// 影片比例不可用（未載入、0、NaN、無限大）時回傳 null。
  static double? validRatio(double? ratio) {
    if (ratio == null || ratio.isNaN || ratio.isInfinite || ratio <= 0) {
      return null;
    }
    return ratio;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: Colors.black,
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: aspectRatio < 1 ? maxHeight : double.infinity,
          ),
          child: AspectRatio(aspectRatio: aspectRatio, child: child),
        ),
      ),
    );
  }
}

class _VideoDetailScreenState extends State<VideoDetailScreen> {
  late Future<void> _future;
  VideoDetail? _video;
  Object? _error;
  BetterPlayerController? _playerController;

  /// 載入前用 16:9 佔位，影片初始化後換成實際比例。
  double _videoAspectRatio = 16 / 9;

  /// YouTube 影片且可嵌入時的官方播放器；依 YouTube 條款不可遮蓋其標誌或廣告。
  YoutubePlayerController? _youtubeController;
  bool _webPlayerFailed = false;
  bool _likeBusy = false;
  bool _bookmarkBusy = false;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<void> _load() async {
    try {
      final detail = await VideoService.fetchVideoDetail(widget.videoId);
      if (detail.isYoutube) {
        // 擁有者關閉嵌入或平台沒有播放器實作時不建 controller，改外開 watch_url。
        final youtube = detail.youtube;
        if (youtube != null &&
            youtube.embeddable &&
            PlatformFeatures.supportsYoutubeEmbed) {
          _youtubeController = YoutubePlayerController.fromVideoId(
            videoId: youtube.videoId,
            autoPlay: true,
            params: const YoutubePlayerParams(showFullscreenButton: true),
          )..setFullScreenListener(_onYoutubeFullscreenChanged);
        }
        _video = detail;
        return;
      }
      // better_player_plus 只有行動平台實作，其他平台改顯示外開連結。
      final hlsUrl = detail.hlsUrl;
      if (!PlatformFeatures.supportsHlsPlayer || hlsUrl == null) {
        _video = detail;
        return;
      }
      _playerController = BetterPlayerController(
        const BetterPlayerConfiguration(
          aspectRatio: 16 / 9,
          autoPlay: true,
          fit: BoxFit.contain,
          // 全螢幕依影片實際比例與方向顯示，直式影片才不會被橫向鎖住。
          autoDetectFullscreenAspectRatio: true,
          autoDetectFullscreenDeviceOrientation: true,
        ),
        betterPlayerDataSource: BetterPlayerDataSource(
          BetterPlayerDataSourceType.network,
          hlsUrl,
          videoFormat: BetterPlayerVideoFormat.hls,
        ),
      );
      _playerController!.addEventsListener(_onPlayerEvent);
      _video = detail;
    } catch (e) {
      _error = e;
    }
  }

  void _onPlayerEvent(BetterPlayerEvent event) {
    if (event.betterPlayerEventType != BetterPlayerEventType.initialized) {
      return;
    }
    final controller = _playerController;
    final ratio = VideoPlayerFrame.validRatio(
      controller?.videoPlayerController?.value.aspectRatio,
    );
    if (controller == null || ratio == null || !mounted) return;
    controller.setOverriddenAspectRatio(ratio);
    setState(() => _videoAspectRatio = ratio);
  }

  /// youtube_player_iframe 的全螢幕只是 overlay 撐滿畫面，不轉向也不藏系統列，
  /// 這裡補上與 better_player 全螢幕一致的行為。退出時鎖直向：若放開方向，
  /// 手機還橫拿著時套件的 autoFullScreen 會立刻再進全螢幕，看起來像退不出去。
  void _onYoutubeFullscreenChanged(bool isFullscreen) {
    if (isFullscreen) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } else {
      SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.manual,
        overlays: SystemUiOverlay.values,
      );
      SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.portraitUp,
      ]);
    }
  }

  @override
  void dispose() {
    _playerController?.removeEventsListener(_onPlayerEvent);
    _playerController?.dispose();
    final youtube = _youtubeController;
    if (youtube != null) {
      youtube.close();
      SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.manual,
        overlays: SystemUiOverlay.values,
      );
      SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    }
    super.dispose();
  }

  /// 樂觀更新，API 回傳真實計數後校正；失敗則還原。
  Future<void> _toggleLike() async {
    final video = _video;
    if (video == null || _likeBusy || blockIfGuest(context)) return;
    // 唯讀帳號只擋「按讚」，取消讚後端放行。
    if (!video.isLiked && blockIfReadOnly()) return;
    setState(() {
      _likeBusy = true;
      _video = video.toggledLike();
    });
    try {
      final result = await VideoService.likeVideo(
        widget.videoId,
        like: !video.isLiked,
      );
      if (!mounted) return;
      setState(() {
        _video = _video!.withLikeResult(
          liked: result.liked,
          likeCount: result.likeCount,
        );
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _video = video);
    } finally {
      if (mounted) setState(() => _likeBusy = false);
    }
  }

  Future<void> _toggleBookmark() async {
    final video = _video;
    if (video == null || _bookmarkBusy || blockIfGuest(context)) return;
    setState(() {
      _bookmarkBusy = true;
      _video = video.toggledBookmark();
    });
    try {
      await VideoService.bookmarkVideo(
        widget.videoId,
        add: !video.isBookmarked,
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _video = video);
    } finally {
      if (mounted) setState(() => _bookmarkBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: displayModeController,
      builder: (context, _) => _buildScaffold(displayModeController.isSenior),
    );
  }

  Widget _buildScaffold(bool seniorMode) {
    return Scaffold(
      backgroundColor: AppColors.midnight,
      appBar: AppBar(
        leading: const AppBackButton(onDark: true),
        backgroundColor: AppColors.midnight,
        foregroundColor: AppColors.cream,
        elevation: 0,
      ),
      body: FutureBuilder<void>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(
              child: CircularProgressIndicator(color: AppColors.gold),
            );
          }
          if (_error != null) {
            return _buildError(_error, seniorMode);
          }
          return _buildContent(_video!, seniorMode);
        },
      ),
    );
  }

  Widget _buildError(Object? error, bool seniorMode) {
    String message = '發生錯誤，請稍後再試';
    if (error is ApiException) {
      switch (error.code) {
        case 'VIDEO_NOT_READY':
          message = '影片還在轉檔中，請稍後再試';
          break;
        case 'VIDEO_ARCHIVED':
          message = '這部影片已下架';
          break;
        case 'VIDEO_NOT_FOUND':
          message = '找不到這部影片';
          break;
        default:
          message = error.message;
      }
    }
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.error_outline,
              color: AppColors.fog,
              size: seniorMode ? 56 : 40,
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.cream,
                fontSize: AppTypography.size(
                  AppTypography.bodyLarge,
                  seniorMode: seniorMode,
                ),
              ),
            ),
            const SizedBox(height: 20),
            OutlinedButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                '返回清單',
                style: seniorMode
                    ? const TextStyle(fontSize: AppTypography.bodyLarge)
                    : null,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 無法內嵌播放時：提示並提供外開連結（HLS 串流網址或 YouTube watch_url）。
  Widget _buildExternalPlayerFallback({
    required String message,
    required String buttonLabel,
    required String? url,
    required bool seniorMode,
  }) {
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message,
              textAlign: TextAlign.center,
              style: AppTypography.bodyStyle(
                seniorMode: seniorMode,
                color: Colors.white,
              ),
            ),
            if (url != null) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(foregroundColor: Colors.white),
                icon: const Icon(Icons.open_in_new),
                label: Text(buttonLabel),
                onPressed: () => launchUrl(
                  Uri.parse(url),
                  mode: LaunchMode.externalApplication,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// YouTube：可嵌入且平台支援時用官方播放器，否則外開 watch_url（系統瀏覽器
  /// 或 YouTube App）。
  /// HLS：手機走 better_player_plus；Web 走 `<video>` + hls.js，播放失敗再退回
  /// 外開連結；其餘平台（桌面）直接顯示外開連結。
  Widget _buildPlayer(VideoDetail video, bool seniorMode) {
    if (video.isYoutube) {
      final controller = _youtubeController;
      if (controller != null) return YoutubePlayer(controller: controller);
      final embeddable = video.youtube?.embeddable ?? false;
      return _buildExternalPlayerFallback(
        message: embeddable ? '此平台暫不支援內嵌播放' : '影片擁有者未開放在 App 內播放',
        buttonLabel: '在 YouTube 開啟',
        url: video.youtube?.watchUrl,
        seniorMode: seniorMode,
      );
    }
    if (_playerController != null) {
      return BetterPlayer(controller: _playerController!);
    }
    final hlsUrl = video.hlsUrl;
    if (hlsUrl != null &&
        PlatformFeatures.supportsWebHlsPlayer &&
        !_webPlayerFailed) {
      return HlsWebPlayer(
        url: hlsUrl,
        onError: () => setState(() => _webPlayerFailed = true),
      );
    }
    return _buildExternalPlayerFallback(
      message: hlsUrl == null ? '影片暫時無法播放' : '此平台暫不支援內嵌播放',
      buttonLabel: '在新視窗開啟影片',
      url: hlsUrl,
      seniorMode: seniorMode,
    );
  }

  /// 手機 HLS 播放器的外框依影片比例；YouTube、Web 與外開連結維持 16:9。
  Widget _buildPlayerFrame(
    BuildContext context,
    VideoDetail video,
    bool seniorMode,
  ) {
    final player = _buildPlayer(video, seniorMode);
    if (video.isYoutube || _playerController == null) {
      return AspectRatio(aspectRatio: 16 / 9, child: player);
    }
    return VideoPlayerFrame(
      aspectRatio: _videoAspectRatio,
      maxHeight: MediaQuery.sizeOf(context).height * 0.55,
      child: player,
    );
  }

  Widget _buildContent(VideoDetail video, bool seniorMode) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildPlayerFrame(context, video, seniorMode),
          Padding(
            padding: EdgeInsets.all(seniorMode ? AppSpacing.lg : 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  video.title,
                  style: AppTypography.serif(
                    fontSize: AppTypography.size(
                      AppTypography.title,
                      seniorMode: seniorMode,
                    ),
                    fontWeight: FontWeight.w600,
                    color: AppColors.creamLight,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 8),
                seniorMode
                    ? Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 12,
                        runSpacing: 8,
                        children: [
                          _tag(VideoCategory.label(video.category), true),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.visibility,
                                size: 22,
                                color: AppColors.fog,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '${video.viewCount}',
                                style: TextStyle(
                                  color: AppColors.fog,
                                  fontSize: AppTypography.bodyLarge,
                                ),
                              ),
                            ],
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              EngagementIconButton(
                                icon: video.isLiked
                                    ? Icons.favorite
                                    : Icons.favorite_border,
                                color: video.isLiked
                                    ? AppColors.gold
                                    : AppColors.fog,
                                count: video.likeCount,
                                onTap: _toggleLike,
                                seniorMode: true,
                              ),
                              EngagementIconButton(
                                icon: video.isBookmarked
                                    ? Icons.bookmark
                                    : Icons.bookmark_border,
                                color: video.isBookmarked
                                    ? AppColors.gold
                                    : AppColors.fog,
                                onTap: _toggleBookmark,
                                seniorMode: true,
                              ),
                            ],
                          ),
                        ],
                      )
                    : Row(
                        children: [
                          _tag(VideoCategory.label(video.category), false),
                          const SizedBox(width: 8),
                          Icon(
                            Icons.visibility,
                            size: 14,
                            color: AppColors.fog,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${video.viewCount}',
                            style: TextStyle(
                              color: AppColors.fog,
                              fontSize: AppTypography.caption,
                            ),
                          ),
                          const Spacer(),
                          EngagementIconButton(
                            icon: video.isLiked
                                ? Icons.favorite
                                : Icons.favorite_border,
                            color: video.isLiked
                                ? AppColors.gold
                                : AppColors.fog,
                            count: video.likeCount,
                            onTap: _toggleLike,
                            seniorMode: false,
                          ),
                          const SizedBox(width: 8),
                          EngagementIconButton(
                            icon: video.isBookmarked
                                ? Icons.bookmark
                                : Icons.bookmark_border,
                            color: video.isBookmarked
                                ? AppColors.gold
                                : AppColors.fog,
                            onTap: _toggleBookmark,
                            seniorMode: false,
                          ),
                        ],
                      ),
                if (video.description != null &&
                    video.description!.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(
                    video.description!,
                    style: TextStyle(
                      color: AppColors.mist,
                      fontSize: AppTypography.size(
                        AppTypography.body,
                        seniorMode: seniorMode,
                      ),
                      height: 1.6,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _tag(String label, bool seniorMode) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: 8,
        vertical: seniorMode ? 5 : 3,
      ),
      decoration: BoxDecoration(
        color: AppColors.gold.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: AppTypography.size(
            AppTypography.micro,
            seniorMode: seniorMode,
          ),
          color: AppColors.gold,
          letterSpacing: 1.5,
        ),
      ),
    );
  }
}
