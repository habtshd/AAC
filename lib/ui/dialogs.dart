import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models.dart';
import '../providers.dart';

void showSettingsSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (_) => Consumer(builder: (context, ref, _) {
      final s = ref.watch(settingsProvider);
      final notifier = ref.read(settingsProvider.notifier);
      return Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Grid columns: ${s.gridColumns}'),
            Slider(
              min: 2,
              max: 6,
              divisions: 4,
              value: s.gridColumns.toDouble(),
              label: '${s.gridColumns}',
              onChanged: (v) => notifier.setGridColumns(v.round()),
            ),
            const SizedBox(height: 8),
            Text(s.touchDelayMs == 0
                ? 'Touch delay: off (tap to select)'
                : 'Touch delay: hold ${s.touchDelayMs} ms'),
            Slider(
              min: 0,
              max: 1500,
              divisions: 15,
              value: s.touchDelayMs.toDouble(),
              label: '${s.touchDelayMs} ms',
              onChanged: (v) => notifier.setTouchDelay(v.round()),
            ),
            const SizedBox(height: 8),
            Text('Clip gap: ${s.clipGapMs} ms'),
            Slider(
              min: 0,
              max: 500,
              divisions: 10,
              value: s.clipGapMs.toDouble().clamp(0, 500),
              label: '${s.clipGapMs} ms',
              onChanged: (v) => notifier.setClipGap(v.round()),
            ),
            const SizedBox(height: 16),
            Center(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.audio_file_outlined),
                label: const Text('Audio check'),
                onPressed: () => _showAudioCheckDialog(context, ref),
              ),
            ),
          ],
        ),
      );
    }),
  );
}

Future<void> _showAudioCheckDialog(BuildContext context, WidgetRef ref) async {
  final repo = ref.read(repositoryProvider);
  final audio = ref.read(audioServiceProvider);

  showDialog<void>(
    context: context,
    builder: (ctx) => FutureBuilder<List<Item>>(
      future: repo.allItems(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const AlertDialog(
            content: SizedBox(
              height: 100,
              child: Center(child: CircularProgressIndicator()),
            ),
          );
        }
        final allItems = snapshot.data!;
        return FutureBuilder<List<Item>>(
          future: () async {
            final missing = <Item>[];
            for (final item in allItems) {
              if (!await audio.hasClip(item)) {
                missing.add(item);
              }
            }
            return missing;
          }(),
          builder: (context, missingSnap) {
            if (!missingSnap.hasData) {
              return const AlertDialog(
                content: SizedBox(
                  height: 100,
                  child: Center(child: CircularProgressIndicator()),
                ),
              );
            }
            final missing = missingSnap.data!;
            final total = allItems.length;
            final haveAudio = total - missing.length;

            return AlertDialog(
              title: Text('$haveAudio of $total have audio'),
              content: SizedBox(
                width: double.maxFinite,
                child: missing.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Text(
                          'All items have playable audio clips!',
                          textAlign: TextAlign.center,
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        itemCount: missing.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (_, i) {
                          final item = missing[i];
                          return ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              item.labelAm,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: item.labelEn != null
                                ? Text(item.labelEn!)
                                : null,
                            leading: const Icon(Icons.volume_off,
                                color: Colors.orange),
                          );
                        },
                      ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Close'),
                ),
              ],
            );
          },
        );
      },
    ),
  );
}

Future<void> showAddItemDialog(BuildContext context, WidgetRef ref) async {
  final am = TextEditingController();
  final en = TextEditingController();

  final saved = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Add item'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: am,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Amharic label'),
          ),
          TextField(
            controller: en,
            decoration:
                const InputDecoration(labelText: 'English label (optional)'),
          ),
        ],
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel')),
        FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save')),
      ],
    ),
  );

  final label = am.text.trim();
  if (saved != true || label.isEmpty) return;

  final categoryId = ref.read(selectedCategoryProvider) ??
      ref.read(categoriesProvider).valueOrNull?.firstOrNull?.id;
  if (categoryId == null) return;

  await ref.read(repositoryProvider).addCustomItem(
        categoryId: categoryId,
        labelAm: label,
        labelEn: en.text.trim().isEmpty ? null : en.text.trim(),
      );
  ref.invalidate(itemsProvider(categoryId));
}

Future<void> confirmDeleteItem(
    BuildContext context, WidgetRef ref, int itemId, int categoryId) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Delete this item?'),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel')),
        FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete')),
      ],
    ),
  );
  if (ok != true) return;
  await ref.read(repositoryProvider).deleteCustomItem(itemId);
  ref.invalidate(itemsProvider(categoryId));
}
