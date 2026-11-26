import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models.dart';
import '../providers.dart';
import '../services/bundled_sentences.dart';
import '../services/bundled_sentences_en.dart';
import '../services/bundled_sentences_i18n.dart';
import '../services/prediction_service.dart';

class SentencesPage extends ConsumerStatefulWidget {
  const SentencesPage({super.key});

  @override
  ConsumerState<SentencesPage> createState() => _SentencesPageState();
}

class _SentencesPageState extends ConsumerState<SentencesPage> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  String _selectedTopic = 'all';
  String? _playingSentence;

  static const List<({String id, String labelAm, String labelEn})> _topics = [
    (id: 'all', labelAm: 'ሁሉም', labelEn: 'All'),
    (id: 'food', labelAm: 'ምግብ/መጠጥ', labelEn: 'Food'),
    (id: 'place', labelAm: 'ቦታዎች', labelEn: 'Places'),
    (id: 'feeling', labelAm: 'ስሜቶች', labelEn: 'Feelings'),
    (id: 'body', labelAm: 'ሰውነት', labelEn: 'Body'),
    (id: 'person', labelAm: 'ሰዎች', labelEn: 'People'),
    (id: 'verb', labelAm: 'ተግባራት', labelEn: 'Actions'),
    (id: 'object', labelAm: 'እቃዎች', labelEn: 'Objects'),
    (id: 'animal', labelAm: 'እንስሳት', labelEn: 'Animals'),
    (id: 'question', labelAm: 'ጥያቄዎች', labelEn: 'Questions'),
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool _matchesTopic(String sentence, List<Item> allItems) {
    if (_selectedTopic == 'all') return true;
    if (_selectedTopic == 'question') {
      return sentence.startsWith('የት') ||
          sentence.startsWith('ምን') ||
          sentence.startsWith('መቼ') ||
          sentence.startsWith('ማን') ||
          sentence.startsWith('ለምን') ||
          sentence.startsWith('እንዴት') ||
          sentence.contains(' የት ');
    }
    if (_selectedTopic == 'place' && sentence.startsWith('ወደ ')) {
      return true;
    }
    if (_selectedTopic == 'body' &&
        (sentence.contains('አመመኝ') ||
            sentence.contains('ትኩሳት') ||
            sentence.contains('ህመም') ||
            sentence.contains('መርፌ') ||
            sentence.contains('ፋሻ'))) {
      return true;
    }

    for (final item in allItems) {
      if (item.wordType == _selectedTopic &&
          sentence.contains(item.labelAm.trim())) {
        return true;
      }
    }
    return false;
  }

  Future<void> _speakSentence(
    String textAm,
    String displayText,
    String audioPath,
    List<Item> allItems,
  ) async {
    HapticFeedback.lightImpact();
    final settings = ref.read(settingsProvider);
    final lang = settings.resolvedLanguage;
    final built = PredictionService.buildSentenceForAmharic(textAm, allItems);
    final fallbackItems = built?.itemsFor(lang) ?? const <Item>[];
    setState(() => _playingSentence = displayText);
    await ref.read(audioServiceProvider).speakSentence(
          displayText,
          audioPath: audioPath,
          fallbackItems: fallbackItems,
          gapMs: settings.clipGapMs,
        );
    if (mounted && _playingSentence == displayText) {
      setState(() => _playingSentence = null);
    }
  }

  void _useInMessageBar(
    String textAm,
    String? textEn,
    String? textOm,
    String? textTi,
    String audioPath,
    List<Item> allItems,
  ) {
    HapticFeedback.lightImpact();
    final settings = ref.read(settingsProvider);
    final lang = settings.resolvedLanguage;
    final built = PredictionService.buildSentenceForAmharic(textAm, allItems);
    final fallbackItems = built?.itemsFor(lang) ?? const <Item>[];
    final item = Item(
      id: -80000 - textAm.hashCode.abs() % 70000,
      categoryId: -1,
      labelAm: textAm,
      labelEn: textEn,
      labelOm: textOm,
      labelTi: textTi,
      ttsText: textAm,
      audioPath: audioPath,
      wordType: 'core',
    );
    ref.read(messageProvider.notifier).setItems(
          fallbackItems.isNotEmpty && (lang == 'om' || lang == 'ti')
              ? fallbackItems
              : [item],
        );
    ref.read(audioServiceProvider).speakSentence(
          item.primaryLabel(lang),
          audioPath: audioPath,
          fallbackItems: fallbackItems,
          gapMs: settings.clipGapMs,
        );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final lang = settings.resolvedLanguage;
    final allItems = ref.watch(allItemsProvider).valueOrNull ?? const <Item>[];
    final q = _query.trim().toLowerCase();

    final entries = kBundledSentenceAudio.entries.where((entry) {
      if (q.isNotEmpty) {
        final amMatch = entry.key.toLowerCase().contains(q);
        final enMatch = (kBundledSentenceEn[entry.key] ?? '').toLowerCase().contains(q);
        final omMatch = (kBundledSentenceOm[entry.key] ?? '').toLowerCase().contains(q);
        final tiMatch = (kBundledSentenceTi[entry.key] ?? '').toLowerCase().contains(q);
        if (!amMatch && !enMatch && !omMatch && !tiMatch) return false;
      }
      return _matchesTopic(entry.key, allItems);
    }).toList();

    final bgColor =
        settings.highContrast ? Colors.black : const Color(0xFFF8FAFC);
    final cardColor =
        settings.highContrast ? const Color(0xFF1A1A1A) : Colors.white;
    final textColor =
        settings.highContrast ? Colors.white : const Color(0xFF0F172A);

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        titleSpacing: 0,
        title: Padding(
          padding: const EdgeInsets.only(right: 12),
          child: Row(
            children: [
              const Text(
                'ዓረፍተ ነገሮች',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: SizedBox(
                  height: 40,
                  child: TextField(
                    key: const Key('sentences_search_field'),
                    controller: _searchController,
                    onChanged: (val) => setState(() => _query = val),
                    style: TextStyle(color: textColor, fontSize: 14.5),
                    decoration: InputDecoration(
                      hintText: 'ዓረፍተ ነገር ፈልግ... (Search)',
                      prefixIcon: const Icon(Icons.search, size: 19),
                      suffixIcon: _query.isNotEmpty
                          ? IconButton(
                              padding: EdgeInsets.zero,
                              icon: const Icon(Icons.clear, size: 18),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _query = '');
                              },
                            )
                          : null,
                      filled: true,
                      fillColor: settings.highContrast
                          ? const Color(0xFF1F1F1F)
                          : const Color(0xFFF1F5F9),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 0),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: settings.highContrast
                              ? Colors.white24
                              : const Color(0xFFE2E8F0),
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(
                          color: Color(0xFF1565C0),
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        backgroundColor:
            settings.highContrast ? const Color(0xFF121212) : Colors.white,
        foregroundColor: textColor,
        elevation: 1,
      ),
      body: Column(
        children: [
          const SizedBox(height: 8),
          SizedBox(
            height: 46,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              scrollDirection: Axis.horizontal,
              itemCount: _topics.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final topic = _topics[index];
                final selected = _selectedTopic == topic.id;
                return ChoiceChip(
                  selected: selected,
                  label: Text(settings.resolvedLanguage == 'en'
                      ? '${topic.labelEn} (${topic.labelAm})'
                      : '${topic.labelAm} (${topic.labelEn})'),
                  onSelected: (_) => setState(() => _selectedTopic = topic.id),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
            child: Row(
              children: [
                Text(
                  '${entries.length} ዓረፍተ ነገሮች',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: settings.highContrast
                        ? Colors.white70
                        : Colors.blueGrey.shade700,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: entries.isEmpty
                ? Center(
                    child: Text(
                      'ምንም ዓረፍተ ነገር አልተገኘም',
                      style: TextStyle(fontSize: 16, color: textColor),
                    ),
                  )
                : ListView.separated(
                    key: const Key('sentences_list'),
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                    itemCount: entries.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final entry = entries[index];
                      final enText = kBundledSentenceEn[entry.key];
                      final omText = kBundledSentenceOm[entry.key];
                      final tiText = kBundledSentenceTi[entry.key];
                      final primaryText = switch (lang) {
                        'en' when (enText?.isNotEmpty ?? false) => enText!,
                        'om' when (omText?.isNotEmpty ?? false) => omText!,
                        'ti' when (tiText?.isNotEmpty ?? false) => tiText!,
                        _ => entry.key,
                      };
                      final secondaryText = switch (lang) {
                        'en' when (enText?.isNotEmpty ?? false) => entry.key,
                        'om' || 'ti' => enText ?? entry.key,
                        _ => enText,
                      };
                      final isPlaying = _playingSentence == primaryText;
                      return Material(
                        color: cardColor,
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => _speakSentence(
                              entry.key, primaryText, entry.value, allItems),
                          child: Container(
                            constraints: const BoxConstraints(minHeight: 58),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                width: isPlaying ? 2 : 1,
                                color: isPlaying
                                    ? const Color(0xFF2563EB)
                                    : (settings.highContrast
                                        ? Colors.white24
                                        : Colors.grey.shade300),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.volume_up_rounded,
                                  color: isPlaying
                                      ? const Color(0xFF2563EB)
                                      : const Color(0xFF2E7D32),
                                  size: 26,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        primaryText,
                                        style: TextStyle(
                                          fontSize: 17,
                                          fontWeight: FontWeight.w600,
                                          color: textColor,
                                        ),
                                      ),
                                      if (secondaryText != null &&
                                          secondaryText.isNotEmpty)
                                        Text(
                                          secondaryText,
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: settings.highContrast
                                                ? Colors.white70
                                                : Colors.grey.shade600,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'ወደ መልእክት ጨምር (Use)',
                                  icon: const Icon(
                                      Icons.add_circle_outline_rounded),
                                  color: const Color(0xFF0288D1),
                                  onPressed: () => _useInMessageBar(
                                      entry.key,
                                      enText,
                                      omText,
                                      tiText,
                                      entry.value,
                                      allItems),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
