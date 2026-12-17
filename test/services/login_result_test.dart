import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/services/auth_service.dart';

void main() {
  test('刪除中帳號回應：account_state + purge_at，沒有 user', () {
    final r = LoginResult.fromJson({
      'session_token': 't',
      'expires_at': '2026-10-01T00:00:00Z',
      'account_state': 'pending_deletion',
      'purge_at': '2026-10-30T00:00:00.000Z',
      'uid': 7,
    });
    expect(r.isPendingDeletion, isTrue);
    expect(r.isActive, isFalse);
    expect(r.user, isNull);
    expect(r.purgeAt, DateTime.utc(2026, 10, 30).toLocal());
  });

  test('鎖定帳號回應：account_state locked、purge_at null，沒有 user', () {
    final r = LoginResult.fromJson({
      'session_token': 't',
      'expires_at': '2026-10-01T00:00:00Z',
      'account_state': 'locked',
      'purge_at': null,
      'uid': 7,
    });
    expect(r.isLocked, isTrue);
    expect(r.isActive, isFalse);
    expect(r.isPendingDeletion, isFalse);
    expect(r.user, isNull);
    expect(r.purgeAt, isNull);
  });
}
