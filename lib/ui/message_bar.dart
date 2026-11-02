import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';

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
        ? 68.0
        : (settings.textSize == 1 ? 62.0 : 56.0);

    return Container(
      color: scheme.surfaceContainerHighest,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: SizedBox(
              height: barHeight,
              child: message.isEmpty
                  ? Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Tap symbols to build a message',
                          style: TextStyle(color: scheme.onSurfaceVariant)),
                    )
                  : ListView.separated(
                      key: const PageStorageKey<String>('message_bar_list'),
                      scrollDirection: Axis.horizontal,
                      itemCount: message.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 6),
                      itemBuilder: (_, i) => Semantics(
                        button: true,
                        label: '${message[i].labelAm}, tap or hold to remove',
                        child: GestureDetector(
                          onLongPress: () {
                            HapticFeedback.lightImpact();
                            ref.read(messageProvider.notifier).removeAt(i);
                          },
                          child: Chip(
                            label: Text(
                              message[i].labelAm,
                              style: TextStyle(fontSize: chipFontSize),
                            ),
                          ),
                        ),
                      ),
                    ),
            ),
          ),
          IconButton(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            iconSize: 28,
            tooltip: 'Delete last',
            icon: const Icon(Icons.backspace_outlined),
            onPressed: () => ref.read(messageProvider.notifier).backspace(),
          ),
          IconButton(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            iconSize: 28,
            tooltip: 'Clear',
            icon: const Icon(Icons.delete_sweep_outlined),
            onPressed: () => ref.read(messageProvider.notifier).clear(),
          ),
          const SizedBox(width: 4),
          Semantics(
            button: true,
            label: isSpeaking ? 'Stop speaking' : 'Speak message',
            child: isSpeaking
                ? FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(96, 56),
                      backgroundColor: scheme.error,
                      foregroundColor: scheme.onError,
                    ),
                    icon: const Icon(Icons.stop, size: 28),
                    label: const Text('Stop'),
                    onPressed: () => ref.read(audioServiceProvider).stop(),
                  )
                : FilledButton.icon(
                    style: FilledButton.styleFrom(
                        minimumSize: const Size(96, 56)),
                    icon: const Icon(Icons.volume_up, size: 28),
                    label: const Text('Speak'),
                    onPressed: () {
                      if (message.isEmpty) return;
                      ref
                          .read(audioServiceProvider)
                          .speak(message, gapMs: settings.clipGapMs);
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
