import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models.dart';
import '../providers.dart';
import 'dialogs.dart';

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
        : (settings.textSize == 1 ? 66.0 : 58.0);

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
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Row(
        children: [
          // 1. App logo at the left
          Semantics(
            label: 'አማርኛ AAC Logo',
            child: Container(
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              alignment: Alignment.center,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF0288D1), Color(0xFF7B1FA2)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.15),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    alignment: Alignment.center,
                    child: const Text(
                      'አ',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 24,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'አማርኛ AAC',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(width: 8),

          // 2. Wide Sentence Bar: chips with small ✕ and refresh icon at right end
          Expanded(
            child: Container(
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
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: message.isEmpty
                        ? Align(
                            alignment: Alignment.centerLeft,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              child: Text(
                                'ንጣፎችን በመንካት ዓረፍተ ነገር ይገንቡ... (Tap picture tiles to build a message)',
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
                            separatorBuilder: (_, __) => const SizedBox(width: 6),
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

                  // Refresh icon at right end of the sentence bar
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
            ),
          ),

          const SizedBox(width: 8),

          // 3. Right toolbar beside the sentence bar:
          //    - ተናገር (Speak): speech-bubble button, turns blue while speaking.
          //    - አጥፋ (Clear): ✕ icon, clears the sentence.
          //    - አስታዉስ/አስቀምጥ (Save/Recall): saves and reloads sentences.
          //    - ቅንብሮች (Settings): gear icon, opens Settings screen.
          //    - አዲስ ቃል (Add new word): red "+" button.

          // ተናገር (Speak): speech bubble button, turns blue while speaking
          Semantics(
            button: true,
            label: isSpeaking ? 'Stop speaking' : 'Speak message',
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size(96, 52),
                backgroundColor: isSpeaking
                    ? const Color(0xFF1976D2) // turns blue while speaking
                    : const Color(0xFF2E7D32), // green when idle
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: Icon(
                isSpeaking ? Icons.volume_up : Icons.chat_bubble_outline,
                size: 26,
              ),
              label: Text(
                isSpeaking ? 'Speak' : 'Speak',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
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

          const SizedBox(width: 4),

          // Delete last word button (accessibility & convenience)
          Semantics(
            button: true,
            label: 'Delete last word',
            child: IconButton(
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              iconSize: 24,
              tooltip: 'Delete last',
              icon: const Icon(Icons.backspace_outlined),
              onPressed: message.isEmpty
                  ? null
                  : () => ref.read(messageProvider.notifier).backspace(),
            ),
          ),

          // አጥፋ (Clear): ✕ icon, clears the sentence
          Semantics(
            button: true,
            label: 'Clear sentence',
            child: IconButton(
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              iconSize: 26,
              style: IconButton.styleFrom(foregroundColor: Colors.red),
              tooltip: 'Clear',
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: message.isEmpty
                  ? null
                  : () => ref.read(messageProvider.notifier).clear(),
            ),
          ),

          // አስታዉስ/አስቀምጥ (Save/Recall): saves and reloads sentences
          Semantics(
            button: true,
            label: 'Save or recall sentences',
            child: IconButton(
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              iconSize: 26,
              tooltip: 'አስታዉስ/አስቀምጥ (Save/Recall)',
              icon: const Icon(Icons.bookmark_outline, color: Color(0xFF1E88E5)),
              onPressed: () => showSavedSentencesDialog(context, ref),
            ),
          ),

          // ቅንብሮች (Settings): gear icon
          Semantics(
            button: true,
            label: 'Settings',
            child: IconButton(
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              iconSize: 26,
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
              iconSize: 28,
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
      ),
    );
  }
}
