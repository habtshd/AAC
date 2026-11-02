import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show AssetManifest, HapticFeedback, rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models.dart';
import '../providers.dart';
import 'dialogs.dart';
import 'message_bar.dart';
import 'settings_screen.dart';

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
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'Settings & About',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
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
                    onTap: () {
                      ref.read(selectedCategoryProvider.notifier).state =
                          categories[i].id;
                      ref.read(selectedSubcategoryProvider.notifier).state =
                          null;
                    },
                  ),
                ),
              ),
              const VerticalDivider(width: 1),
              Expanded(
                child: _CategoryContent(
                  category: selected,
                  isWide: true,
                  onGoHome: () {
                    ref.read(selectedCategoryProvider.notifier).state =
                        categories.first.id;
                    ref.read(selectedSubcategoryProvider.notifier).state = null;
                  },
                ),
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
                    onTap: () {
                      ref.read(selectedCategoryProvider.notifier).state =
                          categories[i].id;
                      ref.read(selectedSubcategoryProvider.notifier).state =
                          null;
                    },
                  ),
                ),
              ),
              Expanded(
                child: _CategoryContent(
                  category: selected,
                  isWide: false,
                  onGoHome: () {
                    ref.read(selectedCategoryProvider.notifier).state =
                        categories.first.id;
                    ref.read(selectedSubcategoryProvider.notifier).state = null;
                  },
                ),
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

  IconData _iconForCategory(String slug) {
    switch (slug) {
      case 'core':
        return Icons.home_rounded;
      case 'feelings':
        return Icons.sentiment_satisfied_alt_rounded;
      case 'food':
      case 'eat':
        return Icons.restaurant_rounded;
      case 'objects':
        return Icons.category_rounded;
      case 'people':
        return Icons.people_alt_rounded;
      case 'social':
        return Icons.chat_bubble_outline_rounded;
      default:
        return Icons.folder_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = Color(category.color);
    final icon = _iconForCategory(category.slug);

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
      bgColor = isSelected ? color : color.withValues(alpha: 0.16);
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
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            alignment: Alignment.center,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    icon,
                    size: 20,
                    color: isHighContrast
                        ? (isSelected ? Colors.white : color)
                        : (isSelected ? Colors.white : color),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    category.nameAm,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: textColor,
                    ),
                  ),
                  Text(
                    category.nameEn,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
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

class _CategoryContent extends ConsumerWidget {
  const _CategoryContent({
    required this.category,
    required this.isWide,
    required this.onGoHome,
  });

  final Category category;
  final bool isWide;
  final VoidCallback onGoHome;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isCore = category.slug == 'core';
    final subcategories = ref.watch(subcategoriesProvider(category.id));
    final selectedSubId = ref.watch(selectedSubcategoryProvider);

    return Column(
      children: [
        // 1. If Core board, show the Quick-Access Row on top
        if (isCore)
          const _QuickAccessRow()
        // 2. If non-Core category, show Back Button & Subcategory Chips
        else
          Container(
            height: 52,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            color: Theme.of(context).colorScheme.surfaceContainerLow,
            child: Row(
              children: [
                // Back to Home button (Grey)
                FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.grey.shade300,
                    foregroundColor: Colors.black87,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    minimumSize: const Size(48, 40),
                  ),
                  icon: const Icon(Icons.arrow_back, size: 18),
                  label: const Text('ዋና (Home)'),
                  onPressed: onGoHome,
                ),
                const SizedBox(width: 8),
                const VerticalDivider(width: 1),
                const SizedBox(width: 8),

                // Subcategory Filter Chips
                Expanded(
                  child: subcategories.when(
                    data: (subs) {
                      if (subs.isEmpty) return const SizedBox.shrink();

                      return ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: subs.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 6),
                        itemBuilder: (context, i) {
                          final sub = subs[i];
                          final isAll = sub.slug == 'all';
                          final isSelected = isAll
                              ? selectedSubId == null
                              : selectedSubId == sub.id;

                          return FilterChip(
                            selected: isSelected,
                            label: Text('${sub.nameAm} (${sub.nameEn})'),
                            onSelected: (_) {
                              ref
                                  .read(selectedSubcategoryProvider.notifier)
                                  .state = isAll ? null : sub.id;
                            },
                          );
                        },
                      );
                    },
                    loading: () => const SizedBox.shrink(),
                    error: (_, __) => const SizedBox.shrink(),
                  ),
                ),
              ],
            ),
          ),

        // 3. Grid of tiles
        Expanded(
          child: _ItemGrid(category: category, isWide: isWide),
        ),
      ],
    );
  }
}

class _QuickAccessRow extends ConsumerWidget {
  const _QuickAccessRow();

