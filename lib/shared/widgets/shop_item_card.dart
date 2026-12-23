import 'dart:math';

import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import 'millet_coin_icon.dart';
import 'pressable.dart';
import 'fade_in.dart';
import '../../core/constants/app_typography.dart';

/// 共用道具卡片：頭像與頭像框在商店頁、背包頁都用這個 widget 呈現
/// owned / locked / 未擁有可兌換 三種視覺狀態，避免重複的圓形圖示 + 名稱 + 價格排版程式碼。
///
/// - [owned] 為 true：圖片畫在最上層（不會被標籤蓋住），右上角顯示「已擁有」標籤，
///   圖片外圈套用持有感的綠色邊框；若提供 [actionLabel]（例如「配戴」）則額外顯示按鈕。
/// - [lockedText] 非 null：整張卡片降低透明度、右上角顯示鎖頭圖示、底部顯示解鎖條件文字，不可互動。
/// - 未擁有（含鎖定與可兌換兩種情況）：圖片維持原色（避免灰階讓真實圖案看不清楚），
///   改用外圈綠框（僅已擁有）＋卡片邊框顏色差異來區隔，不只靠右上角標籤文字。
/// - [showPrice] 為 false 時不顯示價格列（背包頁只列出已擁有道具，不需要價格）；
///   已擁有的道具不論 [showPrice] 都不顯示價格。
/// - [rarityColor] 非 null 時（頭像才有）依六色稀有度上色副標；頭像框無此欄位。
/// 卡片底部按鈕的性質：兌換會扣小米幣，配戴不會，外觀要能一眼分辨。
enum ShopActionKind {
  /// 兌換：實心酒紅，會花小米幣。
  purchase,

  /// 配戴：外框線，不花錢。
  equip,
}

class ShopItemCard extends StatelessWidget {
  final String name;
  final String? subtitle;
  final int price;
  final bool isGold;
  final Color? rarityColor;
  final bool owned;
  final String? lockedText;
  final String? imageUrl;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;
  final ShopActionKind actionKind;
  final bool showPrice;

  const ShopItemCard({
    super.key,
    required this.name,
    required this.price,
    required this.isGold,
    required this.icon,
    this.subtitle,
    this.rarityColor,
    this.owned = false,
    this.lockedText,
    this.imageUrl,
    this.actionLabel,
    this.onAction,
    this.actionKind = ShopActionKind.equip,
    this.showPrice = true,
  });

  static const Color _ownedColor = Color(0xFF5BC97D);

