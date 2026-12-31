import '../data/models.dart';
import '../data/tile_repository.dart';
import 'bundled_sentences.dart';
import 'bundled_sentences_en.dart';
import 'bundled_sentences_i18n.dart';

/// Supported communicator language codes in display order.
const List<String> kCommunicatorLanguages = <String>['en', 'am', 'om', 'ti'];

/// Result of applying grammar templates and overrides to a [CommunicationTile].
class BuiltSentence {
  const BuiltSentence({
    required this.language,
    required this.text,
    this.amharicText,
    this.bundledSentRelativePath,
    required this.templateType,
    this.usedOverride = false,
  });

  /// Active language code (`en`, `am`, `om`, `ti`).
  final String language;

  /// Spoken / displayed sentence in [language].
  final String text;

  /// Corresponding Amharic sentence used to resolve `sent_<hash>` clips.
  final String? amharicText;

  /// Relative asset path under `assets/` (e.g. `audio/en/sent_069bbd8b.mp3`),
  /// or `null` for custom words or sentences without a bundled `sent_*` entry.
  final String? bundledSentRelativePath;

  /// Normalized template type (`request`, `need`, `action`, `feeling`, `pain`,
  /// `place`, `response`).
  final String templateType;

  /// Whether [text] came from an explicit per-language `sentence_override`.
  final bool usedOverride;
}

/// Outcome of resolving a [CommunicationTile] within a [CommunicationIntention].
class ResolvedExpression {
  const ResolvedExpression._({
    required this.isAvailable,
    this.unavailableReason,
    required this.intention,
    required this.tile,
    this.sentence,
    this.explicitAudioPath,
    required this.source,
  });

  const ResolvedExpression.available({
    required CommunicationIntention intention,
    required CommunicationTile tile,
    required BuiltSentence sentence,
    String? explicitAudioPath,
    required String source,
  }) : this._(
          isAvailable: true,
          intention: intention,
          tile: tile,
          sentence: sentence,
          explicitAudioPath: explicitAudioPath,
          source: source,
        );

  const ResolvedExpression.unavailable({
    required CommunicationIntention intention,
    required CommunicationTile tile,
    required String unavailableReason,
  }) : this._(
          isAvailable: false,
          unavailableReason: unavailableReason,
          intention: intention,
          tile: tile,
          source: 'unavailable',
        );

  final bool isAvailable;
  final String? unavailableReason;
  final CommunicationIntention intention;
  final CommunicationTile tile;
  final BuiltSentence? sentence;
  final String? explicitAudioPath;

  /// `'context_expression'`, `'bundled_sentence'`, `'approved_template'`,
  /// `'direct_expression'`, or `'unavailable'`.
  final String source;
}

/// Builds grammatical sentences across English, Amharic, Afaan Oromoo, and
/// Tigrigna from communication tiles or custom-word inputs, and resolves matching
/// bundled `sent_<hash>` audio clip paths when available.
class SentenceBuilder {
  const SentenceBuilder();

  static const Set<String> _irregularEnglishPlurals = <String>{
    'teeth',
    'feet',
    'children',
    'people',
    'men',
    'women',
    'clothes',
    'pants',
    'shorts',
    'shoes',
    'glasses',
    'scissors',
    'water',
    'milk',
    'juice',
    'tea',
    'coffee',
    'bread',
    'injera',
    'rice',
    'soup',
    'medicine',
    'help',
    'music',
    'money',
    'homework',
    'sleep',
  };

