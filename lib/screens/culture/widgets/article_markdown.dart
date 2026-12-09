// 文章內文的 Markdown 渲染（深色底）。文章詳情頁與管理員後台的文章預覽共用，
// 預覽才會和使用者實際看到的一模一樣。

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_typography.dart';

/// 內文連結可開的網址：只放行 http／https，javascript:、file: 等一律回 null。
@visibleForTesting
Uri? articleLinkUri(String? href) {
  final uri = href == null ? null : Uri.tryParse(href.trim());
  if (uri == null || uri.host.isEmpty) return null;
  return uri.scheme == 'http' || uri.scheme == 'https' ? uri : null;
}

class ArticleMarkdown extends StatelessWidget {
  final String data;
  final bool seniorMode;

  const ArticleMarkdown({
    super.key,
    required this.data,
    this.seniorMode = false,
  });

  // 文末的出處與授權條款連結都靠這裡開：授權要求附條款連結，點不開等於沒附。
  Future<void> _openLink(BuildContext context, String? href) async {
    final uri = articleLinkUri(href);
    if (uri == null) return;
    final messenger = ScaffoldMessenger.of(context);
    var opened = false;
    try {
      opened = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
        webOnlyWindowName: '_blank',
      );
    } on PlatformException catch (e) {
      debugPrint('ArticleMarkdown: 連結開啟失敗：$e');
    }
    if (opened) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('無法開啟連結')));
  }

  @override
  Widget build(BuildContext context) {
    return MarkdownBody(
      data: data,
      onTapLink: (_, href, _) => _openLink(context, href),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: AppColors.mist,
          fontSize: AppTypography.size(
            AppTypography.body,
            seniorMode: seniorMode,
          ),
          height: 1.6,
        ),
        h1: TextStyle(
          color: AppColors.creamLight,
          fontSize: AppTypography.size(
            AppTypography.title,
            seniorMode: seniorMode,
          ),
          fontWeight: FontWeight.w600,
        ),
        h2: TextStyle(
          color: AppColors.creamLight,
          fontSize: AppTypography.size(
            AppTypography.subtitle,
            seniorMode: seniorMode,
          ),
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: AppColors.creamLight,
          fontSize: AppTypography.size(
            AppTypography.bodyLarge,
            seniorMode: seniorMode,
          ),
          fontWeight: FontWeight.w600,
        ),
        strong: TextStyle(
          color: AppColors.creamLight,
          fontWeight: FontWeight.w600,
        ),
        a: TextStyle(color: AppColors.gold),
        blockquote: TextStyle(color: AppColors.fog),
        blockquoteDecoration: BoxDecoration(
          color: AppColors.midnightSoft,
          borderRadius: BorderRadius.circular(8),
        ),
      ),
    );
  }
}
