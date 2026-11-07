import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models.dart';
import '../providers.dart';
import 'amharic_keyboard_dialog.dart';
import 'dialogs.dart';
import 'symbol_widget.dart';
import 'vocabulary_search_dialog.dart';

class MessageBar extends ConsumerStatefulWidget {
  const MessageBar({super.key});

  @override
  ConsumerState<MessageBar> createState() => _MessageBarState();
}

class _MessageBarState extends ConsumerState<MessageBar> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  final LayerLink _layerLink = LayerLink();
  final ValueNotifier<String> _searchQuery = ValueNotifier<String>('');
  final ScrollController _sentenceScrollController = ScrollController();

  OverlayEntry? _overlayEntry;
  bool _isFocused = false;
  int _lastMessageLength = 0;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChange);
  }

  void _onFocusChange() {
    setState(() => _isFocused = _focusNode.hasFocus);
    if (_focusNode.hasFocus && _searchController.text.trim().isNotEmpty) {
      _showOverlay();
    }
  }

  @override
  void dispose() {
    _hideOverlay();
    _focusNode.removeListener(_onFocusChange);
    _focusNode.dispose();
    _searchController.dispose();
    _searchQuery.dispose();
    _sentenceScrollController.dispose();
    super.dispose();
  }

  void _showOverlay() {
    if (_overlayEntry != null) return;
    _overlayEntry = _createOverlayEntry();
    Overlay.of(context).insert(_overlayEntry!);
  }

  void _hideOverlay() {
    _overlayEntry?.remove();
    _overlayEntry = null;
  }

  List<Item> _filterItems(String query, List<Item> allItems) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];

    final exact = <Item>[];
    final startsWith = <Item>[];
    final containsAm = <Item>[];
    final containsEn = <Item>[];

    for (final item in allItems) {
      final am = item.labelAm.toLowerCase();
      final en = (item.labelEn ?? '').toLowerCase();
      final slug = (item.slug ?? '').toLowerCase();

      if (am == q || en == q) {
        exact.add(item);
      } else if (am.startsWith(q) || en.startsWith(q)) {
        startsWith.add(item);
      } else if (am.contains(q)) {
        containsAm.add(item);
      } else if (en.contains(q) || slug.contains(q)) {
        containsEn.add(item);
      }
    }

    return [...exact, ...startsWith, ...containsAm, ...containsEn];
  }

  void _selectItem(Item item) {
    HapticFeedback.lightImpact();
    ref.read(messageProvider.notifier).add(item);
    ref.read(audioServiceProvider).speak([item]);
    _searchController.clear();
    _searchQuery.value = '';
    _hideOverlay();
    _focusNode.requestFocus();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_sentenceScrollController.hasClients) {
        _sentenceScrollController.animateTo(
          _sentenceScrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _handleSubmitted(String text, List<Item> allItems) {
    final results = _filterItems(text, allItems);
    if (results.isNotEmpty) {
      _selectItem(results.first);
    } else if (text.trim().isNotEmpty) {
      final customItem = Item(
        id: -DateTime.now().millisecondsSinceEpoch,
        categoryId: -1,
        labelAm: text.trim(),
      );
      _selectItem(customItem);
    }
  }

  OverlayEntry _createOverlayEntry() {
    final renderBox = context.findRenderObject() as RenderBox?;
    final size = renderBox?.size ?? const Size(600, 56);

    return OverlayEntry(
      builder: (ctx) {
        return Consumer(
          builder: (context, ref, _) {
            final settings = ref.watch(settingsProvider);
            final isHighContrast = settings.highContrast;
            final allItems = ref.watch(allItemsProvider).valueOrNull ?? const [];
            final categories = ref.watch(categoriesProvider).valueOrNull ?? const [];
            final catMap = {for (final c in categories) c.id: c.nameAm};

            final cardBg = isHighContrast ? const Color(0xFF1E1E1E) : Colors.white;
            final textColor = isHighContrast ? Colors.white : Colors.black87;

        return Stack(
          children: [
            // Barrier to dismiss overlay on tap outside
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () {
                  _hideOverlay();
                  _focusNode.unfocus();
                },
              ),
            ),

            // Dropdown results anchored under message bar
            Positioned(
              top: 0,
              left: 0,
              child: CompositedTransformFollower(
                link: _layerLink,
                showWhenUnlinked: false,
                offset: const Offset(0, 58),
                child: SizedBox(
                  width: size.width.clamp(320.0, 720.0),
                  child: Material(
                  elevation: 10,
                  borderRadius: BorderRadius.circular(16),
                  color: cardBg,
                  shadowColor: Colors.black.withValues(alpha: 0.3),
                  child: Container(
                    constraints: const BoxConstraints(maxHeight: 360),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isHighContrast
                            ? Colors.white70
                            : const Color(0xFF1976D2).withValues(alpha: 0.4),
                        width: 1.5,
                      ),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    child: ValueListenableBuilder<String>(
                      valueListenable: _searchQuery,
                      builder: (context, query, _) {
                        final results = _filterItems(query, allItems);

                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Header: Query stats & Actions
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    const Icon(Icons.search, size: 18, color: Color(0xFF1976D2)),
                                    const SizedBox(width: 6),
                                    Text(
                                      'የተገኙ ቃላት (Found): ${results.length}',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold,
                                        color: isHighContrast
                                            ? Colors.white70
                                            : Colors.grey.shade800,
                                      ),
                                    ),
                                  ],
                                ),
                                Row(
                                  children: [
                                    TextButton.icon(
                                      style: TextButton.styleFrom(
                                        visualDensity: VisualDensity.compact,
                                        padding: const EdgeInsets.symmetric(horizontal: 6),
                                      ),
                                      icon: const Icon(Icons.keyboard_alt_outlined, size: 16),
                                      label: const Text('ኪቦርድ', style: TextStyle(fontSize: 12)),
                                      onPressed: () {
                                        _hideOverlay();
                                        showAmharicKeyboardDialog(context, ref);
                                      },
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.close, size: 18),
                                      visualDensity: VisualDensity.compact,
                                      tooltip: 'ዝጋ (Close)',
                                      onPressed: () {
                                        _hideOverlay();
                                        _focusNode.unfocus();
                                      },
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            const Divider(height: 12),

                            // Results list or Empty State
                            Flexible(
                              child: results.isEmpty
                                  ? Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 20),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.search_off,
                                            size: 40,
                                            color: isHighContrast ? Colors.grey : Colors.grey.shade400,
                                          ),
                                          const SizedBox(height: 8),
                                          Text(
                                            'ምንም ቃል አልተገኘም (No words matched "$query")',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              fontWeight: FontWeight.w600,
                                              fontSize: 14,
                                              color: textColor,
                                            ),
                                          ),
                                          if (query.trim().isNotEmpty) ...[
                                            const SizedBox(height: 12),
                                            FilledButton.icon(
                                              icon: const Icon(Icons.add, size: 18),
                                              label: Text('እንደ ቃል አክል "$query"'),
                                              onPressed: () {
                                                _handleSubmitted(query, allItems);
                                              },
                                            ),
                                          ],
                                        ],
                                      ),
                                    )
                                  : ListView.separated(
                                      shrinkWrap: true,
                                      itemCount: results.length,
                                      separatorBuilder: (_, __) => const Divider(height: 1),
                                      itemBuilder: (context, index) {
                                        final item = results[index];
                                        final catName = catMap[item.categoryId] ?? '';

                                        return ListTile(
                                          dense: true,
                                          contentPadding:
                                              const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                          leading: SizedBox(
                                            width: 38,
                                            height: 38,
                                            child: AacSymbol(
                                              path: item.symbolPath,
                                              slug: item.slug ?? '',
                                              size: 34,
                                            ),
                                          ),
                                          title: Row(
                                            children: [
                                              Text(
                                                item.labelAm,
                                                style: TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 16,
                                                  color: textColor,
                                                ),
                                              ),
                                              if (item.labelEn != null &&
                                                  item.labelEn!.isNotEmpty) ...[
                                                const SizedBox(width: 8),
                                                Text(
                                                  '(${item.labelEn})',
                                                  style: TextStyle(
                                                    fontSize: 13,
                                                    color: isHighContrast
                                                        ? Colors.grey.shade400
                                                        : Colors.grey.shade600,
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                          trailing: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              if (catName.isNotEmpty)
                                                Container(
                                                  padding: const EdgeInsets.symmetric(
                                                      horizontal: 8, vertical: 2),
                                                  decoration: BoxDecoration(
                                                    color: const Color(0xFF1976D2)
                                                        .withValues(alpha: 0.12),
                                                    borderRadius: BorderRadius.circular(10),
                                                  ),
                                                  child: Text(
                                                    catName,
                                                    style: const TextStyle(
                                                      fontSize: 11,
                                                      fontWeight: FontWeight.w600,
                                                      color: Color(0xFF0D47A1),
                                                    ),
                                                  ),
                                                ),
                                              const SizedBox(width: 4),
                                              IconButton(
                                                icon: const Icon(Icons.volume_up,
                                                    size: 20, color: Color(0xFF1976D2)),
                                                tooltip: 'አሰማ (Play audio)',
                                                onPressed: () {
                                                  ref.read(audioServiceProvider).speak([item]);
                                                },
                                              ),
                                            ],
                                          ),
                                          onTap: () => _selectItem(item),
                                        );
                                      },
                                    ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
          ],
        );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final message = ref.watch(messageProvider);
    final isSpeaking = ref.watch(isSpeakingProvider);
    final settings = ref.watch(settingsProvider);
    final allItems = ref.watch(allItemsProvider).valueOrNull ?? const [];
    final scheme = Theme.of(context).colorScheme;

    final chipFontSize = const [20.0, 26.0, 32.0][settings.textSize];
    final barHeight =
        settings.textSize == 2 ? 74.0 : (settings.textSize == 1 ? 66.0 : 56.0);

    // Auto-scroll when new message items arrive
    if (message.length != _lastMessageLength) {
      _lastMessageLength = message.length;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_sentenceScrollController.hasClients) {
          _sentenceScrollController.animateTo(
            _sentenceScrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
          );
        }
      });
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 720;

        Widget buildLogo() {
          return PopupMenuButton<String>(
            tooltip: 'ምናሌ (Menu)',
            offset: const Offset(0, 48),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            onSelected: (val) {
              switch (val) {
                case 'search':
                  _focusNode.requestFocus();
                  showVocabularySearchDialog(context, ref);
                  break;
                case 'keyboard':
                  showAmharicKeyboardDialog(context, ref);
                  break;
                case 'saved':
                  showSavedSentencesDialog(context, ref);
                  break;
                case 'settings':
                  showSettingsSheet(context);
                  break;
                case 'add':
                  showAddItemDialog(context, ref);
                  break;
                case 'clear':
                  ref.read(messageProvider.notifier).clear();
                  break;
              }
            },
            itemBuilder: (ctx) => [
              const PopupMenuItem(
                value: 'search',
                child: Row(
                  children: [
                    Icon(Icons.search, color: Color(0xFF1E88E5)),
                    SizedBox(width: 10),
                    Text('ፈልግ (Search)'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'keyboard',
                child: Row(
                  children: [
                    Icon(Icons.keyboard_alt_outlined, color: Color(0xFF1E88E5)),
                    SizedBox(width: 10),
                    Text('ኪቦርድ (Keyboard)'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'saved',
                child: Row(
                  children: [
                    Icon(Icons.bookmark_outline, color: Color(0xFF1E88E5)),
                    SizedBox(width: 10),
                    Text('አስታዉስ/አስቀምጥ (Saved)'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'settings',
                child: Row(
                  children: [
                    Icon(Icons.settings_outlined, color: Colors.grey),
                    SizedBox(width: 10),
                    Text('ቅንብሮች (Settings)'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'add',
                child: Row(
                  children: [
                    Icon(Icons.add_circle_outline, color: Colors.red),
                    SizedBox(width: 10),
                    Text('አዲስ ቃል (Add Word)'),
                  ],
                ),
              ),
              if (message.isNotEmpty)
                const PopupMenuItem(
                  value: 'clear',
                  child: Row(
                    children: [
                      Icon(Icons.delete_sweep_outlined, color: Colors.red),
                      SizedBox(width: 10),
                      Text('ሁሉንም አጽዳ (Clear All)'),
                    ],
                  ),
                ),
            ],
            child: Semantics(
              button: true,
              label: 'አማርኛ AAC Logo and Menu',
              child: Container(
                height: 48,
                padding: const EdgeInsets.symmetric(horizontal: 2),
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
                    if (isWide) ...[
                      const SizedBox(width: 5),
                      const Text(
                        'አማርኛ AAC',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ],
                    const SizedBox(width: 2),
                    const Icon(Icons.arrow_drop_down, size: 18, color: Colors.grey),
                  ],
                ),
              ),
            ),
          );
        }

        Widget buildSentenceArea() {
          return CompositedTransformTarget(
            link: _layerLink,
            child: Container(
              height: barHeight,
              decoration: BoxDecoration(
                color: settings.highContrast ? Colors.black : scheme.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: _isFocused
                      ? const Color(0xFF1976D2)
                      : (settings.highContrast
                          ? Colors.white
                          : scheme.outline.withValues(alpha: 0.3)),
                  width: _isFocused ? 2.0 : (settings.highContrast ? 2.0 : 1.5),
                ),
                boxShadow: _isFocused
                    ? [
                        BoxShadow(
                          color: const Color(0xFF1976D2).withValues(alpha: 0.2),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ]
                    : null,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: Row(
                children: [
                  // Search icon
                  GestureDetector(
                    onTap: () {
                      _focusNode.requestFocus();
                      if (_searchController.text.trim().isNotEmpty) {
                        _showOverlay();
                      }
                    },
                    child: Padding(
                      padding: const EdgeInsets.only(left: 4, right: 6),
                      child: Icon(
                        Icons.search,
                        size: 22,
                        color: _isFocused
                            ? const Color(0xFF1976D2)
                            : (settings.highContrast
                                ? Colors.white70
                                : Colors.grey.shade600),
                      ),
                    ),
                  ),

                  // Scrollable Sentence Chips + Inline Search TextField
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _focusNode.requestFocus(),
                      child: SingleChildScrollView(
                        controller: _sentenceScrollController,
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            // Render existing sentence chips
                            for (var i = 0; i < message.length; i++) ...[
                              Semantics(
                                button: true,
                                label: '${message[i].labelAm}, tap to speak, remove on x',
                                child: InputChip(
                                  backgroundColor: settings.highContrast
                                      ? const Color(0xFF262626)
                                      : scheme.surfaceContainerHighest,
                                  avatar: AacSymbol(
                                    path: message[i].symbolPath,
                                    slug: message[i].slug ?? 'item_${message[i].id}',
                                    wordType: message[i].wordType,
                                    size: 22,
                                    animate: settings.animateSymbols ?? true,
                                  ),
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
                                  onPressed: () {
                                    HapticFeedback.lightImpact();
                                    ref.read(audioServiceProvider).speak([message[i]]);
                                  },
                                  deleteIcon: const Icon(Icons.close, size: 16),
                                  onDeleted: () {
                                    HapticFeedback.lightImpact();
                                    ref.read(messageProvider.notifier).removeAt(i);
                                  },
                                ),
                              ),
                              const SizedBox(width: 4),
                            ],

                            // Inline Search TextField inside the sentence bar
                            ConstrainedBox(
                              constraints: BoxConstraints(
                                minWidth: message.isEmpty ? 220 : 120,
                              ),
                              child: IntrinsicWidth(
                                child: TextField(
                                  controller: _searchController,
                                  focusNode: _focusNode,
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w500,
                                    color: settings.highContrast
                                        ? Colors.white
                                        : scheme.onSurface,
                                  ),
                                  decoration: InputDecoration(
                                    hintText: message.isEmpty
                                        ? 'ቃል ይፈልጉ... (Search all vocabulary)'
                                        : '+ ቃል ፈልግ...',
                                    hintStyle: TextStyle(
                                      fontSize: 14,
                                      color: settings.highContrast
                                          ? Colors.white54
                                          : Colors.grey.shade500,
                                    ),
                                    isDense: true,
                                    border: InputBorder.none,
                                    contentPadding: const EdgeInsets.symmetric(
                                        horizontal: 6, vertical: 8),
                                  ),
                                  onChanged: (text) {
                                    _searchQuery.value = text;
                                    if (text.trim().isNotEmpty) {
                                      _showOverlay();
                                    } else {
                                      _hideOverlay();
                                    }
                                  },
                                  onSubmitted: (text) =>
                                      _handleSubmitted(text, allItems),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  // Clear search query button
                  ValueListenableBuilder<String>(
                    valueListenable: _searchQuery,
                    builder: (_, q, __) {
                      if (q.isEmpty) return const SizedBox.shrink();
                      return IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        tooltip: 'አጽዳ (Clear search)',
                        visualDensity: VisualDensity.compact,
                        onPressed: () {
                          _searchController.clear();
                          _searchQuery.value = '';
                          _hideOverlay();
                        },
                      );
                    },
                  ),

                  // Refresh / Clear sentence button
                  Semantics(
                    button: true,
                    label: 'Refresh sentence bar',
                    child: IconButton(
                      icon: const Icon(Icons.refresh, size: 22),
                      tooltip: 'አድስ (Refresh)',
                      onPressed: message.isEmpty && _searchController.text.isEmpty
                          ? null
                          : () {
                              HapticFeedback.lightImpact();
                              _searchController.clear();
                              _searchQuery.value = '';
                              _hideOverlay();
                              ref.read(messageProvider.notifier).clear();
                            },
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        Widget buildSpeakButton({bool compact = false}) {
          return Semantics(
            button: true,
            label: isSpeaking ? 'Stop speaking' : 'Speak message',
            child: FilledButton(
              style: FilledButton.styleFrom(
                padding: compact
                    ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
                    : const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                minimumSize: compact ? const Size(44, 44) : const Size(96, 52),
                backgroundColor: isSpeaking
                    ? const Color(0xFF1976D2)
                    : const Color(0xFF2E7D32),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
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
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isSpeaking ? Icons.stop : Icons.volume_up,
                    size: compact ? 22 : 24,
                  ),
                  if (!compact) ...[
                    const SizedBox(width: 4),
                    const Text(
                      'Speak',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                  ],
                ],
              ),
            ),
          );
        }

        Widget buildBackspaceButton({bool compact = false}) {
          return Semantics(
            button: true,
            label: 'Delete last word',
            child: IconButton(
              constraints: BoxConstraints(
                minWidth: compact ? 40 : 48,
                minHeight: compact ? 44 : 48,
              ),
              padding: compact ? EdgeInsets.zero : const EdgeInsets.all(8),
              iconSize: compact ? 22 : 24,
              tooltip: 'Delete last',
              icon: const Icon(Icons.backspace_outlined),
              onPressed: message.isEmpty
                  ? null
                  : () {
                      HapticFeedback.lightImpact();
                      ref.read(messageProvider.notifier).backspace();
                    },
            ),
          );
        }

        Widget buildToolbarButtons({bool compact = false}) {
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              buildSpeakButton(compact: compact),
              const SizedBox(width: 2),
              buildBackspaceButton(compact: compact),

              // ሰርዝ (Clear all)
              Semantics(
                button: true,
                label: 'Clear entire sentence',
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
                  onPressed: () {
                    _focusNode.requestFocus();
                    showVocabularySearchDialog(context, ref);
                  },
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
                Row(
                  children: [
                    buildLogo(),
                    const SizedBox(width: 4),
                    Expanded(child: buildSentenceArea()),
                    const SizedBox(width: 4),
                    buildSpeakButton(compact: true),
                    buildBackspaceButton(compact: true),
                  ],
                ),
            ],
          ),
        );
      },
    );
  }
}