  /// Amharic body-part labels mapped to the 1st-person possessive accusative
  /// stem used in bundled pain recordings (`<stem> አመመኝ`).
  static const Map<String, String> _amharicBodyPainStems = <String, String>{
    'ሆድ': 'ሆዴን',
    'ምላስ': 'ምላሴን',
    'ራስ': 'ራሴን',
    'ትከሻ': 'ትከሻዬን',
    'አንገት': 'አንገቴን',
    'አፍ': 'አፌን',
    'አፍንጫ': 'አፍንጫዬን',
    'እጅ': 'እጄን',
    'እግር': 'እግሬን',
    'ክርን': 'ክርኔን',
    'ክንድ': 'ክንዴን',
    'ዐይን': 'ዐይኔን',
    'ዓይን': 'ዐይኔን',
    'የእግር ጣት': 'የእግር ጣቴን',
    'ደረት': 'ደረቴን',
    'ጀርባ': 'ጀርባዬን',
    'ጆሮ': 'ጆሮዬን',
    'ጉልበት': 'ጉልበቴን',
    'ጣት': 'ጣቴን',
    'ጥርስ': 'ጥርሴን',
    'ፀጉር': 'ፀጉር',
    'ፊት': 'ፊቴን',
  };

  /// Additional Amharic accusative forms for personal kinship nouns when used in
  /// `request` templates (`እናቴ` -> `እናቴን`).
  static const Map<String, String> _amharicPeopleAccusative = <String, String>{
    'እናት': 'እናቴን',
    'አባት': 'አባቴን',
    'እህት': 'እህቴን',
    'ወንድም': 'ወንድሜን',
    'አጎት': 'አጎቴን',
    'አክስት': 'አክስቴን',
    'ቤተሰብ': 'ቤተሰቤን',
    'ሴት አያቴ': 'ሴት አያቴን',
    'ወንድ አያቴ': 'ወንድ አያቴን',
    'ህፃን ሆኜ': 'ልጅን',
    'የአጎቴ ልጅ': 'የአጎቴን ልጅ',
    'የአክስቴ ልጅ': 'የአክስቴን ልጅ',
    'የክፍል ጓደኛ': 'ጓደኛዬን',
  };

  static Map<String, String>? _normalizedAmSentCache;
  static Map<String, String>? _normalizedAmKeyCache;

  static Map<String, String> get _normalizedAmSentMap =>
      _normalizedAmSentCache ??= <String, String>{
        for (final entry in kBundledSentenceAudio.entries)
          _normalizeLookupKey(entry.key): entry.value,
      };

  static Map<String, String> get _normalizedAmKeyMap =>
      _normalizedAmKeyCache ??= <String, String>{
        for (final key in kBundledSentenceAudio.keys)
          _normalizeLookupKey(key): key,
      };

  static final Map<String, Map<String, String>> _amKeyByText = {};

  /// The Amharic key of the bundled sentence that reads [text] in [lang].
  static String? _amKeyForText(String text, String lang) {
    final map = _amKeyByText.putIfAbsent(lang, () {
      final out = <String, String>{};
      for (final key in kBundledSentenceAudio.keys) {
        final t = _bundledTextForLanguage(key, lang);
        if (t != null) out.putIfAbsent(_normalizeLookupKey(t), () => key);
      }
      return out;
    });
    return map[_normalizeLookupKey(text)];
  }

  static const Set<String> _questionEntityCommCategories = <String>{
    'places',
    'people',
    'things',
    'requests_food',
    'requests_drink',
    'requests_objects',
    'requests_animals',
  };

  static const Set<String> _questionEntityWordTypes = <String>{
    'place',
    'person',
    'people',
    'object',
    'animal',
    'food',
  };

  static const Set<String> _preferenceCommCategories = <String>{
    'people',
    'places',
    'things',
    'requests_food',
    'requests_drink',
    'requests_objects',
    'requests_animals',
  };

  static const Set<String> _preferenceWordTypes = <String>{
    'person',
    'people',
    'animal',
    'object',
    'place',
  };

