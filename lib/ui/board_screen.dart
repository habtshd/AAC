import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show AssetManifest, rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models.dart';
import '../providers.dart';
import 'dialogs.dart';
import 'message_bar.dart';

/// Offline asset manifest provider to determine which symbols actually exist on disk/assets.
final _availableAssetsProvider = FutureProvider<Set<String>>((ref) async {
  final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
  return manifest.listAssets().toSet();
});

class BoardScreen extends ConsumerStatefulWidget {
  const BoardScreen({super.key});

  @override
  ConsumerState<BoardScreen> createState() => _BoardScreenState();
}

class _BoardScreenState extends ConsumerState<BoardScreen>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      // Turn edit mode off automatically when app goes to the background
      ref.read(editModeProvider.notifier).state = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _handleLockPress() async {
    final editMode = ref.read(editModeProvider);
    if (editMode) {
      // Toggle off if already in edit mode
      ref.read(editModeProvider.notifier).state = false;
      return;
    }

    final pin = ref.read(editPinProvider);
    if (pin != null && pin.isNotEmpty) {
      final entered = await showPinDialog(
        context,
        title: 'Enter Caregiver PIN',
      );
      if (entered == pin) {
        ref.read(editModeProvider.notifier).state = true;
      } else if (entered != null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Wrong PIN. Board remains locked.')),
          );
        }
      }
    } else {
      ref.read(editModeProvider.notifier).state = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(categoriesProvider);
    final editMode = ref.watch(editModeProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('አማርኛ AAC'),
        actions: [
          // Long-press the lock to toggle caregiver edit mode.
          GestureDetector(
            onLongPress: _handleLockPress,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Icon(editMode ? Icons.lock_open : Icons.lock_outline),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.tune),
            tooltip: 'Settings',
            onPressed: () => showSettingsSheet(context),
          ),
        ],
      ),
      body: Column(
        children: [
          const MessageBar(),
          Expanded(
            child: categories.when(
              data: (cats) => cats.isEmpty
                  ? const Center(child: Text('No vocabulary found'))
                  : _Board(categories: cats),
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Could not load vocabulary: $e')),
            ),
          ),
        ],
      ),
      floatingActionButton: editMode
          ? FloatingActionButton.extended(
              onPressed: () {
                final selectedId = ref.read(selectedCategoryProvider) ??
                    categories.valueOrNull?.firstOrNull?.id;
                if (selectedId != null) {
                  showItemEditScreen(context, ref, selectedId);
                }
              },
              icon: const Icon(Icons.add),
              label: const Text('Add item'),
            )
          : null,
    );
  }
}

class _Board extends ConsumerWidget {
  const _Board({required this.categories});

  final List<Category> categories;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // The Core words category is always the first tab (sort_order = 0) and
    // core-word positions must stay fixed across restarts for motor planning.
    final selectedId =
        ref.watch(selectedCategoryProvider) ?? categories.first.id;
    final selected = categories.firstWhere((c) => c.id == selectedId,
        orElse: () => categories.first);

    return Column(
      children: [
        SizedBox(
          height: 72,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            itemCount: categories.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final c = categories[i];
              final isSelected = c.id == selected.id;
              final color = Color(c.color);
              return Material(
                color: isSelected ? color : color.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () =>
                      ref.read(selectedCategoryProvider.notifier).state = c.id,
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 104),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    alignment: Alignment.center,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(c.nameAm,
                            style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w600,
                                color: isSelected ? Colors.white : color)),
                        Text(c.nameEn,
                            style: TextStyle(
                                fontSize: 12,
                                color: isSelected ? Colors.white70 : color)),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        Expanded(child: _ItemGrid(category: selected)),
      ],
    );
  }
}

class _ItemGrid extends ConsumerWidget {
  const _ItemGrid({required this.category});

  final Category category;

