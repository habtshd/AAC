import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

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
      // Turn edit mode off automatically and stop speech when app goes to background
      ref.read(editModeProvider.notifier).state = false;
      ref.read(audioServiceProvider).stop();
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
          // Long-press the lock to toggle caregiver edit mode (min 48x48 dp touch target).
          Semantics(
            button: true,
            label: editMode
                ? 'Caregiver edit mode active. Long press to lock.'
                : 'Board is locked. Long press to enter edit mode.',
            child: GestureDetector(
              onLongPress: _handleLockPress,
              child: Tooltip(
                message: editMode ? 'Lock edit mode' : 'Unlock edit mode',
                child: Container(
                  width: 48,
                  height: 48,
                  alignment: Alignment.center,
                  child: Icon(editMode ? Icons.lock_open : Icons.lock_outline),
                ),
              ),
            ),
          ),
          IconButton(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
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
    // The Core words category is always first (sort_order = 0) and
    // core-word positions must stay fixed across restarts for motor planning.
    final selectedId =
        ref.watch(selectedCategoryProvider) ?? categories.first.id;
    final selected = categories.firstWhere((c) => c.id == selectedId,
        orElse: () => categories.first);
    final settings = ref.watch(settingsProvider);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 600;
        if (isWide) {
          // Tablet & Landscape layout: Categories as vertical column on left (fixed width 168 dp)
          return Row(
            children: [
              SizedBox(
                width: 168,
                child: ListView.separated(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                  itemCount: categories.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (_, i) => _CategoryButton(
                    category: categories[i],
                    isSelected: categories[i].id == selected.id,
                    isHighContrast: settings.highContrast,
                    onTap: () => ref
                        .read(selectedCategoryProvider.notifier)
                        .state = categories[i].id,
                  ),
                ),
              ),
              const VerticalDivider(width: 1),
              Expanded(
                child: _ItemGrid(category: selected, isWide: true),
              ),
            ],
          );
        } else {
          // Phone / Portrait layout: Category tabs at top (at least 56 dp tall)
          return Column(
            children: [
              SizedBox(
                height: 72,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  itemCount: categories.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, i) => _CategoryButton(
                    category: categories[i],
                    isSelected: categories[i].id == selected.id,
                    isHighContrast: settings.highContrast,
                    onTap: () => ref
                        .read(selectedCategoryProvider.notifier)
                        .state = categories[i].id,
                  ),
                ),
              ),
              Expanded(
                child: _ItemGrid(category: selected, isWide: false),
              ),
            ],
          );
        }
      },
    );
  }
}

class _CategoryButton extends StatelessWidget {
  const _CategoryButton({
    required this.category,
    required this.isSelected,
    required this.isHighContrast,
    required this.onTap,
  });

  final Category category;
  final bool isSelected;
  final bool isHighContrast;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = Color(category.color);

    final ShapeBorder shape;
    final Color bgColor;
    final Color textColor;

    if (isHighContrast) {
      bgColor = Colors.black;
      textColor = Colors.white;
      shape = RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: isSelected ? Colors.white : color,
          width: isSelected ? 3.5 : 2.0,
        ),
      );
    } else {
      bgColor = isSelected ? color : color.withValues(alpha: 0.18);
      textColor = isSelected ? Colors.white : color;
      shape = RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      );
    }

    return Semantics(
      button: true,
      selected: isSelected,
      label: '${category.nameAm}, ${category.nameEn}',
      child: Material(
        color: bgColor,
        shape: shape,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minWidth: 88, minHeight: 56),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            alignment: Alignment.center,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    category.nameAm,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: textColor,
                    ),
                  ),
                  Text(
                    category.nameEn,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: isHighContrast
                          ? (isSelected ? Colors.white : Colors.white70)
                          : (isSelected ? Colors.white70 : color),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ItemGrid extends ConsumerWidget {
  const _ItemGrid({
    required this.category,
    required this.isWide,
  });

  final Category category;
  final bool isWide;

  bool _hasSymbol(String? path, Set<String> assets) {
    if (path == null || path.isEmpty) return false;
    if (path.startsWith('/') || File(path).isAbsolute) {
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
      data: (list) {
        if (list.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Text(
                'ምንም ቃላት አልተገኙም\n(No items in this category)',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 18, color: Colors.grey),
              ),
            ),
          );
        }

        return LayoutBuilder(
          builder: (context, constraints) {
            final gridWidth = constraints.maxWidth;
            // Ensure tiles are at least 88 dp wide
            final maxFittingColumns = ((gridWidth - 12) ~/ 100).clamp(2, 6);
            final effectiveColumns =
                math.min(settings.gridColumns, maxFittingColumns);

            return GridView.builder(
              padding: const EdgeInsets.all(12),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: effectiveColumns,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
              ),
              itemCount: list.length,
              itemBuilder: (context, i) {
                final item = list[i];
                final hasSymbol =
                    _hasSymbol(item.symbolPath, availableAssets);
                return _ItemTile(
                  key: ValueKey(item.id),
                  item: item,
                  hasSymbol: hasSymbol,
                  categoryColor: Color(category.color),
                  delayMs: settings.touchDelayMs,
                  highContrast: settings.highContrast,
                  textSize: settings.textSize,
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
            );
          },
        );
      },
    );
  }
}

class _ItemTile extends StatefulWidget {
  const _ItemTile({
    super.key,
    required this.item,
    required this.hasSymbol,
    required this.categoryColor,
    required this.delayMs,
    required this.highContrast,
    required this.textSize,
    required this.onSelect,
  });

  final Item item;
  final bool hasSymbol;
  final Color categoryColor;
  final int delayMs;
  final bool highContrast;
  final int textSize;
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

    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: widget.highContrast
          ? BorderSide(color: widget.categoryColor, width: 3)
          : BorderSide.none,
    );

    final tileColor = widget.highContrast ? Colors.black : widget.categoryColor;

    final amharicFontSize = widget.hasSymbol
        ? const [22.0, 28.0, 34.0][widget.textSize]
        : const [26.0, 32.0, 38.0][widget.textSize];

    final englishFontSize = const [12.0, 14.0, 16.0][widget.textSize];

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
                    child: ExcludeSemantics(
                      child: _Symbol(path: item.symbolPath),
                    ),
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
                style: TextStyle(
                  color: Colors.white,
                  fontSize: amharicFontSize,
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
                  style: TextStyle(
                      color: Colors.white70, fontSize: englishFontSize),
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
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: amharicFontSize,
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
                    style: TextStyle(
                        color: Colors.white70, fontSize: englishFontSize),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    final tileContent = Semantics(
      button: true,
      label:
          '${item.labelAm}${item.labelEn != null ? ', ${item.labelEn}' : ''}',
      child: widget.delayMs <= 0
          ? Material(
              color: tileColor,
              shape: shape,
              clipBehavior: Clip.antiAlias,
              child: InkWell(onTap: widget.onSelect, child: body),
            )
          : Listener(
              onPointerDown: _down,
              onPointerMove: _move,
              onPointerUp: _cancel,
              onPointerCancel: _cancel,
              child: AnimatedOpacity(
                opacity: _pressed ? 0.6 : 1,
                duration: const Duration(milliseconds: 120),
                child: Material(
                  color: tileColor,
                  shape: shape,
                  child: body,
                ),
              ),
            ),
    );

    return tileContent;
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
    return (p.startsWith('/') || File(p).isAbsolute)
        ? Image.file(File(p), fit: BoxFit.contain, errorBuilder: fallback)
        : Image.asset('assets/$p', fit: BoxFit.contain, errorBuilder: fallback);
  }
}
