/// 閱讀與聽力測驗的出題範圍。
enum QuizScope {
  word,
  sentence,
  mixed;

  String get apiValue => name;

  /// 沒帶或不認得的值當 [word]，對齊後端「沒帶＝word」。用在 `scope`。
  static QuizScope fromApi(String? value) => tryParse(value) ?? word;

  /// 沒帶或不認得的值回 null。用在 `conflicting_scope`，null 代表沒有衝突。
  static QuizScope? tryParse(String? value) => values.asNameMap()[value];
}
