import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../constants/app_colors.dart';
import '../constants/app_typography.dart';
import 'cover_page_transitions_builder.dart';

/// App 全域主題。
///
/// 絕大多數畫面是米白底（[AppColors.creamLight]／[AppColors.cream]），所以主題是
/// light：沒寫顏色的 Text、TextField、Switch、Chip、對話框都會落在米白底配深字。
/// 深色區塊（今日進度卡、個人頁 header、學習影音 header、[AppDialog]、視訊、登入、
/// splash）都明確寫了自己的顏色，不吃主題預設。
abstract class AppTheme {
  static ThemeData get light => build();

  /// [useGoogleFonts] 只給測試關掉，避免測試期間去抓字型。
  static ThemeData build({bool useGoogleFonts = true}) {
    const scheme = ColorScheme.light(
      primary: AppColors.primary,
      onPrimary: AppColors.creamLight,
      secondary: AppColors.inkSoft,
      onSecondary: AppColors.creamLight,
      // FilterChip 選中、SegmentedButton 選中等「選取」狀態用的容器色。
      secondaryContainer: AppColors.primary,
      onSecondaryContainer: AppColors.creamLight,
      error: AppColors.dangerDark,
      onError: AppColors.creamLight,
      surface: AppColors.creamLight,
      onSurface: AppColors.ink,
      onSurfaceVariant: AppColors.inkMuted,
      outline: AppColors.inkMuted,
      outlineVariant: AppColors.mist,
      inverseSurface: AppColors.inkSoft,
      onInverseSurface: AppColors.creamLight,
      surfaceContainerHighest: AppColors.creamDeep,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.creamLight,
      canvasColor: AppColors.creamLight,
      primaryColor: AppColors.primary,
      hintColor: AppColors.inkMuted,
      dividerColor: AppColors.mist,
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          ...const PageTransitionsTheme().builders,
          TargetPlatform.android: const CoverPageTransitionsBuilder(),
        },
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: AppColors.creamLight,
        surfaceTintColor: Colors.transparent,
      ),
      popupMenuTheme: const PopupMenuThemeData(
        color: AppColors.creamLight,
        surfaceTintColor: Colors.transparent,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.creamLight,
        surfaceTintColor: Colors.transparent,
      ),
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: AppColors.primary,
        selectionColor: AppColors.mist,
        selectionHandleColor: AppColors.primary,
      ),
      textTheme: useGoogleFonts ? _withNotoSansTc(_textTheme) : _textTheme,
    );
  }

  /// google_fonts 9 的 `notoSansTcTextTheme` 回傳 material_ui 的 TextTheme，與框架
  /// material 的型別不同，無法直接放進 ThemeData；這裡逐角色套字體，結果與原函式相同。
  static TextTheme _withNotoSansTc(TextTheme base) => TextTheme(
    displayLarge: GoogleFonts.notoSansTc(textStyle: base.displayLarge),
    displayMedium: GoogleFonts.notoSansTc(textStyle: base.displayMedium),
    displaySmall: GoogleFonts.notoSansTc(textStyle: base.displaySmall),
    headlineLarge: GoogleFonts.notoSansTc(textStyle: base.headlineLarge),
    headlineMedium: GoogleFonts.notoSansTc(textStyle: base.headlineMedium),
    headlineSmall: GoogleFonts.notoSansTc(textStyle: base.headlineSmall),
    titleLarge: GoogleFonts.notoSansTc(textStyle: base.titleLarge),
    titleMedium: GoogleFonts.notoSansTc(textStyle: base.titleMedium),
    titleSmall: GoogleFonts.notoSansTc(textStyle: base.titleSmall),
    bodyLarge: GoogleFonts.notoSansTc(textStyle: base.bodyLarge),
    bodyMedium: GoogleFonts.notoSansTc(textStyle: base.bodyMedium),
    bodySmall: GoogleFonts.notoSansTc(textStyle: base.bodySmall),
    labelLarge: GoogleFonts.notoSansTc(textStyle: base.labelLarge),
    labelMedium: GoogleFonts.notoSansTc(textStyle: base.labelMedium),
    labelSmall: GoogleFonts.notoSansTc(textStyle: base.labelSmall),
  );

  static const _textTheme = TextTheme(
    bodySmall: TextStyle(fontSize: AppTypography.caption, color: AppColors.ink),
    bodyMedium: TextStyle(fontSize: AppTypography.body, color: AppColors.ink),
    bodyLarge: TextStyle(
      fontSize: AppTypography.bodyLarge,
      color: AppColors.ink,
    ),
    titleSmall: TextStyle(
      fontSize: AppTypography.subtitle,
      color: AppColors.ink,
    ),
    titleMedium: TextStyle(fontSize: AppTypography.title, color: AppColors.ink),
    titleLarge: TextStyle(
      fontSize: AppTypography.headline,
      color: AppColors.ink,
    ),
  );
}