  /// Resolves a contextual expression for [tile] within [intention] and [language].
  ///
  /// Never invents translations or fabricates missing content; returns
  /// [ResolvedExpression.unavailable] when no approved expression exists.
  ResolvedExpression resolveForIntention(
    CommunicationTile tile, {
    required CommunicationIntention intention,
    required String language,
    ContextExpression? contextExpression,
    String? requestMode,
  }) {
    final lang = _normalizeLanguage(language);

    // 1. Explicit stored ContextExpression for (tileKey, intention).
    if (contextExpression != null &&
        !(intention == CommunicationIntention.request &&
            requestMode == 'give_me')) {
      final ctxText = contextExpression.textFor(lang);
      if (ctxText != null) {
        final amCtx = contextExpression.textFor('am');
        final explicitAudio = contextExpression.audioFor(lang);
        final bundledPath = (explicitAudio == null && !tile.isCustom && amCtx != null)
            ? _resolveBundledSentPath(
                amSentence: amCtx,
                language: lang,
                templateType: intention.key,
              )
            : null;
        return ResolvedExpression.available(
          intention: intention,
          tile: tile,
          explicitAudioPath: explicitAudio,
          source: 'context_expression',
          sentence: BuiltSentence(
            language: lang,
            text: ctxText,
            amharicText: amCtx,
            bundledSentRelativePath: bundledPath,
            templateType: intention.key,
            usedOverride: true,
          ),
        );
      }
    }

    // 2. Greeting & Response: direct existing expression in active language.
    if (intention == CommunicationIntention.greeting ||
        intention == CommunicationIntention.response) {
      final exact = tile.sentenceOverrideFor(lang) ?? tile.labelForExact(lang);
      if (exact == null || exact.trim().isEmpty) {
        return ResolvedExpression.unavailable(
          intention: intention,
          tile: tile,
          unavailableReason: 'missing_label_for_language',
        );
      }
      final amText = tile.sentenceOverrideFor('am') ?? tile.labelForExact('am');
      final bundledPath = (!tile.isCustom && amText != null)
          ? _resolveBundledSentPath(
              amSentence: amText,
              language: lang,
              templateType: 'response',
              amLabelFallback: tile.labelForExact('am'),
            )
          : null;
      return ResolvedExpression.available(
        intention: intention,
        tile: tile,
        source: 'direct_expression',
        sentence: BuiltSentence(
          language: lang,
          text: exact.trim(),
          amharicText: amText,
          bundledSentRelativePath: bundledPath,
          templateType: 'response',
          usedOverride: tile.sentenceOverrideFor(lang) != null,
        ),
      );
    }

    // 3. Request: use existing approved templates & sentence overrides, or
    //    `give_me` mode (`እባክህ X ስጠኝ` / "Please give me X").
    if (intention == CommunicationIntention.request) {
      if (requestMode == 'give_me') {
        if (!tile.isCustom) {
          final amLabel = tile.labelAm?.trim();
          if (amLabel != null && amLabel.isNotEmpty) {
            final candidateAm = 'እባክህ $amLabel ስጠኝ';
            final canonicalKey =
                _normalizedAmKeyMap[_normalizeLookupKey(candidateAm)];
            if (canonicalKey != null) {
              final text = _bundledTextForLanguage(canonicalKey, lang);
              if (text != null) {
                final bundledPath = _resolveBundledSentPath(
                  amSentence: canonicalKey,
                  language: lang,
                  templateType: 'give_me',
                );
                return ResolvedExpression.available(
                  intention: intention,
                  tile: tile,
                  source: 'bundled_sentence',
                  sentence: BuiltSentence(
                    language: lang,
                    text: text,
                    amharicText: canonicalKey,
                    bundledSentRelativePath: bundledPath,
                    templateType: 'give_me',
                  ),
                );
              }
            }
          }
          return ResolvedExpression.unavailable(
            intention: intention,
            tile: tile,
            unavailableReason: 'no_give_me_expression',
          );
        } else {
          final normalizedTpl = normalizeTemplateType(tile.templateType);
          if (!const {'request', 'need', 'give_me'}.contains(normalizedTpl)) {
            return ResolvedExpression.unavailable(
              intention: intention,
              tile: tile,
              unavailableReason: 'no_give_me_expression',
            );
          }
          final label = tile.labelForExact(lang)?.trim();
          if (label == null || label.isEmpty) {
            return ResolvedExpression.unavailable(
              intention: intention,
              tile: tile,
              unavailableReason: 'missing_label_for_language',
            );
          }
          final String text = switch (lang) {
            'en' =>
              'Please give me ${_englishNounPhrase(label, article: tile.articleFor('en'), isPlural: tile.isPluralFor('en'))}.',
            'om' => 'Maaloo $label naaf kenni',
            'ti' => 'በጃኻ $label ሃበኒ',
            _ => 'እባክህ $label ስጠኝ',
          };
          final amRaw = tile.labelAm?.trim();
          final amText = (amRaw != null && amRaw.isNotEmpty)
              ? 'እባክህ $amRaw ስጠኝ'
              : null;
          return ResolvedExpression.available(
            intention: intention,
            tile: tile,
            source: 'approved_template',
            sentence: BuiltSentence(
              language: lang,
              text: text,
              amharicText: amText,
              templateType: 'give_me',
            ),
          );
        }
      }

      final hasExact =
          tile.sentenceOverrideFor(lang) != null || tile.labelForExact(lang) != null;
      if (!hasExact) {
        return ResolvedExpression.unavailable(
          intention: intention,
          tile: tile,
          unavailableReason: 'missing_label_for_language',
        );
      }
      final built = build(tile, language: lang);
      final isAnimalTile = tile.wordType == 'animal' ||
          tile.communicatorCategory == 'requests_animals' ||
          tile.tileKey.startsWith('animals.');
      if (!tile.isCustom &&
          isAnimalTile &&
          built.bundledSentRelativePath == null) {
        return ResolvedExpression.unavailable(
          intention: intention,
          tile: tile,
          unavailableReason: 'no_request_expression',
        );
      }
      if (built.text.trim().isEmpty) {
        return ResolvedExpression.unavailable(
          intention: intention,
          tile: tile,
          unavailableReason: 'empty_built_sentence',
        );
      }
      return ResolvedExpression.available(
        intention: intention,
        tile: tile,
        sentence: built,
        source: built.bundledSentRelativePath != null
            ? 'bundled_sentence'
            : 'approved_template',
      );
    }

    final amLabel = tile.labelForExact('am');

    // 4. Question: bundled question recordings first, then approved Amharic 'የት ነው' for entities/places.
    if (intention == CommunicationIntention.question) {
      if (amLabel != null) {
        for (final candidateAm in <String>['$amLabel የት ነው', '$amLabel የት ነች']) {
          final canonicalKey = _normalizedAmKeyMap[_normalizeLookupKey(candidateAm)];
          if (canonicalKey != null) {
            final text = _bundledTextForLanguage(canonicalKey, lang);
            if (text != null) {
              final bundledPath = tile.isCustom
                  ? null
                  : _resolveBundledSentPath(
                      amSentence: canonicalKey,
                      language: lang,
                      templateType: 'question',
                    );
              return ResolvedExpression.available(
                intention: intention,
                tile: tile,
                source: 'bundled_sentence',
                sentence: BuiltSentence(
                  language: lang,
                  text: text,
                  amharicText: canonicalKey,
                  bundledSentRelativePath: bundledPath,
                  templateType: 'question',
                ),
              );
            }
          }
        }
        final isQuestionEntity =
            _questionEntityCommCategories.contains(tile.communicatorCategory) ||
                (tile.wordType != null &&
                    _questionEntityWordTypes.contains(tile.wordType)) ||
                tile.slug.startsWith('places.') ||
                tile.slug.startsWith('people.') ||
                tile.slug.startsWith('objects.') ||
                tile.slug.startsWith('animals.') ||
                tile.slug.startsWith('food.');
        if (lang == 'am' && isQuestionEntity) {
          final qAm = '$amLabel የት ነው';
          return ResolvedExpression.available(
            intention: intention,
            tile: tile,
            source: 'approved_template',
            sentence: BuiltSentence(
              language: lang,
              text: qAm,
              amharicText: qAm,
              templateType: 'question',
            ),
          );
        }
        final enLabel = tile.labelForExact('en');
        if (lang == 'en' &&
            isQuestionEntity &&
            enLabel != null &&
            enLabel.trim().isNotEmpty) {
          final qEn = 'Where is ${enLabel.trim().toLowerCase()}?';
          return ResolvedExpression.available(
            intention: intention,
            tile: tile,
            source: 'approved_template',
            sentence: BuiltSentence(
              language: lang,
              text: qEn,
              templateType: 'question',
            ),
          );
        }
      }
      return ResolvedExpression.unavailable(
        intention: intention,
        tile: tile,
        unavailableReason: 'no_question_expression',
      );
    }

    // 5. Preference: bundled preference recordings first, then approved Amharic 'እወዳለሁ' for people/animals/objects/places.
    if (amLabel != null) {
      final isPeopleTile = tile.communicatorCategory == 'people' ||
          tile.wordType == 'person' ||
          tile.wordType == 'people' ||
          tile.slug.startsWith('people.');
      final amTarget = isPeopleTile ? _amharicPersonObject(amLabel) : amLabel;
      final candidateAm = '$amTarget እወዳለሁ';
      final canonicalKey = _normalizedAmKeyMap[_normalizeLookupKey(candidateAm)];
      if (canonicalKey != null) {
        final text = _bundledTextForLanguage(canonicalKey, lang);
        if (text != null) {
          final bundledPath = tile.isCustom
              ? null
              : _resolveBundledSentPath(
                  amSentence: canonicalKey,
                  language: lang,
                  templateType: 'preference',
                );
          return ResolvedExpression.available(
            intention: intention,
            tile: tile,
            source: 'bundled_sentence',
            sentence: BuiltSentence(
              language: lang,
              text: text,
              amharicText: canonicalKey,
              bundledSentRelativePath: bundledPath,
              templateType: 'preference',
            ),
          );
        }
      }
      final isPreferenceEntity =
          _preferenceCommCategories.contains(tile.communicatorCategory) ||
              (tile.wordType != null &&
                  _preferenceWordTypes.contains(tile.wordType)) ||
              tile.slug.startsWith('people.') ||
              tile.slug.startsWith('animals.') ||
              tile.slug.startsWith('objects.') ||
              tile.slug.startsWith('places.');
      if (lang == 'am' && isPreferenceEntity) {
        return ResolvedExpression.available(
          intention: intention,
          tile: tile,
          source: 'approved_template',
          sentence: BuiltSentence(
            language: lang,
            text: candidateAm,
            amharicText: candidateAm,
            templateType: 'preference',
          ),
        );
      }
    }
    return ResolvedExpression.unavailable(
      intention: intention,
      tile: tile,
      unavailableReason: 'no_preference_expression',
    );
  }

