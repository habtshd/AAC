import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import '../services/prediction_service.dart';
import 'amharic_keyboard_dialog.dart';
import 'dialogs.dart';
import 'vocabulary_search_dialog.dart';

class MessageBar extends ConsumerWidget {
  const MessageBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final message = ref.watch(messageProvider);
    final isSpeaking = ref.watch(isSpeakingProvider);
    final settings = ref.watch(settingsProvider);
    final scheme = Theme.of(context).colorScheme;

    final chipFontSize = const [20.0, 26.0, 32.0][settings.textSize];
    final barHeight = settings.textSize == 2
        ? 74.0
        : (settings.textSize == 1 ? 66.0 : 56.0);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 720;

        Widget buildLogo() {
          return Semantics(
            label: 'አማርኛ AAC Logo',
            child: Container(
              height: 48,
              alignment: Alignment.center,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF0288D1), Color(0xFF7B1FA2)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.15),
                          blurRadius: 3,
                          offset: const Offset(0, 1),
                        ),
                      ],
                    ),
                    alignment: Alignment.center,
                    child: const Text(
                      'አ',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 20,
                      ),
                    ),
                  ),
                  const SizedBox(width: 5),
                  const Text(
                    'አማርኛ AAC',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        Widget buildSentenceArea() {
          return Container(
            height: barHeight,
            decoration: BoxDecoration(
              color: settings.highContrast ? Colors.black : scheme.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: settings.highContrast
                    ? Colors.white
                    : scheme.outline.withValues(alpha: 0.3),
                width: settings.highContrast ? 2 : 1.5,
              ),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            child: Row(
              children: [
                Expanded(
                  child: message.isEmpty
                      ? Align(
                          alignment: Alignment.centerLeft,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Text(
                              'ንጣፎችን በመንካት ዓረፍተ ነገር ይገንቡ...',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                color: settings.highContrast
                                    ? Colors.white70
                                    : scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        )
                      : ListView.separated(
                          key: const PageStorageKey<String>('message_bar_list'),
                          scrollDirection: Axis.horizontal,
                          itemCount: message.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 4),
                          itemBuilder: (_, i) => Semantics(
                            button: true,
                            label: '${message[i].labelAm}, tap or hold to remove',
                            child: Chip(
                              backgroundColor: settings.highContrast
                                  ? const Color(0xFF262626)
                                  : scheme.surfaceContainerHighest,
                              labelPadding: const EdgeInsets.symmetric(
                                  horizontal: 4, vertical: 1),
                              label: Text(
                                message[i].labelAm,
                                style: TextStyle(
                                  fontSize: chipFontSize,
                                  fontWeight: FontWeight.w600,
                                  color: settings.highContrast
                                      ? Colors.white
                                      : null,
                                ),
                              ),
                              deleteIcon: const Icon(Icons.close, size: 16),
                              onDeleted: () {
                                HapticFeedback.lightImpact();
                                ref.read(messageProvider.notifier).removeAt(i);
                              },
                            ),
                          ),
                        ),
                ),
                Semantics(
                  button: true,
                  label: 'Refresh sentence bar',
                  child: IconButton(
                    icon: const Icon(Icons.refresh, size: 22),
                    tooltip: 'አድስ (Refresh)',
                    onPressed: message.isEmpty
                        ? null
                        : () {
                            HapticFeedback.lightImpact();
                            ref.read(messageProvider.notifier).clear();
                          },
                  ),
                ),
              ],
            ),
          );
        }

        Widget buildToolbarButtons({bool compact = false}) {
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // ተናገር (Speak)
              Semantics(
                button: true,
                label: isSpeaking ? 'Stop speaking' : 'Speak message',
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(96, 52),
                    backgroundColor: isSpeaking
                        ? const Color(0xFF1976D2)
                        : const Color(0xFF2E7D32),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: Icon(
                    isSpeaking ? Icons.volume_up : Icons.chat_bubble_outline,
                    size: 24,
                  ),
                  label: const Text(
                    'Speak',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  onPressed: () {
                    if (isSpeaking) {
                      ref.read(audioServiceProvider).stop();
                    } else {
                      if (message.isEmpty) return;
                      ref.read(audioServiceProvider).speak(message,
                          gapMs: settings.clipGapMs);
                    }
                  },
                ),
              ),

              const SizedBox(width: 2),

              // Backspace (Delete last)
              Semantics(
                button: true,
                label: 'Delete last word',
                child: IconButton(
                  constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                  iconSize: 22,
                  tooltip: 'Delete last',
                  icon: const Icon(Icons.backspace_outlined),
                  onPressed: message.isEmpty
                      ? null
                      : () => ref.read(messageProvider.notifier).backspace(),
                ),
              ),

              // አጥፋ (Clear)
              Semantics(
                button: true,
                label: 'Clear sentence',
                child: IconButton(
                  constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                  iconSize: 24,
                  style: IconButton.styleFrom(foregroundColor: Colors.red),
                  tooltip: 'Clear',
                  icon: const Icon(Icons.delete_sweep_outlined),
                  onPressed: message.isEmpty
                      ? null
                      : () => ref.read(messageProvider.notifier).clear(),
                ),
              ),

              // ፈልግ (Search vocabulary)
              Semantics(
                button: true,
                label: 'Search vocabulary',
                child: IconButton(
                  constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                  iconSize: 24,
                  tooltip: 'ፈልግ (Search)',
                  icon: const Icon(Icons.search),
                  onPressed: () => showVocabularySearchDialog(context, ref),
                ),
              ),

              // ኪቦርድ (Amharic typed keyboard)
              Semantics(
                button: true,
                label: 'Open Amharic keyboard',
                child: IconButton(
                  constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                  iconSize: 24,
                  tooltip: 'ኪቦርድ (Keyboard)',
                  icon: const Icon(Icons.keyboard_alt_outlined),
                  onPressed: () => showAmharicKeyboardDialog(context, ref),
                ),
              ),

              // አስታዉስ/አስቀምጥ (Save/Recall)
              Semantics(
                button: true,
                label: 'Save or recall sentences',
                child: IconButton(
                  constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                  iconSize: 24,
                  tooltip: 'አስታዉስ/አስቀምጥ (Save/Recall)',
                  icon: const Icon(Icons.bookmark_outline, color: Color(0xFF1E88E5)),
                  onPressed: () => showSavedSentencesDialog(context, ref),
                ),
              ),

              // ቅንብሮች (Settings)
              Semantics(
                button: true,
                label: 'Settings',
                child: IconButton(
                  constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                  iconSize: 24,
                  tooltip: 'ቅንብሮች (Settings)',
                  icon: const Icon(Icons.settings_outlined),
                  onPressed: () => showSettingsSheet(context),
                ),
              ),

              // አዲስ ቃል (Add new word): red "+" button
              Semantics(
                button: true,
                label: 'Add new word',
                child: IconButton(
                  constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                  iconSize: 26,
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.red.shade600,
                    foregroundColor: Colors.white,
                  ),
                  tooltip: 'አዲስ ቃል (Add new word)',
                  icon: const Icon(Icons.add),
                  onPressed: () => showAddItemDialog(context, ref),
                ),
              ),
            ],
          );
        }

        Widget buildPredictionRow() {
          final allItems = ref.watch(allItemsProvider).valueOrNull ?? const [];
          final predictions = PredictionService.predictNext(
            currentMessage: message,
            allAvailableItems: allItems,
            limit: 5,
          );

          if (predictions.isEmpty) return const SizedBox.shrink();

          return Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.auto_awesome,
                        size: 14,
                        color: settings.highContrast
                            ? Colors.amberAccent
                            : const Color(0xFF1E88E5),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'ግምት:',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: settings.highContrast
                              ? Colors.grey.shade400
                              : Colors.grey.shade700,
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                  ),
                ),
                ...predictions.map((item) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ActionChip(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      visualDensity: VisualDensity.compact,
                      backgroundColor: settings.highContrast
                          ? const Color(0xFF262626)
                          : const Color(0xFF1E88E5).withValues(alpha: 0.10),
                      side: BorderSide(
                        color: settings.highContrast
                            ? Colors.white54
                            : const Color(0xFF1E88E5).withValues(alpha: 0.4),
                      ),
                      label: Text(
                        item.labelAm,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: settings.highContrast
                              ? Colors.white
                              : const Color(0xFF0D47A1),
                        ),
                      ),
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        ref.read(messageProvider.notifier).add(item);
                        ref.read(audioServiceProvider).speak([item]);
                      },
                    ),
                  );
                }),
              ],
            ),
          );
        }

        return Container(
          decoration: BoxDecoration(
            color: settings.highContrast
                ? const Color(0xFF121212)
                : scheme.surfaceContainerHighest,
            border: Border(
              bottom: BorderSide(
                color: settings.highContrast
                    ? Colors.white24
                    : scheme.outlineVariant.withValues(alpha: 0.5),
                width: 1,
              ),
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isWide)
                Row(
                  children: [
                    buildLogo(),
                    const SizedBox(width: 4),
                    Expanded(child: buildSentenceArea()),
                    const SizedBox(width: 4),
                    buildToolbarButtons(),
                  ],
                )
              else
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        buildLogo(),
                        const SizedBox(width: 4),
                        Expanded(child: buildSentenceArea()),
                      ],
                    ),
                    const SizedBox(height: 4),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: buildToolbarButtons(compact: true),
                    ),
                  ],
                ),
              buildPredictionRow(),
            ],
          ),
        );
      },
    );
  }
}
