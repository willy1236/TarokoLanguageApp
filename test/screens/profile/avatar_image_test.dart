// 頭像裁切：裁切出來的大圖縮到邊長 1024 以內、輸出 PNG；旋轉鈕向右轉 90 度。

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'package:flutter_application_1/screens/profile/avatar_crop_screen.dart';

void main() {
  test('去掉 EXIF 方向標記，避免已轉正的像素被再轉一次', () {
    final source = img.Image(width: 1200, height: 1200)
      ..exif.imageIfd.orientation = 6;

    final out = img.decodePng(shrinkAvatar(img.encodeJpg(source)))!;

    expect(out.exif.imageIfd.hasOrientation, isFalse);
  });
}
