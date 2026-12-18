/// Free and trial accounts are limited: Amharic only, and one custom tile,
/// one folder (hub) and one category. Set from the subscription state.
class FreeTierLimitException implements Exception {
  FreeTierLimitException(this.what);

  final String what;

  String get message =>
      'Free and trial accounts can add only one $what. Upgrade to PRO to add more.';

  @override
  String toString() => message;
}

class FreeTierLimits {
  FreeTierLimits._();

  static bool enabled = false;

  /// A signed-in admin gets every PRO feature and no limits.
  static bool adminUnlocked = false;
  static const int maxCustomTiles = 1;
  static const int maxFolders = 1;
  static const int maxCategories = 1;

  static void check(String what, int existing, int max) {
    if (enabled && !adminUnlocked && existing >= max) throw FreeTierLimitException(what);
  }
}
