/// Free and trial accounts are limited: Amharic female only, and up to two
/// custom tiles, one folder (hub) and one category. Set from the subscription state.
class FreeTierLimitException implements Exception {
  FreeTierLimitException(this.what, {this.limit = 1});

  final String what;
  final int limit;

  String get message => limit == 1
      ? 'Free and trial accounts can add only one $what. Upgrade to PRO to add more.'
      : 'Free and trial accounts can add only $limit ${what}s. Upgrade to PRO to add more.';

  @override
  String toString() => message;
}

class FreeTierLimits {
  FreeTierLimits._();

  static bool enabled = false;

  /// A signed-in admin gets every PRO feature and no limits.
  static bool adminUnlocked = false;
  static const int maxCustomTiles = 2;
  static const int maxFolders = 1;
  static const int maxCategories = 1;

  static void check(String what, int existing, int max) {
    if (enabled && !adminUnlocked && existing >= max) {
      throw FreeTierLimitException(what, limit: max);
    }
  }
}
