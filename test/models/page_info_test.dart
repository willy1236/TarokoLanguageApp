import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/models/page_info.dart';

void main() {
  group('PageInfo.fromResponse', () {
    test('has_more 為 true 但沒有游標時也不算有下一頁，避免重打第一頁', () {
      final info = PageInfo.fromResponse({
        'page_info': {'next_cursor': null, 'has_more': true},
      });
      expect(info.hasMore, isFalse);
    });
  });
}
