import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
          ],
        ),
      );
    }),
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
