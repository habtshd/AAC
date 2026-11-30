import 'dart:math' as math;

import '../data/models.dart';
import 'bundled_sentences.dart';
import 'bundled_sentences_en.dart';
import 'bundled_sentences_i18n.dart';
import 'oromo_grammar_audio.dart';
import 'tigrigna_grammar_audio.dart';

class PredictedSentence {
  const PredictedSentence({
    required this.textAm,
    required this.items,
    String? textEn,
    String? textOm,
    String? textTi,
    List<Item>? itemsEn,
    List<Item>? itemsOm,
    List<Item>? itemsTi,
    this.audioPath,
  })  : textEn = textEn ?? textAm,
        textOm = textOm ?? textEn ?? textAm,
        textTi = textTi ?? textAm,
        itemsEn = itemsEn ?? items,
        itemsOm = itemsOm ?? items,
        itemsTi = itemsTi ?? items;

  final String textAm;
  final String textEn;
  final String textOm;
  final String textTi;
  final List<Item> items;
  final List<Item> itemsEn;
  final List<Item> itemsOm;
  final List<Item> itemsTi;
  final String? audioPath;

  String textFor(String language) => switch (language) {
        'en' => textEn,
        'om' => textOm,
        'ti' => textTi,
        _ => textAm,
      };

  List<Item> itemsFor(String language) => switch (language) {
        'en' => itemsEn,
        'om' => itemsOm,
        'ti' => itemsTi,
        _ => items,
      };
}

class _SentenceState {
  const _SentenceState({
    required this.lastWord,
    required this.lastRole,
    required this.subjectPersonGender,
    required this.hasSubject,
    required this.hasObject,
    required this.hasVerb,
    required this.objectTags,
  });

  final String lastWord;
  final String? lastRole;
  final String? subjectPersonGender;
  final bool hasSubject;
  final bool hasObject;
  final bool hasVerb;
  final Set<String> objectTags;
}

class _ScoredItem {
  const _ScoredItem(this.item, this.score, this.index);

  final Item item;
  final int score;
  final int index;
}

class PredictionService {
  static const Map<String, String> _pronounPersonMap = {
    'እኔ': '1sg',
    'አንተ': '2m',
    'አንቺ': '2f',
    'እኛ': '1pl',
    'እሱ': '3m',
    'እሷ': '3f',
    'እናንተ': '2pl',
    'እነሱ': '3pl',
  };

  static const Set<String> _auxiliaryVerbs = {
    'እፈልጋለሁ',
    'እወዳለሁ',
    'ወደድኩ',
    'አልወደድኩም',
    'አልፈልግም',
  };

  static const Set<String> _drinkLabels = {
    'ውሃ',
    'ወተት',
    'ሻይ',
    'ጭማቂ',
    'ቡና',
    'ጠጅ',
    'ጠላ',
  };

  static const Set<String> _edibleLabels = {
    'እንጀራ',
    'ዳቦ',
    'ምሳ',
    'ቁርስ',
    'እራት',
    'ሽሮ',
    'ዶሮ ወጥ',
    'ፍራፍሬ',
  };

  /// Common AAC Amharic next-word associations (bigrams) mapping from a word's
  /// labelAm to likely next word labels.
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
    'ወደድኩ': ['እንጀራ', 'ውሃ', 'መጫወት', 'እናቴ'],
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
    'እርዳኝ': ['አሁን', 'እባካችሁ', 'አመመኝ', 'ዶክተር'],
    'አመመኝ': ['እርዳኝ!', 'ዶክተር', 'ሆዴን', 'ራሴን', 'መድሃኒት'],