  bool _hasSymbol(String? path, Set<String> assets) {
    if (path == null || path.isEmpty) return false;
    if (path.startsWith('/')) {
      return File(path).existsSync();
    }
    return assets.contains('assets/$path');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Core-word items keep the same order after restarting the app;
    // core-word positions must stay fixed for consistent motor planning.
    final items = ref.watch(itemsProvider(category.id));
    final settings = ref.watch(settingsProvider);
    final editMode = ref.watch(editModeProvider);
    final availableAssets =
        ref.watch(_availableAssetsProvider).valueOrNull ?? const {};

    return items.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Could not load items: $e')),
      data: (list) => GridView.builder(
        padding: const EdgeInsets.all(12),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: settings.gridColumns,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
        ),
        itemCount: list.length,
        itemBuilder: (context, i) {
          final item = list[i];
          final hasSymbol = _hasSymbol(item.symbolPath, availableAssets);
          return _ItemTile(
            key: ValueKey(item.id),
            item: item,
            hasSymbol: hasSymbol,
            color: Color(category.color),
            delayMs: settings.touchDelayMs,
            onSelect: () {
              if (editMode && item.isCustom) {
                showItemEditScreen(
                  context,
                  ref,
                  category.id,
                  existingItem: item,
                );
                return;
              }
              ref.read(messageProvider.notifier).add(item);
              ref
                  .read(audioServiceProvider)
                  .speak([item], gapMs: settings.clipGapMs);
            },
          );
        },
      ),
    );
  }
}

class _ItemTile extends StatefulWidget {
  const _ItemTile({
    super.key,
    required this.item,
    required this.hasSymbol,
    required this.color,
    required this.delayMs,
    required this.onSelect,
  });

  final Item item;
  final bool hasSymbol;
  final Color color;
  final int delayMs;
  final VoidCallback onSelect;

  @override
  State<_ItemTile> createState() => _ItemTileState();
}

class _ItemTileState extends State<_ItemTile> {
  Timer? _timer;
  Offset? _start;
  bool _pressed = false;

  void _down(PointerDownEvent e) {
    _start = e.position;
    setState(() => _pressed = true);
    _timer = Timer(Duration(milliseconds: widget.delayMs), () {
      if (mounted) setState(() => _pressed = false);
      widget.onSelect();
    });
  }

  void _move(PointerMoveEvent e) {
    // Moving far means the user is scrolling, not selecting.
    if (_start != null && (e.position - _start!).distance > 20) _cancel();
  }

  void _cancel([PointerEvent? _]) {
    _timer?.cancel();
    if (mounted && _pressed) setState(() => _pressed = false);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));

    final Widget body;
    if (widget.hasSymbol) {
      body = Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Expanded(
              child: Center(
                child: AspectRatio(
                  aspectRatio: 1,
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.all(6),
                    child: _Symbol(path: item.symbolPath),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                item.labelAm,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (item.labelEn != null)
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  item.labelEn!,
                  maxLines: 1,
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ),
          ],
        ),
      );
    } else {
      body = Padding(
        padding: const EdgeInsets.all(8),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  item.labelAm,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (item.labelEn != null) ...[
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    item.labelEn!,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    style: const TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    if (widget.delayMs <= 0) {
      return Material(
        color: widget.color,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: widget.onSelect, child: body),
      );
    }

    return Listener(
      onPointerDown: _down,
      onPointerMove: _move,
      onPointerUp: _cancel,
      onPointerCancel: _cancel,
      child: AnimatedOpacity(
        opacity: _pressed ? 0.6 : 1,
        duration: const Duration(milliseconds: 120),
        child: Material(color: widget.color, shape: shape, child: body),
      ),
    );
  }
}

class _Symbol extends StatelessWidget {
  const _Symbol({this.path});

  final String? path;

  @override
  Widget build(BuildContext context) {
    final p = path;
    if (p == null) return const SizedBox.shrink();
    Widget fallback(BuildContext c, Object e, StackTrace? s) =>
        const SizedBox.shrink();
    return p.startsWith('/')
        ? Image.file(File(p), fit: BoxFit.contain, errorBuilder: fallback)
        : Image.asset('assets/$p', fit: BoxFit.contain, errorBuilder: fallback);
  }
}