  static const List<({String am, String en, String audio, IconData icon, Color color})>
      _quickItems = [
    (am: 'አዎ', en: 'Yes', audio: 'core.yes.mp3', icon: Icons.check_circle_outline, color: Color(0xFF2E7D32)),
    (am: 'አይ', en: 'No', audio: 'core.no.mp3', icon: Icons.cancel_outlined, color: Color(0xFFC62828)),
    (am: 'ተጨማሪ', en: 'More', audio: 'core.more.mp3', icon: Icons.add_circle_outline, color: Color(0xFFE65100)),
    (am: 'ውሃ', en: 'Water', audio: 'core.water.mp3', icon: Icons.water_drop_outlined, color: Color(0xFF1565C0)),
    (am: 'እርዳኝ', en: 'Help me', audio: 'core.help.mp3', icon: Icons.front_hand_outlined, color: Color(0xFF7B1FA2)),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        border: Border(
          bottom: BorderSide(
            color: Colors.black.withValues(alpha: 0.08),
            width: 1,
          ),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFF7B1FA2).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Text(
              'ፈጣን\n(Quick)',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: Color(0xFF7B1FA2),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SizedBox(
              height: 52,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _quickItems.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, i) {
                  final it = _quickItems[i];
                  return Semantics(
                    button: true,
                    label: '${it.am}, ${it.en}',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () {
                        HapticFeedback.lightImpact();
                        final item = Item(
                          id: -10 - i,
                          categoryId: 1,
                          labelAm: it.am,
                          labelEn: it.en,
                          audioPath: 'audio/am/${it.audio}',
                          isQuickAccess: true,
                        );
                        ref.read(messageProvider.notifier).add(item);
                        ref.read(audioServiceProvider).speak([item],
                            gapMs: settings.clipGapMs);
                      },
                      child: Container(
                        constraints:
                            const BoxConstraints(minWidth: 84, minHeight: 48),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: settings.highContrast
                              ? Colors.black
                              : it.color.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: settings.highContrast
                                ? Colors.white
                                : it.color.withValues(alpha: 0.7),
                            width: settings.highContrast ? 2 : 1.5,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(it.icon, size: 20, color: it.color),
                            const SizedBox(width: 6),
                            Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  it.am,
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                    color: settings.highContrast
                                        ? Colors.white
                                        : Colors.black87,
                                  ),
                                ),
                                Text(
                                  it.en,
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: settings.highContrast
                                        ? Colors.white70
                                        : Colors.black54,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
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

            // Determine target columns based on Basic vs Advanced mode
            final targetColumns = settings.layoutMode == 'basic'
                ? (isWide ? 4 : 3)
                : (isWide ? 6 : math.max(settings.gridColumns, 4));

            final effectiveColumns =
                math.min(targetColumns, maxFittingColumns);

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
  DateTime _lastTap = DateTime.fromMillisecondsSinceEpoch(0);

  void _triggerSelect() {
    final now = DateTime.now();
    if (now.difference(_lastTap).inMilliseconds < 150) return; // 150ms debounce
    _lastTap = now;
    widget.onSelect();
  }

  void _down(PointerDownEvent e) {
    _start = e.position;
    setState(() => _pressed = true);
    _timer = Timer(Duration(milliseconds: widget.delayMs), () {
      if (mounted) setState(() => _pressed = false);
      _triggerSelect();
    });
  }

  void _move(PointerMoveEvent e) {
    if (_start != null && (e.position - _start!).distance > 20) _cancel();
  }

  void _cancel([PointerEvent? _]) {
    _timer?.cancel();
    if (mounted && _pressed) setState(() => _pressed = false);
  }

  void _showRelatedWordsDialog() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${widget.item.labelAm} - ተዛማጅ ቃላት (Related Words)'),
        content: Text(
          'ተዛማጅ ቅርጾች ለ "${widget.item.labelAm}"\n(Related grammatical forms/phrases for ${widget.item.labelEn ?? widget.item.labelAm})',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('ዝጋ (Close)'),
          ),
        ],
      ),
    );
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

    final tileWithBadge = Stack(
      children: [
        Positioned.fill(child: body),
        // Plus Badge for expandable related words
        if (item.hasRelated)
          Positioned(
            top: 6,
            right: 6,
            child: Semantics(
              label: 'ተዛማጅ ቃላት አሉት (Has related forms)',
              child: GestureDetector(
                onTap: _showRelatedWordsDialog,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.2),
                        blurRadius: 3,
                      )
                    ],
                  ),
                  child: Icon(
                    Icons.add,
                    size: 16,
                    color: widget.categoryColor,
                  ),
                ),
              ),
            ),
          ),
      ],
    );

    final tileContent = Semantics(
      button: true,
      label:
          '${item.labelAm}${item.labelEn != null ? ', ${item.labelEn}' : ''}',
      child: widget.delayMs <= 0
          ? Material(
              color: tileColor,
              shape: shape,
              clipBehavior: Clip.antiAlias,
              child: InkWell(onTap: _triggerSelect, child: tileWithBadge),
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
                  child: tileWithBadge,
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