  @override
  Widget build(BuildContext context) {
    final accentColor = rarityColor ?? AppColors.primary;
    final borderColor = owned
        ? _ownedColor.withValues(alpha: 0.7)
        : (isGold
              ? AppColors.gold.withValues(alpha: 0.31)
              : AppColors.creamDeep);

    return Opacity(
      opacity: lockedText != null ? 0.55 : 1.0,
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: isGold ? const Color(0xFF2A1A15) : AppColors.cream,
        ),
        // 外框粗細依擁有狀態不同，畫在前景才不佔版面，同列內容不會差半個像素。
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: borderColor, width: owned ? 1.5 : 1),
        ),
        child: Stack(
          children: [
            // 圖片／名稱／價格內容排最前面，讓後面的 owned／locked 標籤畫在上層，不被蓋住。
            // 按鈕貼齊卡片底部：已擁有的卡片少一行價格，同列按鈕仍要對齊。
            Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  children: [
                    Center(
                      child: Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isGold
                              ? AppColors.gold.withValues(alpha: 0.1)
                              : AppColors.creamDeep,
                          border: owned
                              ? Border.all(color: _ownedColor, width: 2)
                              : null,
                        ),
                        child: ClipOval(child: _buildItemImage()),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      name,
                      textAlign: TextAlign.center,
                      style: AppTypography.serif(
                        fontSize: AppTypography.caption,
                        fontWeight: FontWeight.w600,
                        color: isGold ? AppColors.creamLight : AppColors.ink,
                        letterSpacing: 0.5,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 1),
                      Text(
                        subtitle!,
                        style: TextStyle(
                          fontSize: AppTypography.caption,
                          color: isGold ? AppColors.gold : accentColor,
                          letterSpacing: 1,
                        ),
                      ),
                    ],
                    if (showPrice && !owned) ...[
                      const SizedBox(height: 2),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const MilletCoinIcon(size: 13),
                          const SizedBox(width: 2),
                          Text(
                            '$price',
                            style: TextStyle(
                              fontSize: AppTypography.caption,
                              fontWeight: FontWeight.w700,
                              color: isGold
                                  ? AppColors.gold
                                  : AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (lockedText != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        lockedText!,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: AppTypography.caption,
                          // 金色卡是深底，淺底專用的 inkMuted 在這裡對比不夠。
                          color: isGold ? AppColors.fog : AppColors.inkMuted,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ],
                ),
                if (lockedText == null && actionLabel != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: _buildActionButton(),
                  ),
              ],
            ),
            if (owned)
              Positioned(
                top: 0,
                right: 0,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    color: _ownedColor,
                  ),
                  child: Text(
                    '已擁有',
                    style: TextStyle(
                      fontSize: AppTypography.micro,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                      letterSpacing: 1,
                    ),
                  ),
                ),
              ),
            if (lockedText != null)
              Positioned(
                top: 0,
                right: 0,
                child: Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.black.withValues(alpha: 0.5),
                  ),
                  child: Icon(
                    Icons.lock_outline_rounded,
                    size: 10,
                    color: AppColors.gold,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// 兌換：實心酒紅；配戴：外框線；停用（已配戴、處理中）：灰底。
  Widget _buildActionButton() {
    final enabled = onAction != null;
    final purchase = actionKind == ShopActionKind.purchase;
    final Color background;
    final Color foreground;
    final Color borderColor;
    if (!enabled) {
      background = AppColors.creamDeep;
      foreground = AppColors.inkMuted;
      borderColor = background;
    } else if (purchase) {
      background = AppColors.primary;
      foreground = AppColors.creamLight;
      borderColor = background;
    } else {
      background = Colors.transparent;
      foreground = isGold ? AppColors.gold : AppColors.inkSoft;
      borderColor = foreground;
    }
    return Pressable(
      onTap: onAction,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          color: background,
          // 外框會佔高度，每種按鈕都畫才會一樣高。
          border: Border.all(color: borderColor, width: 1.2),
        ),
        child: Text(
          actionLabel!,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: AppTypography.caption,
            fontWeight: FontWeight.w700,
            color: foreground,
          ),
        ),
      ),
    );
  }

  // image_url 理論上一律有值（真實 GCS 網址）；errorBuilder 只是網路載入失敗時的
  // 防禦性 fallback，不是本地素材 fallback。
  Widget _buildItemImage() {
    if (imageUrl == null) {
      return Icon(
        icon,
        size: 44,
        color: isGold ? AppColors.gold : AppColors.inkMuted,
      );
    }
    return Image.network(
      imageUrl!,
      width: 64,
      height: 64,
      fit: BoxFit.cover,
      frameBuilder: fadeInImageFrame,
      errorBuilder: (_, _, _) => Icon(
        icon,
        size: 44,
        color: isGold ? AppColors.gold : AppColors.inkMuted,
      ),
    );
  }
}

/// 商店頁、背包頁共用的道具格線：依可用寬度決定欄數（最少 3 欄），
/// 讓每格寬度維持在手機尺寸附近。每列高度跟著該列最高的卡片走，
/// 名稱換行、解鎖條件、系統字級放大都放得下，也不會在下方留白。
class ShopItemGrid extends StatelessWidget {
  final List<Widget> children;

  const ShopItemGrid({super.key, required this.children});

  static const int _minColumns = 3;
  static const double _targetCellWidth = 130;
  static const double _spacing = 8;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = max(
          _minColumns,
          constraints.maxWidth ~/ _targetCellWidth,
        );
        return Column(
          spacing: _spacing,
          children: [
            for (var start = 0; start < children.length; start += columns)
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: _spacing,
                  children: [
                    for (var i = start; i < start + columns; i++)
                      Expanded(
                        child: i < children.length
                            ? children[i]
                            : const SizedBox.shrink(),
                      ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}
