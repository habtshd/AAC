/// The free plan: Amharic female only and up to three custom tiles, one folder
/// (hub) and one category, for 30 days. After that nothing new can be added
/// until PRO; talking with what is already there is never blocked.
class FreeTierLimitException implements Exception {
  FreeTierLimitException(this.what, {this.limit = 1, this.ended = false});

  final String what;
  final int limit;
  final bool ended;

  String get message {
    if (ended) {
      return 'Your 30 free days are over. Upgrade to PRO to add a new $what.';
    }
    return limit == 1
        ? 'The free plan can add only one $what. Upgrade to PRO to add more.'
        : 'The free plan can add only $limit ${what}s. Upgrade to PRO to add more.';
  }

  @override
  String toString() => message;
}

class FreeTierLimits {
  FreeTierLimits._();

  static bool enabled = false;

  /// The 30 free days are used up.
  static bool freeEnded = false;

  /// A signed-in admin gets every PRO feature and no limits.
  static bool adminUnlocked = false;
  static const int maxCustomTiles = 3;
  static const int maxFolders = 1;
  static const int maxCategories = 1;

  /// Tile, folder and category limits: the trial and the free plan.
  static bool get limited => enabled && !adminUnlocked;

  /// The 30-day trial is over and nothing was bought.
  static bool voicesLocked = false;

  /// Features strictly requiring an active paid PRO subscription (e.g. Install Voice / offline TTS).
  static bool proOnlyLocked = false;

  /// Only Amharic with the female voice.
  static bool get voicesLimited => voicesLocked && !adminUnlocked;

  /// Installed device TTS (`ድምፅ ጫን`) is disabled when not an active PRO subscriber.
  static bool get proOnlyLimited =>
      (voicesLocked || proOnlyLocked) && !adminUnlocked;

  static void check(String what, int existing, int max) {
    if (limited && existing >= max) {
      throw FreeTierLimitException(what, limit: max);
    }
  }
}
