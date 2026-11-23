import 'dart:math' as math;

import '../data/models.dart';
import 'bundled_sentences.dart';

class PredictedSentence {
  const PredictedSentence({
    required this.textAm,
    required this.items,
    this.audioPath,
  });

  final String textAm;
  final List<Item> items;
  final String? audioPath;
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

      // 3. Amharic SOV clause-position grammar
      if (currentMessage.isEmpty) {
        if (role == 'pronoun' || role == 'core' || role == 'question') {
          score += 20;
        }
        if (candidate.isQuickAccess) score += 10;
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

  /// Looks up a pre-recorded single-clip Amharic sentence audio asset if bundled.
  static String? sentenceAudioPathFor(String textAm) {
    final normalized = textAm
        .replaceAll('?', '')
        .replaceAll('!', '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return kBundledSentenceAudio[normalized];
  }

  /// Resolves a list of Amharic word labels into [Item]s from [byLabel],
  /// attaching bundled grammar audio paths for connectors/conjugations.
  static PredictedSentence? _buildSentence(
    List<String> labels,
    Map<String, Item> byLabel,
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
    return PredictedSentence(
      textAm: textAm,
      items: resolved,
      audioPath: sentenceAudioPathFor(textAm),
    );
  }

  static const Set<String> _femininePersonLabels = {
    'እናቴ',
    'እህቴ',
    'አክስቴ',
    'ቤት አያቴ',
    'ሴት ልጅ',
  };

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
    int limit = 4,
  }) {
    if (limit <= 0) return const [];

    final byLabel = <String, Item>{};
    for (final item in allAvailableItems) {
      byLabel.putIfAbsent(item.labelAm.trim(), () => item);
    }

    final matchedTexts = <String>[];

    if (currentMessage.isEmpty) {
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

      final starterSentences = categoryStarters[activeCategorySlug] ??
          const [
            'ውሃ እፈልጋለሁ',
            'እንጀራ መብላት እፈልጋለሁ',
            'ወደ መጸዳጃ ቤት መሄድ እፈልጋለሁ',
            'እባክህ እርዳኝ',
            'ደህና ነኝ አመሰግናለሁ',
          ];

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
      final currentText = currentMessage
          .map((e) => e.labelAm.trim())
          .where((e) => e.isNotEmpty)
          .join(' ');
      final last = currentMessage.last;
      final word = last.labelAm.trim();
      final role = _effectiveRole(last);
      final tags = _effectiveSemanticTags(last);

      // Build exact search tokens for this category word (no combining with prior words)
      final tokens = <String>{};
      if (kBundledSentenceAudio.containsKey(currentText)) {
        final firstToken = currentMessage.first.labelAm.trim();
        if (firstToken == 'ወደ' && currentMessage.length > 1) {
          tokens.add(currentMessage[1].labelAm.trim());
        } else if (firstToken == 'እባክህ' && currentMessage.length > 1) {
          tokens.add(currentMessage[1].labelAm.trim());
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
        tokens.add('${word}ን');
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
    }

    final results = <PredictedSentence>[];
    for (final text in matchedTexts.take(limit)) {
      final built = _buildSentence(text.split(' '), byLabel);
      if (built != null) {
        results.add(built);
      }
    }
    return results;
  }
}
