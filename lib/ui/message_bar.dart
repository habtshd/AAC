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

    return Container(
      color: scheme.surfaceContainerHighest,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 56,
              child: message.isEmpty
                  ? Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Tap symbols to build a message',
                          style: TextStyle(color: scheme.onSurfaceVariant)),
                    )
                  : ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: message.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 6),
                      itemBuilder: (_, i) => GestureDetector(
                        onLongPress: () {
                          HapticFeedback.lightImpact();
                          ref.read(messageProvider.notifier).removeAt(i);
                        },
                        child: Chip(
                          label: Text(message[i].labelAm,
                              style: const TextStyle(fontSize: 20)),
                        ),
                      ),
                    ),
            ),
          ),
          IconButton(
            iconSize: 28,
            tooltip: 'Delete last',
            icon: const Icon(Icons.backspace_outlined),
            onPressed: () => ref.read(messageProvider.notifier).backspace(),
          ),
          IconButton(
            iconSize: 28,
            tooltip: 'Clear',
            icon: const Icon(Icons.delete_sweep_outlined),
            onPressed: () => ref.read(messageProvider.notifier).clear(),
          ),
          const SizedBox(width: 4),
          isSpeaking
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
                  style: FilledButton.styleFrom(minimumSize: const Size(96, 56)),
                  icon: const Icon(Icons.volume_up, size: 28),
                  label: const Text('Speak'),
                  onPressed: () {
                    if (message.isEmpty) return;
                    ref
                        .read(audioServiceProvider)
                        .speak(message, gapMs: settings.clipGapMs);
                  },
                ),
        ],
      ),
    );
  }
}
