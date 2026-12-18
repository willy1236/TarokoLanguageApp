// 「目前是不是訪客」的唯一來源。
//
// 值來自登入回應的 is_guest，由 AuthService 寫入與清除。要顯示訪客畫面或擋功能時
// 只看這裡，不從 UserModel.provider 或 Firebase 的 isAnonymous 判斷：那兩個值在離線、
// 登入途中會跟手上的 JWT 對不起來。

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class GuestModeController extends ChangeNotifier {
  static const storageKey = 'is_guest';

  bool _isGuest = false;
  bool get isGuest => _isGuest;

  void setGuest(bool value) {
    if (_isGuest == value) return;
    _isGuest = value;
    notifyListeners();
  }

  /// 冷啟動時呼叫一次。要早於任何會打 API 的初始化（例如推播 token 更換），
  /// 否則那些請求會把訪客當成會員。沒有這個鍵的既有使用者視為會員。
  Future<void> load() async {
    final stored = await const FlutterSecureStorage().read(key: storageKey);
    setGuest(stored == 'true');
  }
}

final guestModeController = GuestModeController();