  static String? _bundledTextForLanguage(String canonicalAmKey, String lang) {
    final raw = switch (lang) {
      'am' => canonicalAmKey,
      'en' => kBundledSentenceEn[canonicalAmKey],
      'om' => kBundledSentenceOm[canonicalAmKey],
      'ti' => kBundledSentenceTi[canonicalAmKey],
      _ => canonicalAmKey,
    };
    return (raw != null && raw.trim().isNotEmpty) ? raw.trim() : null;
  }

  /// Builds a sentence for [tile] in [language] (`en`, `am`, `om`, `ti`).
  BuiltSentence build(
    CommunicationTile tile, {
    required String language,
  }) {
    final lang = _normalizeLanguage(language);
    final template = normalizeTemplateType(tile.templateType);

    final overrideText = tile.sentenceOverrideFor(lang)?.trim();
    final String sentenceText;
    final bool usedOverride;
    if (overrideText != null && overrideText.isNotEmpty) {
      sentenceText = overrideText;
      usedOverride = true;
    } else {
      sentenceText = _applyTemplate(
        label: tile.displayLabel(lang),
        language: lang,
        templateType: template,
        article: tile.articleFor(lang),
        isPlural: tile.isPluralFor(lang),
        isPeopleTile: tile.communicatorCategory == 'people' ||
            tile.wordType == 'person' ||
            tile.wordType == 'people',
      );
      usedOverride = false;
    }

    // Build the corresponding Amharic sentence to resolve `sent_<hash>` keys.
    String? amSentence;
    String? bundledPath;
    if (!tile.isCustom) {
      final amOverride = tile.sentenceOverrideFor('am')?.trim();
      if (amOverride != null && amOverride.isNotEmpty) {
        amSentence = amOverride;
      } else if (lang == 'am') {
        amSentence = sentenceText;
      } else if ((tile.labelAm ?? '').trim().isNotEmpty) {
        amSentence = _applyTemplate(
          label: tile.labelAm!.trim(),
          language: 'am',
          templateType: template,
          article: tile.articleFor('am'),
          isPlural: tile.isPluralFor('am'),
          isPeopleTile: tile.communicatorCategory == 'people' ||
              tile.wordType == 'person' ||
              tile.wordType == 'people',
        );
      }

      if (amSentence != null && amSentence.isNotEmpty) {
        bundledPath = _resolveBundledSentPath(
          amSentence: amSentence,
          language: lang,
          templateType: template,
          amLabelFallback: tile.labelAm,
        );
      }

      // Amharic actions say "I sat" while the other languages still say
      // "I want to sit": find that recording by its own text.
      if (lang != 'am' && bundledPath == null && template == 'action') {
        final key = _amKeyForText(sentenceText, lang);
        if (key != null) {
          bundledPath = _resolveBundledSentPath(
            amSentence: key,
            language: lang,
            templateType: template,
          );
        }
      }
    }

    return BuiltSentence(
      language: lang,
      text: sentenceText,
      amharicText: amSentence,
      bundledSentRelativePath: bundledPath,
      templateType: template,
      usedOverride: usedOverride,
    );
  }

