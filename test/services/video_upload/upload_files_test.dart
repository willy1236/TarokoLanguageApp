// 上傳暫存目錄：選檔的暫存複本搬進來、比對檔案、清孤兒檔。

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/services/video_upload/upload_files_io.dart';

void main() {
  late Directory root;
  late Directory uploadDir;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('upload_files_test');
    uploadDir = Directory('${root.path}/admin_video_uploads');
    uploadDirOverride = () async => uploadDir;
  });
  tearDown(() async {
    uploadDirOverride = null;
    await root.delete(recursive: true);
  });

  test('清孤兒檔：只留紀錄裡還用得到的', () async {
    await uploadDir.create(recursive: true);
    final keep = File('${uploadDir.path}/1_a.mp4')..writeAsBytesSync([1]);
    final orphan = File('${uploadDir.path}/2_b.mp4')..writeAsBytesSync([2]);

    await deleteOrphanUploadFiles({keep.path});

    expect(keep.existsSync(), isTrue);
    expect(orphan.existsSync(), isFalse);
  });
}
