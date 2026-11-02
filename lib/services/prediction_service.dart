import '../data/models.dart';

class PredictionService {
  /// Common AAC Amharic next-word associations (bigrams) mapping from a word's
  /// labelAm (or slug) to likely next word labels.
  static const Map<String, List<String>> _nextWordMap = {
    // Empty start suggestions
    '': ['እኔ', 'እባክህ', 'ውሃ', 'አዎ', 'አይ', 'እርዳኝ!'],

    // Pronouns -> Verbs / Feelings / Needs
    'እኔ': ['እፈልጋለሁ', 'እወዳለሁ', 'አመመኝ', 'ደስተኛ', 'ደከመኝ', 'እሄዳለሁ', 'ውሃ'],
    'አንተ': ['ትፈልጋለህ', 'ትወዳለህ', 'ና', 'ይምጡ', 'ደህና ነህ?'],
    'አንቺ': ['ትፈልጊያለሽ', 'ትወጃለሽ', 'ነይ', 'ደህና ነሽ?'],
    'እኛ': ['እንፈልጋለን', 'እንወዳለን', 'እንሂድ', 'እንብላ'],
    'እሱ': ['ይፈልጋል', 'ይወዳል', 'ሄደ', 'መጣ'],
    'እሷ': ['ትፈልጋለች', 'ትወዳለች', 'ሄደች', 'መጣች'],

    // Verbs -> Objects / Places / Details
    'እፈልጋለሁ': ['ውሃ', 'እንጀራ', 'ዳቦ', 'እርዳኝ!', 'መድሃኒት', 'መኝታ', 'መሄድ'],
    'እወዳለሁ': ['እናት', 'አባት', 'ጓደኛ', 'መጫወት', 'እንጀራ'],
    'አልፈልግም': ['አሁን', 'ይቅርታ', 'ተውኩኝ'],
    'ጠጣሁ': ['ውሃ', 'ወተት', 'ሻይ', 'ጭማቂ'],
    'በላሁ': ['እንጀራ', 'ዳቦ', 'ምሳ', 'ቁርስ'],

    // Nouns -> Verbs / Modifiers
    'ውሃ': ['እፈልጋለሁ', 'ጠጣሁ', 'እባክህ', 'ቀዝቃዛ'],
    'እንጀራ': ['እፈልጋለሁ', 'በላሁ', 'እባክህ', 'ጣፋጭ'],
    'ወተት': ['እፈልጋለሁ', 'ጠጣሁ', 'ሙቅ'],
    'ሻይ': ['እፈልጋለሁ', 'ጠጣሁ', 'እባክህ'],
    'ዳቦ': ['እፈልጋለሁ', 'በላሁ', 'ጣፋጭ'],
    'መድሃኒት': ['እፈልጋለሁ', 'አሁን', 'እባክህ'],

    // Questions -> Verbs / Helpers
    'ምን': ['ነው', 'ይፈልጋሉ', 'ተፈጠረ', 'ልርዳህ'],
    'የት': ['ነው', 'እንሂድ', 'አለ', 'ይሄዳል'],
    'መቼ': ['ነው', 'እንሄዳለን', 'ይመጣሉ'],
    'ለምን': ['አይሆንም', 'ተቆጣህ', 'አለቀስክ'],
    'ማን': ['ነው', 'መጣ', 'አለ'],

    // Emergency / Pain -> Needs / Action
    'እርዳኝ!': ['አሁን', 'እባካችሁ', 'አመመኝ', 'ዶክተር'],
    'አመመኝ': ['እርዳኝ!', 'ዶክተር', 'ሆዴን', 'ራሴን', 'መድሃኒት'],

    // Social / Greetings -> Continuations
    'ሰላም': ['እንደምን ነህ', 'ደህና ነህ?', 'እንደምን አደርክ'],
    'እንደምን አደርክ': ['ደህና ነኝ', 'እግዚአብሔር ይመስገን'],
    'አመሰግናለሁ': ['በጣም', 'እሺ', 'ደህና ሁን'],
    'ይቅርታ': ['አልቻልኩም', 'እባክህ', 'እርዳኝ!'],
  };

  /// Returns up to [limit] predicted next items based on the last item in [currentMessage].
  static List<Item> predictNext({
    required List<Item> currentMessage,
    required List<Item> allAvailableItems,
    int limit = 4,
  }) {
    if (allAvailableItems.isEmpty) return const [];

    final String lastWord =
        currentMessage.isEmpty ? '' : currentMessage.last.labelAm.trim();

    List<String> candidateLabels = _nextWordMap[lastWord] ?? const [];

    // If no direct bigram match, fall back to general high-frequency words
    if (candidateLabels.isEmpty) {
      candidateLabels = _nextWordMap[''] ?? const [];
    }

    final List<Item> predictions = [];
    final Set<int> addedIds = {};

    for (final label in candidateLabels) {
      for (final item in allAvailableItems) {
        if (item.labelAm == label && !addedIds.contains(item.id)) {
          predictions.add(item);
          addedIds.add(item.id);
          break;
        }
      }
      if (predictions.length >= limit) break;
    }

    // If still under limit, fill with unadded high-frequency items
    if (predictions.length < limit) {
      for (final item in allAvailableItems) {
        if (!addedIds.contains(item.id) &&
            (item.isQuickAccess || item.wordType == 'core')) {
          predictions.add(item);
          addedIds.add(item.id);
          if (predictions.length >= limit) break;
        }
      }
    }

    return predictions;
  }
}