  /// Previews a single language sentence from an unsaved [CustomWordInput].
  BuiltSentence buildFromCustomInput(
    CustomWordInput input, {
    required String language,
  }) {
    final tile = CommunicationTile(
      tileKey: 'preview_${input.communicatorCategory}',
      slug: 'preview',
      labelEn: input.labelEn,
      labelAm: input.labelAm,
      labelOm: input.labelOm,
      labelTi: input.labelTi,
      imagePath: input.imagePath,
      audioByLang: {
        if (input.audioEn != null) 'en': input.audioEn!,
        if (input.audioAm != null) 'am': input.audioAm!,
        if (input.audioOm != null) 'om': input.audioOm!,
        if (input.audioTi != null) 'ti': input.audioTi!,
      },
      communicatorCategory: input.communicatorCategory,
      templateType: input.templateType,
      articleByLang: {
        'en': input.articleEn,
        'am': input.articleAm,
        'om': input.articleOm,
        'ti': input.articleTi,
      },
      isPluralByLang: {
        'en': input.isPluralEn,
        'am': input.isPluralAm,
        'om': input.isPluralOm,
        'ti': input.isPluralTi,
      },
      sentenceOverrideByLang: {
        if (input.sentenceOverrideEn != null) 'en': input.sentenceOverrideEn!,
        if (input.sentenceOverrideAm != null) 'am': input.sentenceOverrideAm!,
        if (input.sentenceOverrideOm != null) 'om': input.sentenceOverrideOm!,
        if (input.sentenceOverrideTi != null) 'ti': input.sentenceOverrideTi!,
      },
      isCustom: true,
      isHidden: input.isHidden,
    );
    return build(tile, language: language);
  }