    // Social / Greetings -> Continuations
    'ሰላም': ['እንደምን ነህ', 'ደህና ነህ?', 'እንደምን አደርክ'],
    'እንደምን አደርክ': ['ደህና ነኝ', 'እግዚአብሔር ይመስገን'],
    'አመሰግናለሁ': ['በጣም', 'እሺ', 'ደህና ሁን'],
    'ይቅርታ': ['አልቻልኩም', 'እባክህ', 'እርዳኝ!'],
  };

  static String? _effectiveRole(Item item) {
    if (item.grammarRole != null && item.grammarRole!.isNotEmpty) {
      return item.grammarRole;
    }
    if (_pronounPersonMap.containsKey(item.labelAm.trim())) return 'pronoun';
    switch (item.wordType) {
      case 'verb':
        return 'verb';
      case 'food':
      case 'object':
      case 'place':
      case 'body':
      case 'person':
      case 'animal':
        return 'noun';
      case 'feeling':
        return 'adjective';
      case 'question':
        return 'question';
      case 'time':
        return 'time';
      case 'greeting':
        return 'greeting';
      case 'core':
        return 'core';
      default:
        return null;
    }
  }

  static Set<String> _effectiveSemanticTags(Item item) {
    if (item.semanticTags.isNotEmpty) return item.semanticTags.toSet();
    final label = item.labelAm.trim();
    if (_drinkLabels.contains(label)) return {'drinkable'};
    if (_edibleLabels.contains(label)) return {'edible'};
    if (item.wordType == 'food') return {'edible'};
    if (item.wordType != null &&
        const {'object', 'place', 'body', 'person', 'animal', 'feeling'}
            .contains(item.wordType)) {
      return {item.wordType!};
    }
    return const {};
  }

  static _SentenceState _analyzeSentence(List<Item> message) {
    if (message.isEmpty) {
      return const _SentenceState(
        lastWord: '',
        lastRole: null,
        subjectPersonGender: null,
        hasSubject: false,
        hasObject: false,
        hasVerb: false,
        objectTags: {},
      );
    }

    String? subjectPg;
    bool hasSubject = false;
    bool hasObject = false;
    bool hasVerb = false;
    final objectTags = <String>{};

    for (final item in message) {
      final label = item.labelAm.trim();
      final role = _effectiveRole(item);

      if (role == 'pronoun' || _pronounPersonMap.containsKey(label)) {
        subjectPg = _pronounPersonMap[label] ?? item.personGender;
        hasSubject = true;
        // Starting a new subject resets prior clause verb/object state.
        hasObject = false;
        hasVerb = false;
        objectTags.clear();
      } else if (role == 'noun' ||
          role == 'adjective' ||
          role == 'infinitive') {
        hasObject = true;
        objectTags.addAll(_effectiveSemanticTags(item));
      } else if (role == 'verb') {
        hasVerb = true;
      }
    }

    final last = message.last;
    return _SentenceState(
      lastWord: last.labelAm.trim(),
      lastRole: _effectiveRole(last),
      subjectPersonGender: subjectPg,
      hasSubject: hasSubject,
      hasObject: hasObject,
      hasVerb: hasVerb,
      objectTags: objectTags,
    );
  }

  static Item? _matchConjugatedForm(Item item, String targetPg) {
    if (!item.hasRelated || item.relatedJson == null) return null;
    final forms = item.relatedForms;
    if (forms.isEmpty) return null;

    String? cue;
    switch (targetPg) {
      case '1sg':
        cue = 'i ';
        break;
      case '2m':
        cue = '(m)';
        break;
      case '2f':
        cue = '(f)';
        break;
      case '1pl':
        cue = 'we ';
        break;
      case '3m':
        cue = 'he ';
        break;
      case '3f':
        cue = 'she ';
        break;
    }
    if (cue == null) return null;

    for (final form in forms) {
      final en = (form['en'] ?? '').toLowerCase();
      final am = (form['am'] ?? '').trim();
      if (am.isNotEmpty && (en.startsWith(cue) || en.contains(cue))) {
        return item.copyWith(labelAm: am, labelEn: form['en']);
      }
    }
    return null;
  }

  /// Returns up to [limit] predicted next items using Amharic SOV grammar rules,
  /// subject-verb agreement, semantic object-verb pairing, curated bigrams,
  /// and optional offline [learnedCounts] from sqflite.
  static List<Item> predictNext({
    required List<Item> currentMessage,
    required List<Item> allAvailableItems,
    Map<String, int> learnedCounts = const {},
    String language = 'am',
    int limit = 4,
  }) {
    if (allAvailableItems.isEmpty || limit <= 0) return const [];

    final state = _analyzeSentence(currentMessage);
    final bigramList = _nextWordMap[state.lastWord] ?? const <String>[];
    final bigramRank = <String, int>{};
    for (int i = 0; i < bigramList.length; i++) {
      bigramRank[bigramList[i]] = i;
    }

    final scored = <_ScoredItem>[];
    for (int i = 0; i < allAvailableItems.length; i++) {
      final rawItem = allAvailableItems[i];
      var candidate = rawItem;
      final label = candidate.labelAm.trim();
      if (label.isEmpty) continue;

      // Avoid suggesting the exact word just tapped.
      if (state.lastWord.isNotEmpty && label == state.lastWord) continue;

      int score = 0;

      // 1. Offline learned N-gram transitions from local SQLite history
      final learned = learnedCounts[label];
      if (learned != null && learned > 0) {
        score += math.min(learned * 12, 60);
      }

      // 2. Curated Amharic bigram prior
      final rank = bigramRank[label];
      if (rank != null) {
        score += 45 - math.min(rank * 3, 30);
      }

      final role = _effectiveRole(candidate);

      // 3. Clause-position grammar: English SVO vs Amharic SOV
      if (currentMessage.isEmpty) {
        if (role == 'pronoun' || role == 'core' || role == 'question') {
          score += 20;
        }
        if (language == 'en' && role == 'verb') {
          score += 16;
        }
        if (candidate.isQuickAccess) score += 10;
      } else if (language == 'en') {
        // English SVO: Subject -> Verb -> Object -> Time/Modifier
        if (state.lastRole == 'pronoun' ||
            (state.hasSubject && !state.hasVerb && !state.hasObject)) {
          if (role == 'verb') {
            score += 38;
          } else if (role == 'adjective') {
            score += 24;
          }
        } else if (state.lastRole == 'verb' ||
            (state.hasVerb && !state.hasObject)) {
          if (role == 'noun' || role == 'infinitive') {
            score += 38;
          } else if (role == 'adjective' || role == 'time') {
            score += 16;
          }
        } else if (state.lastRole == 'question') {
          if (role == 'verb' || role == 'noun') {
            score += 30;
          }
        } else if (state.hasObject && !state.hasVerb) {
          if (role == 'verb') {
            score += 28;
          }
        } else {
          if (role == 'time' || role == 'core' || role == 'polite') {
            score += 20;
          } else if (role == 'noun') {
            score += 12;
          }
        }
      } else if (state.lastRole == 'infinitive') {
        // Infinitive + conjugated auxiliary verb (e.g., መጫወት -> እፈልጋለሁ)
        if (_auxiliaryVerbs.contains(label)) {
          score += 50;
        } else if (role == 'verb') {
          score += 20;
        }
      } else if (state.hasSubject && !state.hasObject && !state.hasVerb) {
        // After Subject: favor Objects (SOV) and matching Verbs
        if (role == 'noun' || role == 'infinitive' || role == 'adjective') {
          score += 24;
        } else if (role == 'verb') {
          score += 22;
        }
      } else if (state.hasObject && !state.hasVerb) {
        // After Object (with or without Subject): strongly favor Verbs to close SOV
        if (role == 'verb') {
          score += 38;
        } else if (role == 'adjective' || role == 'time') {
          score += 12;
        }
      } else if (state.hasVerb) {
        // After Verb: favor time/core/polite modifiers or new nouns
        if (role == 'time' || role == 'core' || role == 'polite') {
          score += 20;
        } else if (role == 'noun') {
          score += 10;
        }
      }

      // 4. Subject–Verb agreement (person/gender/number)
      if (state.subjectPersonGender != null && role == 'verb') {
        final verbPg = candidate.personGender;
        if (verbPg == state.subjectPersonGender) {
          score += 40;
        } else if (verbPg != null && verbPg != state.subjectPersonGender) {
          final conjugated =
              _matchConjugatedForm(candidate, state.subjectPersonGender!);
          if (conjugated != null) {
            candidate = conjugated;
            score += 35;
          } else {
            score -= 30;
          }
        }
      }

      // 5. Verb–Object semantic pairing (e.g., drinkable -> ጠጣሁ, edible -> በላሁ)
      if (state.objectTags.isNotEmpty && role == 'verb') {
        final accepts = candidate.acceptsTags;
        if (accepts.isNotEmpty) {
          final matches = accepts.any(state.objectTags.contains);
          score += matches ? 45 : -25;
        }
      }

      // Slight tie-breaker for quick-access / core items
      if (candidate.isQuickAccess || candidate.wordType == 'core') {
        score += 3;
      }

      if (score > 0) {
        scored.add(_ScoredItem(candidate, score, i));
      }
    }

    scored.sort((a, b) {
      final cmp = b.score.compareTo(a.score);
      if (cmp != 0) return cmp;
      return a.index.compareTo(b.index);
    });

    final predictions = <Item>[];
    final addedIds = <int>{};
    for (final entry in scored) {
      if (!addedIds.contains(entry.item.id)) {
        predictions.add(entry.item);
        addedIds.add(entry.item.id);
        if (predictions.length >= limit) break;
      }
    }

    // Fill remaining slots with high-frequency core/quick-access items
    if (predictions.length < limit) {
      for (final item in allAvailableItems) {
        if (!addedIds.contains(item.id) &&
            item.labelAm.trim() != state.lastWord &&
            (item.isQuickAccess || item.wordType == 'core')) {
          predictions.add(item);
          addedIds.add(item.id);
          if (predictions.length >= limit) break;
        }
      }
    }

    return predictions;
  }

  static const Map<String, String> _grammarAudioSlug = {
    'እና': 'gram_and',
    'ወደ': 'gram_wede',
    'ከ': 'gram_ke',
    'በ': 'gram_be',
    'ለ': 'gram_le',
    'ጋር': 'gram_gar',
    'ላይ': 'gram_lay',
    'ውስጥ': 'gram_wist',
    'እኔ': 'gram_ene',
    'አንተ': 'gram_ante',
    'አንቺ': 'gram_anchi',
    'እኛ': 'gram_egna',
    'እሱ': 'gram_esu',
    'እሷ': 'gram_eswa',
    'እናንተ': 'gram_enante',
    'እነሱ': 'gram_enesu',
    'ነው': 'gram_new',
    'ነው?': 'gram_new',
    'ነች': 'gram_nech',
    'ነች?': 'gram_nech',
    'ነኝ': 'gram_negn',
    'ነህ': 'gram_neh',
    'ነህ?': 'gram_neh',
    'ነሽ': 'gram_nesh',
    'ነሽ?': 'gram_nesh',
    'አለ': 'gram_ale',
    'አለ?': 'gram_ale',
    'በጣም': 'gram_betam',
    'እባክህ': 'gram_ebakih',
    'እባክሽ': 'gram_ebakish',
    'ስጠኝ': 'gram_sitegn',
    'ደህና': 'gram_dehna',
    'ደህና ነኝ': 'gram_dehna_negn',
    'ደህና ነህ?': 'gram_dehna_neh',
    'ደህና ሁን': 'gram_dehna_hun',
    'እንደምን ነህ?': 'gram_endemin_neh',
    'አይሆንም': 'gram_ayhonim',
    'አይሆንም?': 'gram_ayhonim',
    'መተኛት': 'gram_metegnat',
    'ተፈጠረ': 'gram_tefetere',
    'ተፈጠረ?': 'gram_tefetere',
    'እንሂድ': 'gram_enhid',
    'እንሂድ?': 'gram_enhid',
    'እንሄዳለን': 'gram_enhedalen',
    'እንሄዳለን?': 'gram_enhedalen',
    'መጣ': 'gram_meta',
    'መጣች': 'gram_metach',
    'ጠጣ': 'gram_teta',
    'ጠጪ': 'gram_techi',
    'ትፈልጋለህ': 'gram_tifelgaleh',
    'ትፈልጋለህ?': 'gram_tifelgaleh',
    'ትፈልጊያለሽ': 'gram_tifelgiyalesh',
    'ትፈልጊያለሽ?': 'gram_tifelgiyalesh',
    'ራሴን': 'gram_rasen',
    'ሆዴን': 'gram_hoden',
    'ጥርሴን': 'gram_tirsen',
    'እጄን': 'gram_ejen',
    'እግሬን': 'gram_egren',
    'አፌን': 'gram_afen',
    'አፍንጫዬን': 'gram_afinchayen',
    'ዐይኔን': 'gram_aynen',
    'ጆሮዬን': 'gram_joroyen',
    'ክንዴን': 'gram_kinden',
    'ጣቴን': 'gram_taten',
    'ጉልበቴን': 'gram_gulbeten',
    'ጀርባዬን': 'gram_jerbayen',
    'ደረቴን': 'gram_dereten',
    'አንገቴን': 'gram_angeten',
    'እናቴን': 'gram_enaten',
    'አባቴን': 'gram_abaten',
    'ወንድሜን': 'gram_wendimen',
    'እህቴን': 'gram_ehten',
    'አጎቴን': 'gram_agoten',
    'አክስቴን': 'gram_akisten',
    'ቤት አያቴን': 'gram_bet_ayaten',
    'ወንድ አያቴን': 'gram_wend_ayaten',
    'ዶክተርን': 'gram_doctorn',
  };

  static Map<String, String>? _cachedEnToAm;

  static String _normalizeEnKey(String s) => s
      .toLowerCase()
      .replaceAll('?', '')
      .replaceAll('!', '')
      .replaceAll(',', '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static Map<String, String> get _enToAmMap {
    return _cachedEnToAm ??= {
      for (final e in kBundledSentenceEn.entries)
        _normalizeEnKey(e.value): e.key,
    };
  }

  /// Looks up a pre-recorded single-clip Amharic sentence audio asset if bundled.
  static String? sentenceAudioPathFor(String textAm) {
    final normalized = textAm
        .replaceAll('?', '')
        .replaceAll('!', '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return kBundledSentenceAudio[normalized];
  }

  /// Looks up a bundled sentence audio path from an English sentence.
  static String? englishSentenceAudioPathFor(String textEn) {
    final amKey = _enToAmMap[_normalizeEnKey(textEn)];
    if (amKey == null) return null;
    return kBundledSentenceAudio[amKey];
  }

  static String _cleanItemEn(Item item) {
    final raw = (item.labelEn?.trim().isNotEmpty == true)
        ? item.labelEn!.trim()
        : item.labelAm.trim();
    final noParens = raw.replaceAll(RegExp(r'\s*\([^)]*\)'), '');
    return noParens.split('/').first.trim();
  }

  /// Converts a manually composed list of [Item]s into grammatically natural
  /// English (handling SVO/SOV order, duplicate "I" pronouns, copulas, and
  /// bundled sentence matching) along with its bundled audio path if available.
  static ({String text, String? audioPath}) composeNaturalEnglish(
    List<Item> message,
  ) {
    if (message.isEmpty) return (text: '', audioPath: null);

    // 1. Direct match on current English chip text
    final rawEnJoined =
        message.map((e) => e.primaryLabel('en').trim()).join(' ');
    final directAm = _enToAmMap[_normalizeEnKey(rawEnJoined)];
    if (directAm != null) {
      return (
        text: kBundledSentenceEn[directAm] ?? rawEnJoined,
        audioPath: kBundledSentenceAudio[directAm],
      );
    }

    // 2. Match against bundled Amharic keys (supporting SOV, SVO, and leading 'እኔ')
    final filtered = message
        .where((e) => e.labelAm.trim() != 'እኔ')
        .toList(growable: false);
    final candidates = <List<Item>>[
      message,
      if (filtered.isNotEmpty && filtered.length != message.length) filtered,
      if (message.length > 1) message.reversed.toList(),
      if (filtered.length > 1) filtered.reversed.toList(),
    ];

    for (final seq in candidates) {
      final amJoined = seq
          .map((e) => e.labelAm.trim())
          .where((s) => s.isNotEmpty)
          .join(' ')
          .replaceAll('?', '')
          .replaceAll('!', '')
          .trim();
      final enBundled = kBundledSentenceEn[amJoined];
      if (enBundled != null) {
        return (
          text: enBundled,
          audioPath: kBundledSentenceAudio[amJoined],
        );
      }
      // Also check common implied Amharic particles (e.g. [Where, Restroom] -> 'መጸዳጃ ቤት የት ነው',
      // [Head, Sick] -> 'ራሴን አመመኝ', [Go, School, I want] -> 'ወደ ትምህርት ቤት መሄድ እፈልጋለሁ')
      if (seq.length == 2) {
        final a = seq[0].labelAm.trim();
        final b = seq[1].labelAm.trim();
        if (b == 'የት') {
          for (final q in ['$a የት ነው', '$a የት ነች']) {
            if (kBundledSentenceEn.containsKey(q)) {
              return (
                text: kBundledSentenceEn[q]!,
                audioPath: kBundledSentenceAudio[q],
              );
            }
          }
        }
        if (b == 'አመመኝ') {
          final acc = _bodyAccusative1sg[a] ?? a;
          final bodySent = '$acc አመመኝ';
          if (kBundledSentenceEn.containsKey(bodySent)) {
            return (
              text: kBundledSentenceEn[bodySent]!,
              audioPath: kBundledSentenceAudio[bodySent],
            );
          }
        }
        if (seq[0].wordType == 'person' &&
            (b == 'እፈልጋለሁ' || b == 'እወዳለሁ')) {
          final personSent = '$aን $b';
          if (kBundledSentenceEn.containsKey(personSent)) {
            return (
              text: kBundledSentenceEn[personSent]!,
              audioPath: kBundledSentenceAudio[personSent],
            );
          }
        }
        if (seq[0].wordType == 'place' &&
            (b == 'ሄድኩኝ' || b == 'መሄድ')) {
          final placeSent =
              b == 'ሄድኩኝ' ? 'ወደ $a ሄድኩኝ' : 'ወደ $a መሄድ እፈልጋለሁ';
          if (kBundledSentenceEn.containsKey(placeSent)) {
            return (
              text: kBundledSentenceEn[placeSent]!,
              audioPath: kBundledSentenceAudio[placeSent],
            );
          }
        }
      }
    }

    // 3. General English SVO grammar normalization for free-form sequences
    var items = List<Item>.from(message);
    // Flip 2-item SOV [Noun, SubjectVerb] -> [SubjectVerb, Noun]
    if (items.length == 2 &&
        _effectiveRole(items[0]) == 'noun' &&
        _effectiveRole(items[1]) == 'verb') {
      items = [items[1], items[0]];
    }

    final words = <String>[];
    for (int i = 0; i < items.length; i++) {
      final item = items[i];
      var phrase = _cleanItemEn(item);
      if (phrase.isEmpty) continue;

      final lower = phrase.toLowerCase();
      final prevLower = words.isNotEmpty ? words.last.toLowerCase() : '';

      // Avoid "I I want" / "I I am happy" / "I I don't understand"
      if (prevLower == 'i' &&
          (lower == 'i' || lower.startsWith('i ') || lower.startsWith("i'"))) {
        words.removeLast();
      }

      // Insert "am" between "I" and a bare feeling adjective (e.g. [I, Hungry] -> "I am hungry")
      if (words.isNotEmpty &&
          words.last.toLowerCase() == 'i' &&
          item.wordType == 'feeling' &&
          !lower.startsWith('i ') &&
          !lower.startsWith('am ')) {
        words.add('am');
      }

      // Insert "to" between "I want" / "I like" and a bare action verb (e.g. [I want, Play] -> "I want to play")
      if (words.isNotEmpty &&
          (words.last.toLowerCase() == 'i want' ||
              words.last.toLowerCase() == 'i like') &&
          item.wordType == 'verb' &&
          !lower.startsWith('to ') &&
          !lower.startsWith('i ')) {
        words.add('to');
      }

      words.add(phrase);
    }

    if (words.isEmpty) return (text: '', audioPath: null);

    // Format casing: capitalize sentence start, keep "I" capitalized, lowercase other mid-sentence words
    final formatted = <String>[];
    for (int i = 0; i < words.length; i++) {
      var w = words[i];
      if (i == 0) {
        w = w[0].toUpperCase() + w.substring(1);
      } else if (w != 'I' && !w.startsWith('I ') && !w.startsWith("I'")) {
        w = w.toLowerCase();
      }
      formatted.add(w);
    }

    final result = formatted.join(' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    return (
      text: result,
      audioPath: englishSentenceAudioPathFor(result),
    );
  }

  static List<Item> _buildEnglishItems(
    String textEn,
    List<Item> amItems,
    Map<String, Item> byEnLower,
  ) {
    final tokens = textEn
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();
    if (tokens.isEmpty) return amItems;

    // Index items present in the Amharic sentence first so exact symbols/audio carry over
    final localByEn = <String, Item>{...byEnLower};
    for (final it in amItems) {
      final clean = _cleanItemEn(it).toLowerCase();
      if (clean.isNotEmpty) {
        localByEn[clean] = it;
      }
    }

    String stripPunct(String s) =>
        s.replaceAll(RegExp(r"[?.,!]"), '').toLowerCase().trim();

    final out = <Item>[];
    int i = 0;
    while (i < tokens.length) {
      Item? matchedItem;
      String? matchedDisplay;
      int consumed = 1;

      for (int span = math.min(3, tokens.length - i); span >= 1; span--) {
        final rawSpan = tokens.sublist(i, i + span).join(' ');
        final key = stripPunct(rawSpan);
        // Do not Collapse "I" + "am" into "I am fine" unless all words match
        if (key.isNotEmpty && localByEn.containsKey(key)) {
          matchedItem = localByEn[key];
          matchedDisplay = rawSpan;
          consumed = span;
          break;
        }
      }

      if (matchedItem != null && matchedDisplay != null) {
        out.add(matchedItem.copyWith(labelEn: matchedDisplay));
      } else {
        final word = tokens[i];
        out.add(Item(
          id: -95000 - (word.hashCode.abs() % 70000) - i,
          categoryId: -1,
          labelAm: word,
          labelEn: word,
          ttsText: word.replaceAll(RegExp(r'[?.,!]'), ''),
          wordType: 'core',
        ));
      }
      i += consumed;
    }
    return out;
  }

  /// Resolves an Amharic sentence string into a [PredictedSentence] with
  /// localized items and audio paths for all supported languages.
  static PredictedSentence? buildSentenceForAmharic(
    String textAm,
    List<Item> allAvailableItems,
  ) {
    final byLabel = <String, Item>{};
    final byEnLower = <String, Item>{};
    for (final item in allAvailableItems) {
      byLabel.putIfAbsent(item.labelAm.trim(), () => item);
      final cleanEn = _cleanItemEn(item).toLowerCase();
      if (cleanEn.isNotEmpty) {
        byEnLower.putIfAbsent(cleanEn, () => item);
      }
    }
    return _buildSentence(textAm.split(' '), byLabel, byEnLower);
  }

  /// Resolves a list of Amharic word labels into [Item]s from [byLabel],
  /// attaching bundled grammar audio paths and natural English SVO translations.
  static PredictedSentence? _buildSentence(
    List<String> labels,
    Map<String, Item> byLabel,
    Map<String, Item> byEnLower,
  ) {
    final resolved = <Item>[];
    for (int i = 0; i < labels.length; i++) {
      final w = labels[i].trim();
      if (w.isEmpty) continue;
      final existing = byLabel[w] ?? byLabel[w.replaceAll('?', '')];
      if (existing != null) {
        resolved.add(existing);
      } else {
        final gramSlug = _grammarAudioSlug[w];
        resolved.add(Item(
          id: -90000 - w.hashCode.abs() % 80000,
          categoryId: -1,
          labelAm: w,
          ttsText: w.replaceAll('?', ''),
          audioPath: gramSlug != null ? 'audio/am/$gramSlug.mp3' : null,
          wordType: 'core',
        ));
      }
    }
    if (resolved.isEmpty) return null;
    final textAm = resolved.map((e) => e.labelAm).join(' ');
    final normAm = textAm
        .replaceAll('?', '')
        .replaceAll('!', '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final textEn =
        kBundledSentenceEn[normAm] ?? composeNaturalEnglish(resolved).text;
    final textOm = kBundledSentenceOm[normAm] ??
        resolved.map((e) => e.primaryLabel('om')).join(' ');
    final textTi = kBundledSentenceTi[normAm] ??
        resolved.map((e) => e.primaryLabel('ti')).join(' ');
    final itemsEn = _buildEnglishItems(textEn, resolved, byEnLower);
    final itemsOm = _buildLocalizedSentenceItems(textOm, resolved, 'om', byLabel);
    final itemsTi = _buildLocalizedSentenceItems(textTi, resolved, 'ti', byLabel);
    return PredictedSentence(
      textAm: textAm,
      textEn: textEn,
      textOm: textOm,
      textTi: textTi,
      items: resolved,
      itemsEn: itemsEn,
      itemsOm: itemsOm,
      itemsTi: itemsTi,
      audioPath: sentenceAudioPathFor(textAm),
    );
  }

  static List<Item> _buildLocalizedSentenceItems(
    String text,
    List<Item> amItems,
    String language,
    Map<String, Item> byLabel,
  ) {
    final tokens = text.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
    if (tokens.isEmpty) return amItems;

    String stripPunct(String s) =>
        s.replaceAll(RegExp(r'[?.,!()፣]'), '').trim();

    String normalizeLangKey(String raw) {
      final k = stripPunct(raw).toLowerCase();
      if (language == 'ti') {
        return k
            .replaceAll('ሓ', 'ሃ')
            .replaceAll('ሐ', 'ሀ')
            .replaceAll('ሑ', 'ሁ')
            .replaceAll('ሒ', 'ሂ')
            .replaceAll('ሔ', 'ሄ')
            .replaceAll('ሕ', 'ህ')
            .replaceAll('ሖ', 'ሆ');
      }
      return k;
    }

    final localByLang = <String, Item>{};
    for (final it in byLabel.values) {
      final clean = normalizeLangKey(
          it.primaryLabel(language).replaceAll(RegExp(r'\s*\([^)]*\)'), ''));
      if (clean.isNotEmpty) {
        localByLang.putIfAbsent(clean, () => it);
      }
    }
    for (final it in amItems) {
      if (it.categoryId < 0) continue;
      final clean = normalizeLangKey(
          it.primaryLabel(language).replaceAll(RegExp(r'\s*\([^)]*\)'), ''));
      if (clean.isNotEmpty) {
        localByLang[clean] = it;
      }
    }

    // Also index related conjugated forms for symbol/text matching & Oromo MP3s.
    for (final it in byLabel.values) {
      final forms = it.relatedForms;
      if (forms.isEmpty) continue;
      final baseSlug = (it.slug ?? '').contains('.')
          ? it.slug!.split('.').last
          : (it.slug ?? '');
      for (var rIdx = 0; rIdx < forms.length; rIdx++) {
        final rawForm = (forms[rIdx][language] ?? '').trim();
        if (rawForm.isEmpty) continue;
        final clean = normalizeLangKey(
            rawForm.replaceAll(RegExp(r'\s*\([^)]*\)'), ''));
        if (clean.isEmpty) continue;
        final relSlug = ((language == 'om' || language == 'ti') && baseSlug.isNotEmpty)
            ? '${baseSlug}_rel_$rIdx'
            : null;
        final audioExt = language == 'ti' ? 'wav' : 'mp3';
        localByLang.putIfAbsent(
          clean,
          () => it.copyWith(
            slug: relSlug ?? it.slug,
            labelOm: language == 'om' ? rawForm : it.labelOm,
            labelTi: language == 'ti' ? rawForm : it.labelTi,
            audioPath: relSlug != null ? 'audio/$language/$relSlug.$audioExt' : it.audioPath,
          ),
        );
      }
    }

    if (language == 'om' || language == 'ti') {
      const omResponses = <({String text, String slug})>[
        (text: 'eeyyee', slug: 'resp_yes'),
        (text: 'lakki', slug: 'resp_no'),
        (text: 'dha', slug: 'resp_is'),
        (text: 'miti', slug: 'resp_is_not'),
        (text: 'tole', slug: 'resp_ok'),
        (text: 'maaliif', slug: 'resp_why'),
        (text: 'na dhukkube', slug: 'pain_shortcut'),
        (text: 'na gargaaraa', slug: 'help_me'),
        (text: 'na gargaari', slug: 'help_me'),
      ];
      const tiResponses = <({String text, String slug})>[
        (text: 'እወ', slug: 'resp_yes'),
        (text: 'ኣይፋል', slug: 'resp_no'),
        (text: 'እዩ', slug: 'resp_is'),
        (text: 'ኣይኮነን', slug: 'resp_is_not'),
        (text: 'ሕራይ', slug: 'resp_ok'),
        (text: 'ስለምንታይ', slug: 'resp_why'),
        (text: 'ኣሕሚሙኒ', slug: 'pain_shortcut'),
        (text: 'ሓግዙኒ', slug: 'help_me'),
      ];
      final responses = language == 'om' ? omResponses : tiResponses;
      final audioExt = language == 'ti' ? 'wav' : 'mp3';
      for (final r in responses) {
        localByLang.putIfAbsent(
          r.text,
          () => Item(
            id: -97000 - r.slug.hashCode.abs() % 50000,
            categoryId: -1,
            slug: r.slug,
            labelAm: r.text,
            labelOm: language == 'om' ? r.text : '',
            labelTi: language == 'ti' ? r.text : null,
            audioPath: 'audio/$language/${r.slug}.$audioExt',
            wordType: 'core',
          ),
        );
      }
    }

    final out = <Item>[];
    int i = 0;
    while (i < tokens.length) {
      Item? matched;
      String? matchedDisplay;
      int consumed = 1;

      for (int span = math.min(4, tokens.length - i); span >= 1; span--) {
        final rawSpan = tokens.sublist(i, i + span).join(' ');
        final key = normalizeLangKey(rawSpan);
        if (key.isNotEmpty && localByLang.containsKey(key)) {
          matched = localByLang[key];
          matchedDisplay = rawSpan;
          consumed = span;
          break;
        }
      }

      if (matched != null && matchedDisplay != null) {
        out.add(matched.copyWith(
          labelOm: language == 'om' ? matchedDisplay : matched.labelOm,
          labelTi: language == 'ti' ? matchedDisplay : matched.labelTi,
        ));
      } else {
        final w = tokens[i];
        final cleanW = stripPunct(w).toLowerCase();
        final gramSlug = switch (language) {
          'om' => kOromoGrammarAudioSlug[cleanW],
          'ti' => kTigrignaGrammarAudioSlug[normalizeLangKey(w)],
          _ => null,
        };
        final audioExt = language == 'ti' ? 'wav' : 'mp3';
        out.add(Item(
          id: -96000 - (w.hashCode.abs() % 60000) - i,
          categoryId: -1,
          slug: gramSlug,
          labelAm: w,
          labelEn: w,
          labelOm: w,
          labelTi: w,
          audioPath: gramSlug != null ? 'audio/$language/$gramSlug.$audioExt' : null,
          wordType: 'core',
        ));
      }
      i += consumed;
    }
    return out;
  }

  static const Map<String, String> _bodyAccusative1sg = {
    'ራስ': 'ራሴን',
    'ሆድ': 'ሆዴን',
    'ጥርስ': 'ጥርሴን',
    'እጅ': 'እጄን',
    'እግር': 'እግሬን',
    'አፍ': 'አፌን',
    'አፍንጫ': 'አፍንጫዬን',
    'ዐይን': 'ዐይኔን',
    'ጆሮ': 'ጆሮዬን',
    'ክንድ': 'ክንዴን',
    'ጣት': 'ጣቴን',
    'ጉልበት': 'ጉልበቴን',
    'ጀርባ': 'ጀርባዬን',
    'ደረት': 'ደረቴን',
    'አንገት': 'አንገቴን',
    'ፊት': 'ፊቴን',
    'ትከሻ': 'ትከሻዬን',
    'የእግር ጣት': 'የእግር ጣቴን',
    'ምላስ': 'ምላሴን',
    'ክርን': 'ክርኔን',
  };

  /// Returns curated, grammatically verified Amharic sentences from
  /// [kBundledSentenceAudio] for the most recently tapped word in [currentMessage],
  /// or for [activeCategorySlug] when [currentMessage] is empty.
  /// No random word combining is performed.
  static List<PredictedSentence> predictSentences({
    required List<Item> currentMessage,
    required List<Item> allAvailableItems,
    String? activeCategorySlug,
    String language = 'am',
    int limit = 4,
  }) {
    if (limit <= 0) return const [];

    final byLabel = <String, Item>{};
    final byEnLower = <String, Item>{};
    for (final item in allAvailableItems) {
      byLabel.putIfAbsent(item.labelAm.trim(), () => item);
      final cleanEn = _cleanItemEn(item).toLowerCase();
      if (cleanEn.isNotEmpty) {
        byEnLower.putIfAbsent(cleanEn, () => item);
      }
    }

    const categoryStarters = <String, List<String>>{
      'food': [
        'ውሃ እፈልጋለሁ',
        'እንጀራ መብላት እፈልጋለሁ',
        'ወተት መጠጣት እፈልጋለሁ',
        'ዳቦ እፈልጋለሁ',
      ],
      'places': [
        'ወደ መጸዳጃ ቤት መሄድ እፈልጋለሁ',
        'ወደ ቤት መሄድ እፈልጋለሁ',
        'ወደ ትምህርት ቤት መሄድ እፈልጋለሁ',
        'ወደ ሆስፒታል መሄድ እፈልጋለሁ',
      ],
      'feelings': [
        'ራበኝ እንጀራ መብላት እፈልጋለሁ',
        'ጠማኝ ውሃ እፈልጋለሁ',
        'ደከመኝ መተኛት እፈልጋለሁ',
        'በጣም ደስ አለኝ',
      ],
      'body': [
        'ራሴን አመመኝ',
        'ሆዴን አመመኝ',
        'ትኩሳት አለኝ',
        'ህመም አለኝ',
      ],
      'people': [
        'እናቴን እፈልጋለሁ',
        'አባቴን እፈልጋለሁ',
        'ወንድሜን እፈልጋለሁ',
        'እህቴን እፈልጋለሁ',
      ],
      'animals': [
        'ውሻ አየሁ',
        'ድመት እወዳለሁ',
        'ላም አየሁ',
        'ወፍ አየሁ',
      ],
      'actions': [
        'መጫወት እፈልጋለሁ',
        'መሮጥ እፈልጋለሁ',
        'ማንበብ እፈልጋለሁ',
        'መጻፍ እፈልጋለሁ',
      ],
      'objects': [
        'ጫማ እፈልጋለሁ',
        'ሹራብ እፈልጋለሁ',
        'እስኪብርቶ እፈልጋለሁ',
        'መጽሐፍ እፈልጋለሁ',
      ],
      'greetings': [
        'ሰላም ደህና ነህ',
        'ደህና ነኝ አመሰግናለሁ',
        'በጣም አመሰግናለሁ',
        'አመሰግናለሁ ደህና ሁን',
      ],
    };
    const defaultStarters = <String>[
      'ውሃ እፈልጋለሁ',
      'እንጀራ መብላት እፈልጋለሁ',
      'ወደ መጸዳጃ ቤት መሄድ እፈልጋለሁ',
      'እባክህ እርዳኝ',
      'ደህና ነኝ አመሰግናለሁ',
    ];

    final matchedTexts = <String>[];

    if (currentMessage.isEmpty) {
      final starterSentences =
          categoryStarters[activeCategorySlug] ?? defaultStarters;

      for (final s in starterSentences) {
        if (kBundledSentenceAudio.containsKey(s)) {
          matchedTexts.add(s);
        }
      }

      // If still under limit for a category, match sentences containing items from that category
      if (matchedTexts.length < limit &&
          activeCategorySlug != null &&
          activeCategorySlug != 'home') {
        const slugToWordType = <String, String>{
          'places': 'place',
          'feelings': 'feeling',
          'people': 'person',
          'animals': 'animal',
          'objects': 'object',
          'greetings': 'greeting',
          'actions': 'verb',
          'food': 'food',
          'body': 'body',
        };
        final targetType = slugToWordType[activeCategorySlug];
        if (targetType != null) {
          final catLabels = allAvailableItems
              .where((it) => it.wordType == targetType)
              .map((it) => it.labelAm.trim())
              .toSet();
          for (final sentence in kBundledSentenceAudio.keys) {
            if (matchedTexts.contains(sentence)) continue;
            final words = sentence.split(' ');
            if (catLabels.any((l) => words.contains(l))) {
              matchedTexts.add(sentence);
              if (matchedTexts.length >= limit) break;
            }
          }
        }
      }
    } else {
      final currentAmText = currentMessage
          .map((e) => e.labelAm.trim())
          .where((e) => e.isNotEmpty)
          .join(' ');
      final currentEnText = currentMessage
          .map((e) => e.primaryLabel('en').trim())
          .where((e) => e.isNotEmpty)
          .join(' ');
      final matchedBundledAm = kBundledSentenceAudio.containsKey(currentAmText)
          ? currentAmText
          : _enToAmMap[_normalizeEnKey(currentEnText)];

      final last = currentMessage.last;
      final word = last.labelAm.trim();
      final role = _effectiveRole(last);
      final tags = _effectiveSemanticTags(last);

      // Curated natural starters when user taps subject pronouns or core SVO verbs
      const coreVerbStarters = <String, List<String>>{
        'እኔ': [
          'ውሃ እፈልጋለሁ',
          'እንጀራ መብላት እፈልጋለሁ',
          'ወደ መጸዳጃ ቤት መሄድ እፈልጋለሁ',
          'ደህና ነኝ አመሰግናለሁ',
        ],
        'እፈልጋለሁ': [
          'ውሃ እፈልጋለሁ',
          'እንጀራ መብላት እፈልጋለሁ',
          'ወደ መጸዳጃ ቤት መሄድ እፈልጋለሁ',
          'ዳቦ እፈልጋለሁ',
        ],
        'ጠጣሁ': [
          'ውሃ ጠጣሁ',
          'ወተት ጠጣሁ',
          'ጭማቂ ጠጣሁ',
          'ሻይ ጠጣሁ',
        ],
        'በላሁ': [
          'እንጀራ በላሁ',
          'ዳቦ በላሁ',
          'ሙዝ በላሁ',
          'ሩዝ በላሁ',
        ],
        'ሄድኩኝ': [
          'ወደ መጸዳጃ ቤት ሄድኩኝ',
          'ወደ ቤት ሄድኩኝ',
          'ወደ ትምህርት ቤት ሄድኩኝ',
          'ወደ መጫወቻ ቦታ ሄድኩኝ',
        ],
        'መሄድ': [
          'ወደ መጸዳጃ ቤት መሄድ እፈልጋለሁ',
          'ወደ ቤት መሄድ እፈልጋለሁ',
          'ወደ ትምህርት ቤት መሄድ እፈልጋለሁ',
          'ወደ ሆስፒታል መሄድ እፈልጋለሁ',
        ],
        'እባክህ': [
          'እባክህ እርዳኝ',
          'እባክህ ውሃ ስጠኝ',
          'እባክህ እንጀራ ስጠኝ',
          'እባክህ ዳቦ ስጠኝ',
        ],
        'እርዳኝ': [
          'እባክህ እርዳኝ',
          'አመመኝ እባክህ እርዳኝ',
          'ህመም አለኝ እባክህ እርዳኝ',
          'ፈራሁኝ እባክህ እርዳኝ',
        ],
        'እርዳኝ!': [
          'እባክህ እርዳኝ',
          'አመመኝ እባክህ እርዳኝ',
          'ህመም አለኝ እባክህ እርዳኝ',
          'ፈራሁኝ እባክህ እርዳኝ',
        ],
        'አዎ': [
          'ደህና ነኝ አመሰግናለሁ',
          'ውሃ እፈልጋለሁ',
          'እንጀራ መብላት እፈልጋለሁ',
          'ወደ ቤት መሄድ እፈልጋለሁ',
        ],
        'አይ': [
          'ለምን አይሆንም',
          'መርፌ አልፈልግም',
          'ለምን ነው',
          'ምን ተፈጠረ',
        ],
        'አይደለም': [
          'ለምን አይሆንም',
          'መርፌ አልፈልግም',
          'ለምን ነው',
          'ምን ተፈጠረ',
        ],
        'አልወደድኩም': [
          'መርፌ አልፈልግም',
          'ለምን አይሆንም',
          'በጣም ተጨነኩ',
          'ወደ ቤት መሄድ እፈልጋለሁ',
        ],
        'እሺ': [
          'ደህና ነኝ አመሰግናለሁ',
          'በጣም አመሰግናለሁ',
          'መጫወት እፈልጋለሁ',
          'ውሃ እፈልጋለሁ',
        ],
        'ጥሩ': [
          'በጣም ደስ አለኝ',
          'ደህና ነኝ አመሰግናለሁ',
          'በጣም አመሰግናለሁ',
          'ላም ቆንጆ ነው',
        ],
        'መጥፎ': [
          'ህመም አለኝ እባክህ እርዳኝ',
          'በጣም አመመኝ',
          'በጣም ተጨነኩ',
          'አመመኝ እባክህ እርዳኝ',
        ],
        'አልገባኝም': [
          'እባክህ እርዳኝ',
          'ለምን ነው',
          'ለምን አይሆንም',
          'ምን ተፈጠረ',
        ],
        'ተጨማሪ': [
          'ውሃ እፈልጋለሁ',
          'እንጀራ እፈልጋለሁ',
          'ዳቦ እፈልጋለሁ',
          'መጫወት እፈልጋለሁ',
        ],
        'እንደገና': [
          'መጫወት እፈልጋለሁ',
          'ውሃ መጠጣት እፈልጋለሁ',
          'እንጀራ መብላት እፈልጋለሁ',
          'ውሃ እፈልጋለሁ',
        ],
        'ሁሉም': [
          'ውሃ እና እንጀራ እፈልጋለሁ',
          'እንጀራ መብላት እፈልጋለሁ',
          'ውሃ መጠጣት እፈልጋለሁ',
          'አሁን መጫወት እፈልጋለሁ',
        ],
        'ተውኩኝ': [
          'መርፌ አልፈልግም',
          'ወደ ቤት መሄድ እፈልጋለሁ',
          'ደከመኝ መተኛት እፈልጋለሁ',
          'ደህና ነኝ አመሰግናለሁ',
        ],
        'ተቀበልኩ': [
          'በጣም አመሰግናለሁ',
          'ደህና ነኝ አመሰግናለሁ',
          'ውሃ ጠጣሁ',
          'እንጀራ በላሁ',
        ],
        'አስቀመጥኩ': [
          'ውሃ ጠጣሁ',
          'እንጀራ በላሁ',
          'መጽሐፍ እፈልጋለሁ',
          'ወደ ቤት መሄድ እፈልጋለሁ',
        ],
        'ጨረስኩ': [
          'ውሃ ጠጣሁ',
          'እንጀራ በላሁ',
          'ደህና ነኝ አመሰግናለሁ',
          'ደከመኝ መተኛት እፈልጋለሁ',
        ],
        'ተጫወትኩ': [
          'መጫወት እፈልጋለሁ',
          'መጫወት ወደድኩ',
          'አሁን መጫወት እፈልጋለሁ',
          'ወደ መጫወቻ ቦታ መሄድ እፈልጋለሁ',
        ],
        'ተኛሁ': [
          'ደከመኝ መተኛት እፈልጋለሁ',
          'እንቅልፌ መጣ መተኛት እፈልጋለሁ',
          'ወደ ቤት መሄድ እፈልጋለሁ',
          'ደህና ነኝ አመሰግናለሁ',
        ],
        'ረዳሁ': [
          'መርዳት እፈልጋለሁ',
          'መርዳት ወደድኩ',
          'አሁን መርዳት እፈልጋለሁ',
          'እባክህ እርዳኝ',
        ],
        'ሰጠሁ': [
          'መስጠት እፈልጋለሁ',
          'መስጠት ወደድኩ',
          'አሁን መስጠት እፈልጋለሁ',
          'እባክህ ውሃ ስጠኝ',
        ],
        'ጠበቅሁ': [
          'መጠበቅ እፈልጋለሁ',
          'መጠበቅ ወደድኩ',
          'አሁን መጠበቅ እፈልጋለሁ',
          'መቼ እንሄዳለን',
        ],
        'ክፈት': [
          'መክፈት እፈልጋለሁ',
          'መክፈት ወደድኩ',
          'አሁን መክፈት እፈልጋለሁ',
          'በር አየሁ',
        ],
        'ዝጋ': [
          'መዝጋት እፈልጋለሁ',
          'መዝጋት ወደድኩ',
          'አሁን መዝጋት እፈልጋለሁ',
          'በር አየሁ',
        ],
        'ቁጭ ብያለሁ': [
          'መቀመጥ እፈልጋለሁ',
          'መቀመጥ ወደድኩ',
          'አሁን መቀመጥ እፈልጋለሁ',
          'ወንበር እፈልጋለሁ',
        ],
        'ቁም': [
          'መቆም እፈልጋለሁ',
          'መቆም ወደድኩ',
          'አሁን መቆም እፈልጋለሁ',
          'ለምን አይሆንም',
        ],
        'መጣሁ': [
          'ልጅ መጣ',
          'ማን መጣ',
          'ደህና ነኝ አመሰግናለሁ',
          'ውሃ እፈልጋለሁ',
        ],
        'ወደቅኩኝ': [
          'አመመኝ እባክህ እርዳኝ',
          'ህመም አለኝ እባክህ እርዳኝ',
          'እግሬን አመመኝ',
          'ራሴን አመመኝ',
        ],
        'ቅድም': [
          'ውሃ ጠጣሁ',
          'እንጀራ በላሁ',
          'ወደ ቤት ሄድኩኝ',
          'ወደ ትምህርት ቤት ሄድኩኝ',
        ],
        'ትላንት': [
          'ውሃ ጠጣሁ',
          'እንጀራ በላሁ',
          'ወደ ቤት ሄድኩኝ',
          'ወደ ትምህርት ቤት ሄድኩኝ',
        ],
        'ነገ': [
          'መቼ እንሄዳለን',
          'ወደ ትምህርት ቤት መሄድ እፈልጋለሁ',
          'ወደ መናፈሻ መሄድ እፈልጋለሁ',
          'አመሰግናለሁ ደህና ሁን',
        ],
        'ዛሬ ማታ': [
          'ዛሬ ደስ አለኝ',
          'ደከመኝ መተኛት እፈልጋለሁ',
          'እንቅልፌ መጣ መተኛት እፈልጋለሁ',
          'ወደ ቤት መሄድ እፈልጋለሁ',
        ],
        'በቅርቡ': [
          'መቼ እንሄዳለን',
          'ወደ ቤት መሄድ እፈልጋለሁ',
          'ውሃ እፈልጋለሁ',
          'እንጀራ መብላት እፈልጋለሁ',
        ],
      };

      if (matchedBundledAm == null && coreVerbStarters.containsKey(word)) {
        for (final s in coreVerbStarters[word]!) {
          if (kBundledSentenceAudio.containsKey(s) && !matchedTexts.contains(s)) {
            matchedTexts.add(s);
          }
        }
      }

      // Build exact search tokens for this category word (no combining with prior words)
      final tokens = <String>{};
      if (matchedBundledAm != null) {
        final amParts = matchedBundledAm.split(' ');
        final firstToken = amParts.first.trim();
        if (firstToken == 'ወደ' && amParts.length > 1) {
          tokens.add(amParts[1].trim());
        } else if (firstToken == 'እባክህ' && amParts.length > 1) {
          tokens.add(amParts[1].trim());
        } else if (firstToken.isNotEmpty) {
          tokens.add(firstToken);
        }
      } else {
        tokens.add(word);
      }

      if (tags.contains('body') && _bodyAccusative1sg.containsKey(word)) {
        tokens.add(_bodyAccusative1sg[word]!);
      }
      if (tags.contains('person')) {
        tokens.add('$wordን');
      }

      // 1) Prioritize sentences starting with the tapped word (or ወደ <word>)
      final primaryMatches = <String>[];
      final secondaryMatches = <String>[];

      for (final sentence in kBundledSentenceAudio.keys) {
        if (matchedTexts.contains(sentence)) continue;
        final words = sentence.split(' ');
        final startsPrimary = tokens.any((t) =>
            sentence.startsWith('$t ') ||
            sentence.startsWith('ወደ $t ') ||
            sentence == t);
        if (startsPrimary) {
          // Skip multi-item "X እና Y" unless explicitly matched
          if (!sentence.contains(' እና ')) {
            primaryMatches.add(sentence);
          } else {
            secondaryMatches.add(sentence);
          }
          continue;
        }

        final hasMatch = tokens.any((t) {
          if (t.contains(' ')) {
            return sentence == t ||
                sentence.startsWith('$t ') ||
                sentence.endsWith(' $t') ||
                sentence.contains(' $t ');
          }
          return words.contains(t);
        });
        if (hasMatch) {
          if (role == 'question' && !sentence.startsWith(word) && word != 'የት') {
            continue;
          }
          secondaryMatches.add(sentence);
        }
      }

      for (final s in [...primaryMatches, ...secondaryMatches]) {
        if (matchedTexts.length >= limit) break;
        if (!matchedTexts.contains(s)) matchedTexts.add(s);
      }

      // If still under limit, try conjugated/infinitive related forms (e.g. ተኛሁ -> መተኛት)
      if (matchedTexts.length < limit) {
        final relatedTokens = <String>{};
        for (final form in last.relatedForms) {
          final amForm = (form['am'] ?? '')
              .replaceAll(RegExp(r'\s*\([^)]*\)'), '')
              .trim();
          if (amForm.isNotEmpty && amForm != word) {
            relatedTokens.add(amForm);
          }
        }
        if (relatedTokens.isNotEmpty) {
          for (final sentence in kBundledSentenceAudio.keys) {
            if (matchedTexts.length >= limit) break;
            if (matchedTexts.contains(sentence)) continue;
            final words = sentence.split(' ');
            if (relatedTokens.any(
                (t) => t.contains(' ') ? sentence.contains(t) : words.contains(t))) {
              matchedTexts.add(sentence);
            }
          }
        }
      }

      // For greetings or unmatched words, fill from earlier message words or category/core starters
      if (matchedTexts.isEmpty && last.wordType == 'greeting') {
        for (final s in categoryStarters['greetings']!) {
          if (kBundledSentenceAudio.containsKey(s) &&
              !matchedTexts.contains(s)) {
            matchedTexts.add(s);
          }
        }
      }
      if (matchedTexts.isEmpty && currentMessage.length > 1) {
        for (final prev in currentMessage.reversed.skip(1)) {
          final prevWord = prev.labelAm.trim();
          if (prevWord.isEmpty) continue;
          for (final sentence in kBundledSentenceAudio.keys) {
            if (matchedTexts.length >= limit) break;
            if (matchedTexts.contains(sentence)) continue;
            if (sentence.split(' ').contains(prevWord)) {
              matchedTexts.add(sentence);
            }
          }
          if (matchedTexts.isNotEmpty) break;
        }
      }
      if (matchedTexts.isEmpty) {
        final fallbackList =
            categoryStarters[activeCategorySlug] ?? defaultStarters;
        for (final s in fallbackList) {
          if (matchedTexts.length >= limit) break;
          if (kBundledSentenceAudio.containsKey(s) &&
              !matchedTexts.contains(s)) {
            matchedTexts.add(s);
          }
        }
      }
    }

    final results = <PredictedSentence>[];
    for (final text in matchedTexts.take(limit)) {
      final built = _buildSentence(text.split(' '), byLabel, byEnLower);
      if (built != null) {
        results.add(built);
      }
    }
    return results;
  }
}
