import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models.dart';
import '../providers.dart';
import '../services/prediction_service.dart';
import 'amharic_keyboard_dialog.dart';
import 'about_developer_page.dart';
import 'dialogs.dart';
import 'pro_subscription_page.dart';
import 'sentences_page.dart';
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
  int _sentenceRotationOffset = 0;
  int _rotationTapGen = 0;
  String _lastSentenceSetKey = '';
  bool _isApplyingSentence = false;
  String? _speakingSentenceText;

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
      final om = (item.labelOm ?? '').toLowerCase();
      final ti = (item.labelTi ?? '').toLowerCase();
      final slug = (item.slug ?? '').toLowerCase();

      if (am == q || en == q || om == q || ti == q) {
        exact.add(item);
      } else if (am.startsWith(q) ||
          en.startsWith(q) ||
          om.startsWith(q) ||
          ti.startsWith(q)) {
        startsWith.add(item);
      } else if (am.contains(q) || om.contains(q) || ti.contains(q)) {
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
            final lang = settings.resolvedLanguage;
            final allItems = ref.watch(allItemsProvider).valueOrNull ?? const [];
            final categories = ref.watch(categoriesProvider).valueOrNull ?? const [];
            final catMap = {for (final c in categories) c.id: c.primaryName(lang)};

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
                                                item.primaryLabel(lang),
                                                style: TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 16,
                                                  color: textColor,
                                                ),
                                              ),
                                              if (item.secondaryLabel(lang) != null) ...[
                                                const SizedBox(width: 8),
                                                Text(
                                                  '(${item.secondaryLabel(lang)})',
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
        settings.textSize == 2 ? 56.0 : (settings.textSize == 1 ? 52.0 : 48.0);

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

        final isDedicated =
            ref.watch(dedicatedModeProvider.select((d) => d.isActive));
        final isPro =
            ref.watch(subscriptionProvider.select((s) => s.isPro));

        Widget buildLogo() {
          return Semantics(
            button: !isDedicated,
            label: 'Ethio AAC',
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: isDedicated ? null : () => showSettingsSheet(context),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ClipRRect(
                      key: const Key('app_header_logo'),
                      borderRadius: BorderRadius.circular(9),
                      child: Image.asset(
                        'assets/logo/app_logo_liquid_glass.png',
                        width: 34,
                        height: 34,
                        fit: BoxFit.cover,
                      ),
                    ),
                    if (isWide) ...[
                      const SizedBox(width: 6),
                      Text(
                        'Ethio AAC',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: settings.highContrast
                              ? Colors.white
                              : const Color(0xFF1E293B),
                          letterSpacing: -0.2,
                        ),
                      ),
                    ],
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
                color: settings.highContrast ? Colors.black : Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: _isFocused
                      ? const Color(0xFF1976D2)
                      : (settings.highContrast
                          ? Colors.white
                          : Colors.grey.shade300),
                  width: _isFocused ? 2.0 : 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: _isFocused
                        ? const Color(0xFF1976D2).withValues(alpha: 0.25)
                        : Colors.black.withValues(alpha: 0.08),
                    blurRadius: _isFocused ? 8 : 4,
                    offset: const Offset(0, 2),
                  ),
                ],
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
                      padding: const EdgeInsets.only(left: 4, right: 4),
                      child: Icon(
                        Icons.search_rounded,
                        size: 20,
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
                                label: '${message[i].primaryLabel(settings.resolvedLanguage)}, tap to speak, remove on x',
                                child: InputChip(
                                  elevation: settings.highContrast ? 0.0 : 1.5,
                                  shadowColor: Colors.black.withValues(alpha: 0.12),
                                  backgroundColor: settings.highContrast
                                      ? const Color(0xFF262626)
                                      : const Color(0xFFF1F5F9),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    side: BorderSide(
                                      color: settings.highContrast
                                          ? Colors.white38
                                          : Colors.grey.shade300,
                                      width: 1.0,
                                    ),
                                  ),
                                  labelPadding: const EdgeInsets.symmetric(
                                      horizontal: 4, vertical: 1),
                                  label: Text(
                                    message[i].primaryLabel(settings.resolvedLanguage),
                                    style: TextStyle(
                                      fontSize: chipFontSize,
                                      fontWeight: FontWeight.w600,
                                      fontFamily: 'NotoSansEthiopic',
                                      color: settings.highContrast
                                          ? Colors.white
                                          : const Color(0xFF1E293B),
                                    ),
                                  ),
                                  onPressed: () {
                                    HapticFeedback.lightImpact();
                                    ref.read(audioServiceProvider).speak([message[i]]);
                                  },
                                  deleteIcon: const Icon(Icons.close_rounded, size: 16),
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
                                        ? 'ቃል ይፈልጉ... (Search...)'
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
                elevation: settings.highContrast ? 0.0 : 2.5,
                shadowColor: (isSpeaking
                        ? const Color(0xFF0288D1)
                        : const Color(0xFF2E7D32))
                    .withValues(alpha: 0.35),
                padding: compact
                    ? const EdgeInsets.symmetric(horizontal: 8, vertical: 6)
                    : const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                minimumSize: compact ? const Size(44, 44) : const Size(78, 48),
                backgroundColor: isSpeaking
                    ? const Color(0xFF0288D1)
                    : const Color(0xFF2E7D32),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                    color: settings.highContrast
                        ? Colors.white
                        : Colors.white.withValues(alpha: 0.35),
                    width: 1.2,
                  ),
                ),
              ),
              onPressed: () {
                if (isSpeaking) {
                  ref.read(audioServiceProvider).stop();
                } else {
                  if (message.isEmpty) return;
                  final lang = settings.resolvedLanguage;
                  if (lang == 'en') {
                    if (message.length > 1) {
                      final composed =
                          PredictionService.composeNaturalEnglish(message);
                      ref.read(audioServiceProvider).speakSentence(
                            composed.text,
                            audioPath: composed.audioPath,
                            fallbackItems: message,
                            gapMs: settings.clipGapMs,
                          );
                    } else {
                      ref.read(audioServiceProvider).speak(message,
                          gapMs: settings.clipGapMs);
                    }
                  } else if (lang == 'om' || lang == 'ti') {
                    final amText = message.map((e) => e.labelAm).join(' ');
                    final localText = message
                        .map((e) => e.primaryLabel(lang))
                        .join(' ');
                    final sentenceAudio =
                        PredictionService.sentenceAudioPathFor(amText);
                    if (sentenceAudio != null && message.length > 1) {
                      ref.read(audioServiceProvider).speakSentence(
                            localText,
                            audioPath: sentenceAudio,
                            fallbackItems: message,
                            gapMs: settings.clipGapMs,
                          );
                    } else {
                      ref.read(audioServiceProvider).speak(message,
                          gapMs: settings.clipGapMs);
                    }
                  } else {
                    final fullText = message.map((e) => e.labelAm).join(' ');
                    final sentenceAudio =
                        PredictionService.sentenceAudioPathFor(fullText);
                    if (sentenceAudio != null && message.length > 1) {
                      ref.read(audioServiceProvider).speakSentence(
                            fullText,
                            audioPath: sentenceAudio,
                            fallbackItems: message,
                            gapMs: settings.clipGapMs,
                          );
                    } else {
                      ref.read(audioServiceProvider).speak(message,
                          gapMs: settings.clipGapMs);
                    }
                  }
                  ref.read(repositoryProvider).recordSentenceTransitions(message);
                  ref.invalidate(learnedTransitionsProvider);
                }
              },
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isSpeaking ? Icons.stop_rounded : Icons.volume_up_rounded,
                    size: compact ? 20 : 22,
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

        ButtonStyle modernTonalStyle({
          required Color bgLight,
          required Color fgLight,
          Color? borderHc,
        }) {
          return IconButton.styleFrom(
            elevation: 0,
            backgroundColor:
                settings.highContrast ? const Color(0xFF212121) : bgLight,
            foregroundColor: settings.highContrast ? Colors.white : fgLight,
            disabledBackgroundColor: settings.highContrast
                ? const Color(0xFF1A1A1A)
                : const Color(0xFFF8FAFC),
            disabledForegroundColor:
                settings.highContrast ? Colors.white30 : Colors.grey.shade400,
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: settings.highContrast
                  ? BorderSide(color: borderHc ?? Colors.white38, width: 1.0)
                  : BorderSide.none,
            ),
          );
        }

        Widget buildBackspaceButton({bool compact = false}) {
          return Semantics(
            button: true,
            label: 'Delete last word',
            child: IconButton(
              constraints: BoxConstraints(
                minWidth: compact ? 40 : 44,
                minHeight: compact ? 44 : 46,
              ),
              padding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
              iconSize: compact ? 20 : 21,
              tooltip: 'Delete last',
              style: modernTonalStyle(
                bgLight: const Color(0xFFF1F5F9),
                fgLight: const Color(0xFF334155),
              ),
              icon: const Icon(Icons.backspace_rounded),
              onPressed: message.isEmpty
                  ? null
                  : () {
                      HapticFeedback.lightImpact();
                      ref.read(messageProvider.notifier).backspace();
                    },
            ),
          );
        }

        Widget buildClearButton({bool compact = false}) {
          return Semantics(
            button: true,
            label: 'Clear entire sentence',
            child: IconButton(
              constraints: BoxConstraints(
                minWidth: compact ? 40 : 44,
                minHeight: compact ? 44 : 46,
              ),
              padding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
              iconSize: compact ? 20 : 22,
              style: modernTonalStyle(
                bgLight: const Color(0xFFFEF2F2),
                fgLight: const Color(0xFFDC2626),
                borderHc: Colors.red.shade300,
              ),
              tooltip: 'Clear',
              icon: const Icon(Icons.delete_sweep_rounded),
              onPressed: message.isEmpty
                  ? null
                  : () {
                      HapticFeedback.lightImpact();
                      ref.read(messageProvider.notifier).clear();
                    },
            ),
          );
        }

        Widget buildSearchButton({bool compact = false}) {
          return Semantics(
            button: true,
            label: 'Search vocabulary',
            child: IconButton(
              constraints: BoxConstraints(
                minWidth: compact ? 40 : 44,
                minHeight: compact ? 44 : 46,
              ),
              padding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
              iconSize: compact ? 20 : 22,
              style: modernTonalStyle(
                bgLight: const Color(0xFFEFF6FF),
                fgLight: const Color(0xFF2563EB),
              ),
              tooltip: 'ፈልግ (Search)',
              icon: const Icon(Icons.search_rounded),
              onPressed: () {
                _focusNode.requestFocus();
                showVocabularySearchDialog(context, ref);
              },
            ),
          );
        }

        Widget buildKeyboardButton({bool compact = false}) {
          return Semantics(
            button: true,
            label: 'Open Amharic keyboard',
            child: IconButton(
              constraints: BoxConstraints(
                minWidth: compact ? 40 : 44,
                minHeight: compact ? 44 : 46,
              ),
              padding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
              iconSize: compact ? 20 : 22,
              style: modernTonalStyle(
                bgLight: const Color(0xFFF5F3FF),
                fgLight: const Color(0xFF7C3AED),
              ),
              tooltip: 'ኪቦርድ (Keyboard)',
              icon: const Icon(Icons.keyboard_alt_rounded),
              onPressed: () => showAmharicKeyboardDialog(context, ref),
            ),
          );
        }

        Widget buildMoreButton({bool compact = false}) {
          if (isDedicated) {
            return const SizedBox(width: 48, height: 44);
          }
          return Semantics(
            button: true,
            label: 'More options and tools',
            child: Container(
              constraints: BoxConstraints(
                minWidth: compact ? 40 : 44,
                minHeight: compact ? 44 : 46,
              ),
              child: Material(
                color: settings.highContrast
                    ? const Color(0xFF212121)
                    : const Color(0xFFF1F5F9),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: settings.highContrast
                      ? const BorderSide(color: Colors.white38, width: 1.0)
                      : BorderSide.none,
                ),
                child: PopupMenuButton<String>(
                  tooltip: 'ተጨማሪ (More)',
                  offset: const Offset(0, 48),
                  icon: Icon(
                    Icons.more_vert_rounded,
                    size: compact ? 20 : 22,
                    color: settings.highContrast
                        ? Colors.white
                        : const Color(0xFF334155),
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  onSelected: (val) {
                    switch (val) {
                      case 'sentences':
                        Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => const SentencesPage()),
                        );
                        break;
                      case 'add':
                        if (!isPro) {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const ProSubscriptionPage(
                                  requestedFeature: 'Custom Words & Pictures'),
                            ),
                          );
                          break;
                        }
                        showAddItemDialog(context, ref);
                        break;
                      case 'settings':
                        showSettingsSheet(context);
                        break;
                      case 'saved':
                        if (!isPro) {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const ProSubscriptionPage(
                                  requestedFeature: 'Saved Phrases'),
                            ),
                          );
                          break;
                        }
                        showSavedSentencesDialog(context, ref);
                        break;
                      case 'keyboard':
                        showAmharicKeyboardDialog(context, ref);
                        break;
                      case 'search':
                        _focusNode.requestFocus();
                        showVocabularySearchDialog(context, ref);
                        break;
                      case 'about_developer':
                        Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => const AboutDeveloperPage()),
                        );
                        break;
                      case 'pro':
                        Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => const ProSubscriptionPage()),
                        );
                        break;
                    }
                  },
                  itemBuilder: (ctx) => [
                    const PopupMenuItem(
                      value: 'sentences',
                      child: Row(
                        children: [
                          Icon(Icons.menu_book_rounded,
                              color: Color(0xFF1D4ED8)),
                          SizedBox(width: 12),
                          Text('ዓረፍተ ነገሮች (Sentences)'),
                        ],
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'add',
                      child: Row(
                        children: [
                          Icon(Icons.add_circle_outline_rounded,
                              color: Color(0xFFD32F2F)),
                          SizedBox(width: 12),
                          Text('አዲስ ቃል (Add Word)'),
                        ],
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'settings',
                      child: Row(
                        children: [
                          Icon(Icons.settings_rounded,
                              color: Color(0xFF455A64)),
                          SizedBox(width: 12),
                          Text('ቅንብሮች (Settings)'),
                        ],
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'saved',
                      child: Row(
                        children: [
                          Icon(Icons.bookmark_rounded,
                              color: Color(0xFF00897B)),
                          SizedBox(width: 12),
                          Text('የተቀመጡ አረፍተ ነገሮች (Saved)'),
                        ],
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'about_developer',
                      child: Row(
                        children: [
                          Icon(Icons.person_outline_rounded,
                              color: Color(0xFF0288D1)),
                          SizedBox(width: 12),
                          Text('ስለ አዘጋጁ (About Developer)'),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      key: const Key('menu_pro_item'),
                      value: 'pro',
                      child: Row(
                        children: [
                          Icon(
                            Icons.workspace_premium_rounded,
                            color: isPro
                                ? const Color(0xFF2E7D32)
                                : const Color(0xFF7B1FA2),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            isPro
                                ? 'Ethio AAC PRO (Active)'
                                : 'Upgrade to PRO',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: isPro
                                  ? const Color(0xFF2E7D32)
                                  : const Color(0xFF7B1FA2),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        Widget buildSentencesButton({bool compact = false}) {
          return Semantics(
            button: true,
            label: 'Sentences page',
            child: IconButton(
              key: const Key('sentences_page_button'),
              tooltip: 'ዓረፍተ ነገሮች (Sentences)',
              constraints: BoxConstraints(
                minWidth: compact ? 40 : 44,
                minHeight: compact ? 40 : 44,
              ),
              style: IconButton.styleFrom(
                backgroundColor: settings.highContrast
                    ? const Color(0xFF2C2C2C)
                    : const Color(0xFFEFF6FF),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                    color: settings.highContrast
                        ? Colors.white30
                        : const Color(0xFF93C5FD),
                  ),
                ),
              ),
              icon: Icon(
                Icons.menu_book_rounded,
                size: compact ? 20 : 22,
                color: settings.highContrast
                    ? Colors.white
                    : const Color(0xFF1D4ED8),
              ),
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const SentencesPage()),
                );
              },
            ),
          );
        }

        Widget buildToolbarButtons({bool compact = false}) {
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              buildSpeakButton(compact: compact),
              const SizedBox(width: 3),
              buildBackspaceButton(compact: compact),
              const SizedBox(width: 3),
              buildClearButton(compact: compact),
              const SizedBox(width: 3),
              buildSearchButton(compact: compact),
              const SizedBox(width: 3),
              buildKeyboardButton(compact: compact),
              const SizedBox(width: 3),
              buildMoreButton(compact: compact),
            ],
          );
        }

        final predictedSentences = ref.watch(predictedSentencesProvider);
        final sentenceSetKey =
            predictedSentences.map((s) => s.textAm).join('|');
        if (sentenceSetKey != _lastSentenceSetKey) {
          _lastSentenceSetKey = sentenceSetKey;
          if (!_isApplyingSentence) {
            _sentenceRotationOffset = 0;
            _rotationTapGen++;
          }
          _isApplyingSentence = false;
        }
        final int effectiveOffset = predictedSentences.isEmpty
            ? 0
            : _sentenceRotationOffset % predictedSentences.length;
        final rotatedSentences = predictedSentences.isEmpty
            ? const <PredictedSentence>[]
            : [
                ...predictedSentences.sublist(effectiveOffset),
                ...predictedSentences.sublist(0, effectiveOffset),
              ];

        String displaySentence(PredictedSentence sentence) =>
            sentence.textFor(settings.resolvedLanguage);

        Future<void> applyPredictedSentence(
            PredictedSentence sentence, int visualIndex) async {
          HapticFeedback.lightImpact();
          final tapGen = ++_rotationTapGen;
          _isApplyingSentence = true;
          final lang = settings.resolvedLanguage;
          final spokenText = displaySentence(sentence);
          final targetItems = sentence.itemsFor(lang);
          setState(() => _speakingSentenceText = sentence.textAm);
          ref.read(messageProvider.notifier).setItems(targetItems);
          ref.read(repositoryProvider).recordSentenceTransitions(sentence.items);
          ref.invalidate(learnedTransitionsProvider);

          // Wait for the single sentence sound to finish while chip stays in place
          await ref.read(audioServiceProvider).speakSentence(
                spokenText,
                audioPath: sentence.audioPath,
                fallbackItems: targetItems,
                gapMs: settings.clipGapMs,
              );

          if (!mounted || tapGen != _rotationTapGen) return;
          _isApplyingSentence = false;
          if (predictedSentences.isEmpty) {
            setState(() => _speakingSentenceText = null);
            return;
          }
          setState(() {
            _speakingSentenceText = null;
            _sentenceRotationOffset =
                (_sentenceRotationOffset + visualIndex + 1) %
                    predictedSentences.length;
          });
        }

        double measureChipWidth(String text, TextStyle style) {
          final painter = TextPainter(
            text: TextSpan(text: text, style: style),
            textDirection: TextDirection.ltr,
            textScaler: MediaQuery.textScalerOf(context),
            maxLines: 1,
          )..layout();
          // 14px left + 14px right padding + 4px border/safety margin
          return painter.width.ceilToDouble() + 34.0;
        }

        Widget buildPredictionStrip() {
          const gap = 8.0;
          final baseTextStyle = DefaultTextStyle.of(context).style;
          final chipStyle = baseTextStyle.merge(
            TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 14,
              color: settings.highContrast
                  ? Colors.white
                  : const Color(0xFF1E3A8A),
            ),
          );

          final leftOffsets = <String, double>{};
          final chipWidths = <String, double>{};
          double totalWidth = 0;
          for (int i = 0; i < rotatedSentences.length; i++) {
            final s = rotatedSentences[i];
            final w = measureChipWidth(displaySentence(s), chipStyle);
            chipWidths[s.textAm] = w;
            leftOffsets[s.textAm] = totalWidth;
            totalWidth += w + (i < rotatedSentences.length - 1 ? gap : 0);
          }

          return Padding(
            padding: const EdgeInsets.only(top: 6),
            child: SizedBox(
              height: 46,
              child: Row(
                children: [
                  buildSentencesButton(),
                  if (rotatedSentences.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: SingleChildScrollView(
                        key: const Key('prediction_strip'),
                        scrollDirection: Axis.horizontal,
                        child: SizedBox(
                          width: totalWidth,
                          height: 46,
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              for (final sentence in predictedSentences)
                                () {
                                  final visualIndex = rotatedSentences
                                      .indexWhere(
                                          (s) => s.textAm == sentence.textAm);
                                  final left =
                                      leftOffsets[sentence.textAm] ?? 0.0;
                                  final width =
                                      chipWidths[sentence.textAm] ?? 120.0;
                                  final lang = settings.resolvedLanguage;
                                  final currentText = message
                                      .map((e) => e.primaryLabel(lang).trim())
                                      .join(' ');
                                  final isSelected =
                                      currentText == sentence.textFor(lang);
                                  final isSpeakingThis =
                                      _speakingSentenceText == sentence.textAm;
                                  return AnimatedPositioned(
                                    key: ValueKey('chip_${sentence.textAm}'),
                                    duration:
                                        const Duration(milliseconds: 1200),
                                    curve: Curves.easeInOutCubic,
                                    left: left,
                                    top: 2,
                                    bottom: 2,
                                    width: width,
                                    child: AnimatedScale(
                                      scale: isSpeakingThis ? 1.06 : 1.0,
                                      duration:
                                          const Duration(milliseconds: 280),
                                      child: Semantics(
                                        button: true,
                                        selected: isSelected,
                                        label:
                                            'Suggested sentence: ${displaySentence(sentence)}',
                                        child: Material(
                                          color: settings.highContrast
                                              ? (isSelected
                                                  ? const Color(0xFF2563EB)
                                                  : const Color(0xFF1E1E1E))
                                              : (isSelected
                                                  ? const Color(0xFFDBEAFE)
                                                  : const Color(0xFFEFF6FF)),
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(10),
                                            side: BorderSide(
                                              width: isSelected ? 1.8 : 1.0,
                                              color: settings.highContrast
                                                  ? Colors.white54
                                                  : (isSelected
                                                      ? const Color(0xFF2563EB)
                                                      : const Color(0xFF93C5FD)),
                                            ),
                                          ),
                                          child: InkWell(
                                            borderRadius:
                                                BorderRadius.circular(10),
                                            onTap: () => applyPredictedSentence(
                                                sentence,
                                                visualIndex < 0
                                                    ? 0
                                                    : visualIndex),
                                            child: Container(
                                              alignment: Alignment.center,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 14),
                                              child: Text(
                                                displaySentence(sentence),
                                                maxLines: 1,
                                                softWrap: false,
                                                style: chipStyle.copyWith(
                                                  fontWeight: isSelected
                                                      ? FontWeight.bold
                                                      : FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                }(),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        }

        return Container(
          decoration: BoxDecoration(
            color: settings.highContrast
                ? const Color(0xFF121212)
                : Colors.white,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 4,
                offset: const Offset(0, 1),
              ),
            ],
            border: Border(
              bottom: BorderSide(
                color: settings.highContrast
                    ? Colors.white24
                    : Colors.grey.shade200,
                width: 1,
              ),
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  buildLogo(),
                  const SizedBox(width: 6),
                  Expanded(child: buildSentenceArea()),
                  const SizedBox(width: 6),
                  if (isWide)
                    buildToolbarButtons()
                  else
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        buildSpeakButton(compact: true),
                        const SizedBox(width: 2),
                        buildBackspaceButton(compact: true),
                        const SizedBox(width: 2),
                        buildMoreButton(compact: true),
                      ],
                    ),
                ],
              ),
              buildPredictionStrip(),
            ],
          ),
        );
      },
    );
  }
}