  /// Generates live sentence previews in all 4 supported languages for [input].
  Map<String, BuiltSentence> previewAllLanguages(CustomWordInput input) {
    return <String, BuiltSentence>{
      for (final lang in kCommunicatorLanguages)
        lang: buildFromCustomInput(input, language: lang),
    };
  }

  /// Normalizes template names from seed JSON or caregiver forms.
  static String normalizeTemplateType(String? raw) {
    final clean = (raw ?? '').trim().toLowerCase();
    switch (clean) {
      case 'request':
      case 'give_me':
      case 'need':
      case 'action':
      case 'feeling':
      case 'pain':
      case 'place':
      case 'response':
      case 'greeting':
      case 'question':
      case 'preference':
        return clean;
      case 'speak_as_is':
      case 'speak as is':
        return 'response';
      default:
        return 'request';
    }
  }

  static String _normalizeLanguage(String raw) {
    final clean = raw.trim().toLowerCase();
    return kCommunicatorLanguages.contains(clean) ? clean : 'am';
  }

  static String _normalizeLookupKey(String input) {
    return input
        .trim()
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'[.!?።፣؟]+$'), '')
        .trim();
  }

  static String? _resolveBundledSentPath({
    required String amSentence,
    required String language,
    required String templateType,
    String? amLabelFallback,
  }) {
    String? amAsset = _normalizedAmSentMap[_normalizeLookupKey(amSentence)];
    if (amAsset == null &&
        templateType == 'response' &&
        amLabelFallback != null &&
        amLabelFallback.trim().isNotEmpty) {
      amAsset = _normalizedAmSentMap[_normalizeLookupKey(amLabelFallback)];
    }
    if (amAsset == null) return null;
    if (language == 'am') return amAsset;
    if (amAsset.startsWith('audio/am/')) {
      return 'audio/$language/${amAsset.substring(9)}';
    }
    return amAsset;
  }

  static String _applyTemplate({
    required String label,
    required String language,
    required String templateType,
    required String article,
    required bool isPlural,
    required bool isPeopleTile,
  }) {
    final clean = label.trim();
    if (clean.isEmpty) return '';

    switch (language) {
      case 'en':
        return _buildEnglish(
          label: clean,
          templateType: templateType,
          article: article,
          isPlural: isPlural,
        );
      case 'om':
        return _buildOromo(label: clean, templateType: templateType);
      case 'ti':
        return _buildTigrigna(label: clean, templateType: templateType);
      default:
        return _buildAmharic(
          label: clean,
          templateType: templateType,
          isPeopleTile: isPeopleTile,
        );
    }
  }

  static String _buildEnglish({
    required String label,
    required String templateType,
    required String article,
    required bool isPlural,
  }) {
    switch (templateType) {
      case 'response':
        return label;
      case 'request':
        final noun = _englishNounPhrase(
          label,
          article: article,
          isPlural: isPlural,
        );
        return 'I want $noun.';
      case 'need':
        final noun = _englishNounPhrase(
          label,
          article: article,
          isPlural: isPlural,
        );
        return 'I need $noun.';
      case 'action':
        var verb = _lowercaseLeading(label);
        if (verb.startsWith('to ')) {
          verb = verb.substring(3).trim();
        } else if (verb.startsWith('i want to ')) {
          return _ensurePeriod(label);
        }
        return 'I want to $verb.';
      case 'feeling':
        var adj = _lowercaseLeading(label);
        if (adj.startsWith('i feel ')) {
          return _ensurePeriod(label);
        }
        return 'I feel $adj.';
      case 'pain':
        final part = _englishBodyNoun(label, isPlural: isPlural);
        final isPluralSubject =
            isPlural || part == 'teeth' || part == 'feet';
        final verb = isPluralSubject ? 'hurt' : 'hurts';
        return 'My $part $verb.';
      case 'place':
        final placePhrase = _englishNounPhrase(
          label,
          article: article,
          isPlural: isPlural,
        );
        if (placePhrase == 'home') {
          return 'I want to go home.';
        }
        return 'I want to go to $placePhrase.';
      default:
        return 'I want ${_englishNounPhrase(label, article: article, isPlural: isPlural)}.';
    }
  }

  static String _buildAmharic({
    required String label,
    required String templateType,
    required bool isPeopleTile,
  }) {
    switch (templateType) {
      case 'response':
        return label;
      case 'request':
        final target = isPeopleTile ? _amharicPersonObject(label) : label;
        return '$target እፈልጋለሁ';
      case 'need':
        return '$label እፈልጋለሁ';
      case 'action':
        return '$label እፈልጋለሁ';
      case 'feeling':
        // The labels are whole statements already ("አፈርኩኝ"), as recorded.
        return label;
      case 'pain':
        final stem = _amharicBodyPainStems[label] ?? label;
        return '$stem አመመኝ';
      case 'place':
        if (label.startsWith('ወደ ')) {
          return '$label መሄድ እፈልጋለሁ';
        }
        return 'ወደ $label መሄድ እፈልጋለሁ';
      default:
        return '$label እፈልጋለሁ';
    }
  }

  static String _buildOromo({
    required String label,
    required String templateType,
  }) {
    switch (templateType) {
      case 'response':
        return label;
      case 'request':
      case 'give_me':
      case 'need':
      case 'action':
        return '$label nan barbaada';
      case 'feeling':
        return '$label natti dhaga\'ama';
      case 'pain':
        return '$label na dhukkube';
      case 'place':
        return '$label deemuu nan barbaada';
      default:
        return '$label nan barbaada';
    }
  }

  static String _buildTigrigna({
    required String label,
    required String templateType,
  }) {
    switch (templateType) {
      case 'response':
        return label;
      case 'request':
      case 'action':
        return '$label ይደሊ';
      case 'need':
        return '$label የድልየኒ';
      case 'feeling':
        return '$label ይስምዓኒ';
      case 'pain':
        return '$label ኣሕሚሙኒ';
      case 'place':
        return '$label ምኻድ ይደሊ';
      default:
        return '$label ይደሊ';
    }
  }

  static String _amharicPersonObject(String label) {
    final override = _amharicPeopleAccusative[label];
    if (override != null) return override;
    if (label.endsWith('ን')) return label;
    return '$labelን';
  }

  static String _englishNounPhrase(
    String raw, {
    required String article,
    required bool isPlural,
  }) {
    final lower = _lowercaseLeading(raw);
    if (lower.startsWith('my ') ||
        lower.startsWith('a ') ||
        lower.startsWith('an ') ||
        lower.startsWith('the ')) {
      return lower;
    }

    final noun = isPlural ? _pluralizeEnglish(lower) : lower;
    final normArticle = article.trim().toLowerCase();
    if (normArticle == 'the') {
      return 'the $noun';
    }
    if (!isPlural && (normArticle == 'a' || normArticle == 'an')) {
      return '$normArticle $noun';
    }
    return noun;
  }

  static String _englishBodyNoun(String raw, {required bool isPlural}) {
    final lower = _lowercaseLeading(raw);
    if (isPlural) return _pluralizeEnglish(lower);
    return lower;
  }

  static String _pluralizeEnglish(String noun) {
    final trimmed = noun.trim();
    if (trimmed.isEmpty) return trimmed;
    final lower = trimmed.toLowerCase();
    if (_irregularEnglishPlurals.contains(lower) || lower.endsWith('s')) {
      return trimmed;
    }
    if (RegExp(r'(s|x|z|ch|sh)$', caseSensitive: false).hasMatch(trimmed)) {
      return '${trimmed}es';
    }
    if (RegExp(r'[^aeiou]y$', caseSensitive: false).hasMatch(trimmed)) {
      return '${trimmed.substring(0, trimmed.length - 1)}ies';
    }
    return '${trimmed}s';
  }

  static String _lowercaseLeading(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return trimmed;
    if (trimmed == 'I' || trimmed.startsWith('I ')) return trimmed;
    return '${trimmed[0].toLowerCase()}${trimmed.substring(1)}';
  }

  static String _ensurePeriod(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return trimmed;
    if (trimmed.endsWith('.') || trimmed.endsWith('!') || trimmed.endsWith('?')) {
      return trimmed;
    }
    return '$trimmed.';
  }
}
