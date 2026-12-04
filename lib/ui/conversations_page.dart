import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models.dart';
import '../providers.dart';
import '../services/bundled_sentences.dart';
import '../services/conversations_service.dart';
import 'contrast.dart';
import 'symbol_widget.dart';

/// Offline Mom-and-You story conversations grouped across the 9 vocabulary categories.
class ConversationsPage extends ConsumerStatefulWidget {
  const ConversationsPage({super.key});

  @override
  ConsumerState<ConversationsPage> createState() => _ConversationsPageState();
}

class _ConversationsPageState extends ConsumerState<ConversationsPage> {
  ConversationStory? _selectedStory;
  int _revealedCount = 2;
  bool _showFullStory = false;
  int? _playingTurnIndex;
  bool _isPlayingAll = false;
  int _playAllSession = 0;
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _playAllSession++;
    _scrollController.dispose();
    super.dispose();
  }

  Color _parseColor(String hex) {
    final cleaned = hex.replaceFirst('#', '');
    if (cleaned.length == 6) {
      final parsed = int.tryParse('FF$cleaned', radix: 16);
      if (parsed != null) return AccessibleAacColors.ensureAccessible(Color(parsed));
    }
    return AccessibleAacColors.needsBlue;
  }

  Map<String, Item> _buildSlugMap(List<Item> allItems) {
    final map = <String, Item>{};
    for (final item in allItems) {
      final slug = item.slug;
      if (slug != null && slug.isNotEmpty) {
        map.putIfAbsent(slug, () => item);
        final bareSlug = slug.contains('.') ? slug.split('.').last : slug;
        map.putIfAbsent(bareSlug, () => item);
      }
    }
    return map;
  }

  void _stopPlayAll({bool stopAudio = true}) {
    _playAllSession++;
    if (mounted && (_isPlayingAll || _playingTurnIndex != null)) {
      setState(() {
        _isPlayingAll = false;
        _playingTurnIndex = null;
      });
    } else {
      _isPlayingAll = false;
      _playingTurnIndex = null;
    }
    if (stopAudio) {
      ref.read(audioServiceProvider).stop();
    }
  }

  void _openStory(ConversationStory story) {
    HapticFeedback.lightImpact();
    _stopPlayAll();
    setState(() {
      _selectedStory = story;
      _revealedCount = story.turns.isEmpty ? 0 : (story.turns.length >= 2 ? 2 : 1);
      _showFullStory = false;
      _playingTurnIndex = null;
    });
  }

  Future<void> _speakTurnInternal(
    int index,
    ConversationTurn turn,
    Map<String, Item> bySlug,
  ) async {
    final settings = ref.read(settingsProvider);
    final fallbackItems = <Item>[
      for (final slug in turn.highlightSlugs)
        if (bySlug.containsKey(slug)) bySlug[slug]!,
    ];

    final normalizedKey = turn.textAm
        .replaceAll('?', '')
        .replaceAll('!', '')
        .replaceAll('።', '')
        .trim();
    final bundledAudio = (turn.audioAm != null && turn.audioAm!.isNotEmpty)
        ? turn.audioAm
        : kBundledSentenceAudio[normalizedKey];
    final spokenText =
        settings.resolvedLanguage == 'en' && turn.textEn.isNotEmpty
            ? turn.textEn
            : turn.textAm;

    if (mounted) {
      setState(() => _playingTurnIndex = index);
    }
    final audio = ref.read(audioServiceProvider);
    final ok = await audio.speakSentence(
      spokenText,
      audioPath: bundledAudio,
      fallbackItems: fallbackItems,
      gapMs: settings.clipGapMs,
      fallbackToProvidedAudioPath: true,
    );
    if (!ok && mounted) {
      final err = audio.lastPlaybackError.value ??
          audio.visualFeedbackNotifier.value ??
          'Audio unavailable. Rebuild/restart app to load bundled clips.';
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(err),
            duration: const Duration(seconds: 3),
          ),
        );
    }
  }

  Future<void> _speakTurn(
    int index,
    ConversationTurn turn,
    Map<String, Item> bySlug,
  ) async {
    HapticFeedback.lightImpact();
    if (_isPlayingAll) {
      _playAllSession++;
      setState(() => _isPlayingAll = false);
    }
    await _speakTurnInternal(index, turn, bySlug);
    if (mounted && _playingTurnIndex == index && !_isPlayingAll) {
      setState(() => _playingTurnIndex = null);
    }
  }

  Future<void> _togglePlayAll(
    ConversationStory story,
    Map<String, Item> bySlug,
  ) async {
    HapticFeedback.lightImpact();
    if (_isPlayingAll) {
      _stopPlayAll();
      return;
    }

    final session = ++_playAllSession;
    setState(() {
      _isPlayingAll = true;
      _showFullStory = true;
      _revealedCount = story.turns.length;
    });

    for (var i = 0; i < story.turns.length; i++) {
      if (!mounted || session != _playAllSession) return;
      await _speakTurnInternal(i, story.turns[i], bySlug);
      if (!mounted || session != _playAllSession) return;
      if (i + 1 < story.turns.length) {
        await Future<void>.delayed(const Duration(milliseconds: 320));
      }
    }

    if (mounted && session == _playAllSession) {
      setState(() {
        _isPlayingAll = false;
        _playingTurnIndex = null;
      });
    }
  }

  Future<void> _speakWord(Item item) async {
    HapticFeedback.lightImpact();
    if (_isPlayingAll) {
      _playAllSession++;
      setState(() => _isPlayingAll = false);
    }
    final settings = ref.read(settingsProvider);
    await ref
        .read(audioServiceProvider)
        .speak([item], gapMs: settings.clipGapMs);
  }

  void _sendWordsToBar(ConversationTurn turn, Map<String, Item> bySlug) {
    HapticFeedback.lightImpact();
    _stopPlayAll(stopAudio: false);
    final items = <Item>[
      for (final slug in turn.highlightSlugs)
        if (bySlug.containsKey(slug)) bySlug[slug]!,
    ];
    if (items.isEmpty) return;
    final settings = ref.read(settingsProvider);
    ref.read(messageProvider.notifier).setItems(items);
    ref.read(audioServiceProvider).speak(items, gapMs: settings.clipGapMs);
    Navigator.of(context).pop();
  }

  void _advanceStory(ConversationStory story, Map<String, Item> bySlug) {
    HapticFeedback.lightImpact();
    if (_revealedCount >= story.turns.length) return;
    final nextIdx = _revealedCount;
    final nextTurn = story.turns[nextIdx];
    setState(() {
      _revealedCount = nextIdx + 1;
    });
    _speakTurn(nextIdx, nextTurn, bySlug);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final storiesAsync = ref.watch(conversationsProvider);
    final allItems = ref.watch(allItemsProvider).valueOrNull ?? const <Item>[];
    final bySlug = _buildSlugMap(allItems);

    final bgColor =
        settings.highContrast ? Colors.black : const Color(0xFFF8FAFC);
    final cardColor =
        settings.highContrast ? const Color(0xFF1A1A1A) : Colors.white;
    final textColor =
        settings.highContrast ? Colors.white : const Color(0xFF0F172A);
    final subTextColor =
        settings.highContrast ? Colors.white70 : const Color(0xFF475569);
    final fontScale = settings.textSize == 0
        ? 0.92
        : settings.textSize == 2
            ? 1.18
            : 1.0;

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: 'ተመለስ (Back)',
          onPressed: () {
            if (_selectedStory != null) {
              _stopPlayAll();
              setState(() => _selectedStory = null);
            } else {
              _stopPlayAll();
              Navigator.of(context).pop();
            }
          },
        ),
        title: Text(
          _selectedStory == null
              ? 'ውይይቶች ከእናቴ ጋር (9 ምድቦች)'
              : _selectedStory!.titleAm,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        actions: _selectedStory == null
            ? null
            : [
                TextButton.icon(
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    setState(() => _showFullStory = !_showFullStory);
                  },
                  icon: Icon(
                    _showFullStory
                        ? Icons.touch_app_rounded
                        : Icons.view_agenda_rounded,
                    size: 18,
                  ),
                  label: Text(
                    _showFullStory ? 'ደረጃ በደረጃ' : 'ሙሉ ታሪክ',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
      ),
      body: storiesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'ውይይቶችን መጫን አልተቻለም: $err',
              style: TextStyle(color: textColor, fontSize: 16),
              textAlign: TextAlign.center,
            ),
          ),
        ),
        data: (stories) {
          if (_selectedStory == null) {
            return _buildCategoryGrid(
              stories: stories,
              bySlug: bySlug,
              cardColor: cardColor,
              textColor: textColor,
              subTextColor: subTextColor,
              highContrast: settings.highContrast,
              fontScale: fontScale,
            );
          }
          return _buildStoryView(
            story: _selectedStory!,
            allStories: stories,
            bySlug: bySlug,
            cardColor: cardColor,
            textColor: textColor,
            subTextColor: subTextColor,
            highContrast: settings.highContrast,
            fontScale: fontScale,
          );
        },
      ),
    );
  }

  Widget _buildCategoryGrid({
    required List<ConversationStory> stories,
    required Map<String, Item> bySlug,
    required Color cardColor,
    required Color textColor,
    required Color subTextColor,
    required bool highContrast,
    required double fontScale,
  }) {
    final width = MediaQuery.of(context).size.width;
    final crossAxisCount = width >= 900
        ? 3
        : width >= 560
            ? 2
            : 1;

    return Column(
      children: [
        Container(
          width: double.infinity,
          margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: highContrast
                ? const Color(0xFF14213D)
                : const Color(0xFFEFF6FF),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: highContrast ? Colors.white30 : const Color(0xFFBFDBFE),
            ),
          ),
          child: Row(
            children: [
              const Icon(Icons.forum_rounded, color: Color(0xFF1D4ED8), size: 28),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'እናቴ እና እኔ — በ9ኙም ምድቦች ሙሉ የአማርኛ ታሪክ ውይይቶች',
                  style: TextStyle(
                    color: textColor,
                    fontSize: 15 * fontScale,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.all(16),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: crossAxisCount,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              mainAxisExtent: 128,
            ),
            itemCount: stories.length,
            itemBuilder: (ctx, i) {
              final story = stories[i];
              final accent = _parseColor(story.colorHex);
              final iconItem = bySlug[story.iconSlug];
              return Semantics(
                button: true,
                label: '${story.titleAm} ${story.titleEn}',
                child: Material(
                  color: cardColor,
                  borderRadius: BorderRadius.circular(16),
                  elevation: highContrast ? 0 : 1,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => _openStory(story),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: highContrast
                              ? Colors.white38
                              : accent.withValues(alpha: 0.35),
                          width: 1.5,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 68,
                            height: 68,
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: AacSymbol(
                              path: iconItem?.symbolPath,
                              slug: story.iconSlug,
                              categorySlug: story.categorySlug,
                              size: 56,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  '${i + 1}. ${story.titleAm}',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: textColor,
                                    fontSize: 16 * fontScale,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  story.titleEn,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: subTextColor,
                                    fontSize: 13 * fontScale,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 8,
                                  children: [
                                    _Badge(
                                      label: '${story.wordCount} ቃላት',
                                      color: accent,
                                    ),
                                    _Badge(
                                      label: '${story.turns.length} መስመሮች',
                                      color: subTextColor,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          Icon(Icons.chevron_right_rounded,
                              color: accent, size: 28),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildStoryView({
    required ConversationStory story,
    required List<ConversationStory> allStories,
    required Map<String, Item> bySlug,
    required Color cardColor,
    required Color textColor,
    required Color subTextColor,
    required bool highContrast,
    required double fontScale,
  }) {
    final accent = _parseColor(story.colorHex);
    final visibleTurns = _showFullStory
        ? story.turns
        : story.turns.take(_revealedCount).toList(growable: false);
    final isComplete = _showFullStory || _revealedCount >= story.turns.length;

    final storyIndex = allStories.indexWhere((s) => s.id == story.id);
    final nextStory =
        storyIndex >= 0 && storyIndex + 1 < allStories.length
            ? allStories[storyIndex + 1]
            : null;

    return Column(
      children: [
        // Story header strip
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: highContrast ? 0.25 : 0.1),
            border: Border(
              bottom: BorderSide(
                color: highContrast ? Colors.white24 : accent.withValues(alpha: 0.25),
              ),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${story.titleEn} • ${visibleTurns.length}/${story.turns.length}',
                  style: TextStyle(
                    color: textColor,
                    fontSize: 13.5 * fontScale,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                '${story.wordCount} ቃላት',
                style: TextStyle(
                  color: accent,
                  fontSize: 13.5 * fontScale,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                height: 40,
                child: FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    backgroundColor: _isPlayingAll
                        ? const Color(0xFFD32F2F).withValues(alpha: 0.14)
                        : accent.withValues(alpha: 0.15),
                    foregroundColor: _isPlayingAll
                        ? const Color(0xFFD32F2F)
                        : accent,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  onPressed: () => _togglePlayAll(story, bySlug),
                  icon: Icon(
                    _isPlayingAll
                        ? Icons.stop_circle_rounded
                        : Icons.play_circle_fill_rounded,
                    size: 18,
                  ),
                  label: Text(
                    _isPlayingAll ? 'አቁም' : 'ሙሉ አጫውት',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        // Chat turns
        Expanded(
          child: ListView.builder(
            controller: _scrollController,
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
            itemCount: visibleTurns.length + (isComplete ? 1 : 0),
            itemBuilder: (ctx, i) {
              if (i == visibleTurns.length) {
                return _buildCompletionBanner(
                  story: story,
                  nextStory: nextStory,
                  accent: accent,
                  cardColor: cardColor,
                  textColor: textColor,
                  highContrast: highContrast,
                );
              }
              final turn = visibleTurns[i];
              return _buildTurnBubble(
                index: i,
                turn: turn,
                bySlug: bySlug,
                accent: accent,
                cardColor: cardColor,
                textColor: textColor,
                subTextColor: subTextColor,
                highContrast: highContrast,
                fontScale: fontScale,
              );
            },
          ),
        ),
        // Bottom step control bar (Step-by-Step mode)
        if (!isComplete)
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
              decoration: BoxDecoration(
                color: cardColor,
                border: Border(
                  top: BorderSide(
                    color: highContrast
                        ? Colors.white24
                        : const Color(0xFFE2E8F0),
                  ),
                ),
              ),
              child: Row(
                children: [
                  SizedBox(
                    height: 52,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        setState(() => _revealedCount = 1);
                      },
                      icon: const Icon(Icons.replay_rounded),
                      label: const Text('እንደገና'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SizedBox(
                      height: 52,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: accent,
                          foregroundColor: accessibleTextColor(accent),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: () => _advanceStory(story, bySlug),
                        icon: Icon(
                          story.turns[_revealedCount].isMom
                              ? Icons.record_voice_over_rounded
                              : Icons.chat_rounded,
                        ),
                        label: Text(
                          story.turns[_revealedCount].isMom
                              ? 'እናቴ ትናገር (Next: Mom)'
                              : 'ተናገር እና ቀጥል (Speak & Next)',
                          style: TextStyle(
                            fontSize: 15.5 * fontScale,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildTurnBubble({
    required int index,
    required ConversationTurn turn,
    required Map<String, Item> bySlug,
    required Color accent,
    required Color cardColor,
    required Color textColor,
    required Color subTextColor,
    required bool highContrast,
    required double fontScale,
  }) {
    final isMom = turn.isMom;
    final isPlaying = _playingTurnIndex == index;
    final bubbleColor = isMom
        ? (highContrast ? const Color(0xFF1E293B) : Colors.white)
        : (highContrast
            ? const Color(0xFF0F2942)
            : accent.withValues(alpha: 0.1));
    final borderColor = isPlaying
        ? accent
        : (highContrast
            ? Colors.white30
            : (isMom
                ? const Color(0xFFE2E8F0)
                : accent.withValues(alpha: 0.4)));

    return Padding(
      padding: EdgeInsets.only(
        bottom: 12,
        left: isMom ? 0 : 28,
        right: isMom ? 28 : 0,
      ),
      child: Material(
        color: bubbleColor,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _speakTurn(index, turn, bySlug),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: borderColor, width: isPlaying ? 2 : 1.2),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 16,
                      backgroundColor: isMom
                          ? const Color(0xFF7CB342).withValues(alpha: 0.2)
                          : accent.withValues(alpha: 0.2),
                      child: Icon(
                        isMom ? Icons.face_3_rounded : Icons.child_care_rounded,
                        size: 18,
                        color: isMom ? const Color(0xFF33691E) : accent,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      isMom ? 'እናቴ (Mom)' : 'እኔ (You)',
                      style: TextStyle(
                        color: isMom
                            ? (highContrast ? Colors.lightGreenAccent : const Color(0xFF33691E))
                            : accent,
                        fontSize: 13.5 * fontScale,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    Icon(
                      isPlaying
                          ? Icons.volume_up_rounded
                          : Icons.play_circle_outline_rounded,
                      color: isPlaying ? accent : subTextColor,
                      size: 24,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  turn.textAm,
                  style: TextStyle(
                    color: textColor,
                    fontSize: 17 * fontScale,
                    fontWeight: FontWeight.w600,
                    height: 1.35,
                  ),
                ),
                if (turn.textEn.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    turn.textEn,
                    style: TextStyle(
                      color: subTextColor,
                      fontSize: 13 * fontScale,
                    ),
                  ),
                ],
                if (turn.highlightSlugs.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final slug in turn.highlightSlugs)
                        if (bySlug.containsKey(slug))
                          _WordChip(
                            item: bySlug[slug]!,
                            accent: accent,
                            highContrast: highContrast,
                            fontScale: fontScale,
                            onTap: () => _speakWord(bySlug[slug]!),
                          ),
                    ],
                  ),
                ],
                if (!isMom &&
                    turn.highlightSlugs
                        .any((s) => bySlug.containsKey(s))) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () => _sendWordsToBar(turn, bySlug),
                      icon: const Icon(Icons.send_rounded, size: 16),
                      label: const Text('ወደ መልዕክት ባር'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCompletionBanner({
    required ConversationStory story,
    required ConversationStory? nextStory,
    required Color accent,
    required Color cardColor,
    required Color textColor,
    required bool highContrast,
  }) {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: highContrast ? Colors.white38 : accent.withValues(alpha: 0.45),
          width: 1.5,
        ),
      ),
      child: Column(
        children: [
          Icon(Icons.emoji_events_rounded, color: accent, size: 36),
          const SizedBox(height: 8),
          Text(
            'ጎበዝ! ሁሉንም ${story.wordCount} ቃላት በውይይት ተማርክ!',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: textColor,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              SizedBox(
                height: 48,
                child: OutlinedButton.icon(
                  onPressed: () => _openStory(story),
                  icon: const Icon(Icons.replay_rounded),
                  label: const Text('እንደገና ጀምር'),
                ),
              ),
              if (nextStory != null)
                SizedBox(
                  height: 48,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: accent,
                      foregroundColor: accessibleTextColor(accent),
                    ),
                    onPressed: () => _openStory(nextStory),
                    icon: const Icon(Icons.arrow_forward_rounded),
                    label: Text('ቀጣይ: ${nextStory.titleAm}'),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _WordChip extends StatelessWidget {
  const _WordChip({
    required this.item,
    required this.accent,
    required this.highContrast,
    required this.fontScale,
    required this.onTap,
  });

  final Item item;
  final Color accent;
  final bool highContrast;
  final double fontScale;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: highContrast ? Colors.black : Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: highContrast
                  ? Colors.white54
                  : accent.withValues(alpha: 0.4),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AacSymbol(
                path: item.symbolPath,
                slug: item.slug ?? '',
                wordType: item.wordType,
                size: 30,
              ),
              const SizedBox(width: 6),
              Text(
                item.labelAm,
                style: TextStyle(
                  color: highContrast ? Colors.white : const Color(0xFF0F172A),
                  fontSize: 14 * fontScale,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
