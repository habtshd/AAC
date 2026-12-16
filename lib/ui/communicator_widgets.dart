import 'dart:async';

import 'package:flutter/material.dart';

import '../data/tile_repository.dart';
import 'communicator_responsive.dart';
import 'symbol_widget.dart';

/// Localized UI labels for communicator controls (no icons).
class CommunicatorStrings {
  const CommunicatorStrings(this.language);

  final String language;

  String get homeTitle => switch (language) {
        'en' => 'Tap any tile to speak',
        'om' => 'Dubbachuuf mallattoo tuqi',
        'ti' => 'ንምዝራብ ዝኾነ ምልክት ጠውቕ',
        _ => 'ለመናገር አንዱን ይንኩ',
      };

  String get searchHint => switch (language) {
        'en' => 'Search or tap any tile...',
        'om' => 'Barbaadi ykn mallattoo tuqi...',
        'ti' => 'ድለይ ወይ ዝኾነ ምልክት ጠውቕ...',
        _ => 'ቃል ይፈልጉ ወይም ምልክት ይንኩ...',
      };

  String get noMatches => switch (language) {
        'en' => 'No matching words — tap Speak to say it',
        'om' => 'Jechi wal fakkaatu hin jiru',
        'ti' => 'ዝመሳሰል ቃል የለን',
        _ => 'ተዛማጅ ቃል አልተገኘም — ለመናገር ተናገር ይንኩ',
      };

  String get back => switch (language) {
        'en' => 'Back',
        'om' => 'Duuba',
        'ti' => 'ተመለስ',
        _ => 'ተመለስ',
      };

  String get speak => switch (language) {
        'en' => 'Speak',
        'om' => 'Dubbadhu',
        'ti' => 'ተዛረብ',
        _ => 'ተናገር',
      };

  String get stop => switch (language) {
        'en' => 'Stop',
        'om' => 'Dhaabi',
        'ti' => 'ጠጠው',
        _ => 'አቁም',
      };

  String get clear => switch (language) {
        'en' => 'Clear',
        'om' => 'Haqi',
        'ti' => 'ኣጽሪ',
        _ => 'አጽዳ',
      };

  String get settings => switch (language) {
        'en' => 'Settings',
        'om' => 'Qindaa\'ina',
        'ti' => 'ቅንብራት',
        _ => 'ቅንብር',
      };

  String get emptyFavorites => switch (language) {
        'en' => 'No favorites yet. Star tiles in Edit mode or Favorites.',
        'om' => 'Jaallatamoon hin jiran.',
        'ti' => 'ዝተፈተዉ የለዉን።',
        _ => 'ተወዳጆች ገና የሉም።',
      };

  String get emptyCategory => switch (language) {
        'en' => 'No items in this category yet.',
        'om' => 'Kutaan kun qabiyyee hin qabu.',
        'ti' => 'ኣብዚ ክፍሊ ዝተመዝገበ የለን።',
        _ => 'በዚህ ምድብ ውስጥ ቃላት የሉም።',
      };

  String get pinDialogTitle => switch (language) {
        'en' => 'Enter caregiver PIN',
        'om' => 'PIN galchi',
        'ti' => 'PIN ኣእቱ',
        _ => 'የአሳዳጊ PIN ያስገቡ',
      };

  String get pinWrong => switch (language) {
        'en' => 'Incorrect PIN',
        'om' => 'PIN dogoggoraa dha',
        'ti' => 'ጌጋ PIN',
        _ => 'የተሳሳተ PIN',
      };

  String get cancel => switch (language) {
        'en' => 'Cancel',
        'om' => 'Haqi',
        'ti' => 'ሰርዝ',
        _ => 'ሰርዝ',
      };

  String get unlock => switch (language) {
        'en' => 'OK',
        'om' => 'Tole',
        'ti' => 'ሕራይ',
        _ => 'እሺ',
      };

  String get deleteLast => switch (language) {
        'en' => 'Delete',
        'om' => 'Balleessi',
        'ti' => 'ደምስስ',
        _ => 'ሰርዝ',
      };

  String get unavailableExpression => switch (language) {
        'en' => 'Expression unavailable for this intention',
        'om' => 'Ibsi kun hin argamne',
        'ti' => 'ንዚ ዕላማ ሓሳብ የለን',
        _ => 'ለዚህ ዓላማ ዓረፍተ ነገር የለም',
      };

  String get searchButton => switch (language) {
        'en' => 'Search',
        'om' => 'Barbaadi',
        'ti' => 'ድለ',
        _ => 'ፈልግ',
      };

  String get homeButton => switch (language) {
        'en' => 'Home',
        'om' => 'Mana',
        'ti' => 'መበገሲ',
        _ => 'መነሻ',
      };

  String get quickWordsButton => switch (language) {
        'en' => 'Quick',
        'om' => 'Saffisa',
        'ti' => 'ቅልጡፍ',
        _ => 'አዎ/አይ',
      };

  String get searchEmpty => switch (language) {
        'en' => 'No matching communication items found.',
        'om' => 'Wanti wal simu hin argamne.',
        'ti' => 'ዝሰማማዕ ኣይተረኽበን።',
        _ => 'ምንም ውጤት አልተገኘም።',
      };

  String get searchPrompt => switch (language) {
        'en' => 'Search by Amharic word, label, or category...',
        'om' => 'Jecha yookiin gosa barbaadi...',
        'ti' => 'ቃል ወይ ምድብ ድለ...',
        _ => 'በአማርኛ ቃል ወይም ምድብ ይፈልጉ...',
      };

  String get foldersTab => switch (language) {
        'en' => 'Folders',
        'om' => 'Kuusaawwan',
        'ti' => 'ማህደራት',
        _ => 'ማህደሮች',
      };

  String get emptyFolders => switch (language) {
        'en' => 'No caregiver folders created yet.',
        'om' => 'Kuusaan hin uumamne.',
        'ti' => 'ማህደር ኣይተፈጥረን።',
        _ => 'ምንም ማህደር የለም።',
      };
}

/// Top zone sentence bar with live word search suggestions dropdown, optional
/// Back, Clear, primary Speak/Stop button, and Settings button (no icons).
class CommunicatorSentenceBar extends StatefulWidget {
  const CommunicatorSentenceBar({
    super.key,
    required this.spec,
    required this.strings,
    required this.sentenceText,
    required this.canPop,
    required this.isSpeaking,
    required this.highContrast,
    required this.onBack,
    required this.onSpeak,
    required this.onStop,
    required this.onClear,
    required this.onSettings,
    this.screenTitle,
    this.showKeyboardButton = false,
    this.onOpenKeyboard,
    this.language = 'en',
    this.searchableTiles = const <CommunicationTile>[],
    this.onSelectSuggestion,
    this.onSpeakCustomText,
    this.hasDeletableToken = false,
    this.onDeleteLast,
    this.onOpenSearch,
    this.onQuickAdd,
    this.onGoHome,
    this.isOnSearchPage = false,
  });

  final CommunicatorLayoutSpec spec;
  final CommunicatorStrings strings;
  final String sentenceText;
  final bool canPop;
  final bool isSpeaking;
  final bool highContrast;
  final VoidCallback onBack;
  final VoidCallback onSpeak;
  final VoidCallback onStop;
  final VoidCallback onClear;
  final VoidCallback onSettings;
  final String? screenTitle;
  final bool showKeyboardButton;
  final VoidCallback? onOpenKeyboard;
  final String language;
  final List<CommunicationTile> searchableTiles;
  final ValueChanged<CommunicationTile>? onSelectSuggestion;
  final ValueChanged<String>? onSpeakCustomText;
  final bool hasDeletableToken;
  final VoidCallback? onDeleteLast;
  final VoidCallback? onOpenSearch;
  final VoidCallback? onQuickAdd;
  final VoidCallback? onGoHome;
  final bool isOnSearchPage;

  @override
  State<CommunicatorSentenceBar> createState() =>
      _CommunicatorSentenceBarState();
}

class _CommunicatorSentenceBarState extends State<CommunicatorSentenceBar> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;
  final LayerLink _layerLink = LayerLink();
  final GlobalKey _barKey = GlobalKey();
  final Object _tapRegionGroupId = Object();
  OverlayEntry? _overlayEntry;
  bool _isUserTyping = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.sentenceText);
    _focusNode = FocusNode()..addListener(_handleFocusChange);
  }

  @override
  void didUpdateWidget(covariant CommunicatorSentenceBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sentenceText != widget.sentenceText &&
        widget.sentenceText != _controller.text) {
      _controller.value = TextEditingValue(
        text: widget.sentenceText,
        selection: TextSelection.collapsed(offset: widget.sentenceText.length),
      );
      _isUserTyping = false;
      _removeOverlay();
    } else if (_overlayEntry != null &&
        (oldWidget.searchableTiles != widget.searchableTiles ||
            oldWidget.language != widget.language ||
            oldWidget.highContrast != widget.highContrast)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _overlayEntry?.markNeedsBuild();
      });
    }
  }

  @override
  void dispose() {
    _removeOverlay();
    _focusNode.removeListener(_handleFocusChange);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _handleFocusChange() {
    if (_focusNode.hasFocus && _isUserTyping && _controller.text.trim().isNotEmpty) {
      _syncOverlay();
    }
  }

  void _removeOverlay() {
    _overlayEntry?.remove();
    _overlayEntry = null;
  }

  void _syncOverlay() {
    if (!_isUserTyping || _controller.text.trim().isEmpty) {
      _removeOverlay();
      return;
    }
    if (_overlayEntry != null) {
      _overlayEntry!.markNeedsBuild();
      return;
    }
    final overlay = Overlay.maybeOf(context);
    if (overlay == null) return;
    _overlayEntry = OverlayEntry(builder: _buildDropdownOverlay);
    overlay.insert(_overlayEntry!);
  }

  List<CommunicationTile> _findMatches(String rawQuery) {
    final query = rawQuery.trim().toLowerCase();
    if (query.isEmpty) return const <CommunicationTile>[];

    final scored = <({CommunicationTile tile, int score, String primary})>[];
    for (final tile in widget.searchableTiles) {
      final primary = tile.displayLabel(widget.language).trim();
      final primaryLower = primary.toLowerCase();

      int? score;
      if (primaryLower == query) {
        score = 0;
      } else if (primaryLower.startsWith(query)) {
        score = 1;
      } else if (primaryLower.contains(query)) {
        score = 2;
      } else {
        final candidates = <String?>[
          tile.labelEn,
          tile.labelAm,
          tile.labelOm,
          tile.labelTi,
          tile.sentenceOverrideFor('am'),
          tile.sentenceOverrideFor('en'),
          tile.sentenceOverrideFor('om'),
          tile.sentenceOverrideFor('ti'),
          tile.communicatorCategory,
          tile.slug.replaceAll('_', ' '),
        ];
        for (final raw in candidates) {
          final c = raw?.trim().toLowerCase() ?? '';
          if (c.isEmpty) continue;
          if (c.startsWith(query)) {
            score = (score == null || 3 < score) ? 3 : score;
          } else if (c.contains(query)) {
            score = (score == null || 4 < score) ? 4 : score;
          }
        }
      }

      if (score != null) {
        scored.add((tile: tile, score: score, primary: primary));
      }
    }

    scored.sort((a, b) {
      final byScore = a.score.compareTo(b.score);
      if (byScore != 0) return byScore;
      final byLen = a.primary.length.compareTo(b.primary.length);
      if (byLen != 0) return byLen;
      return a.primary.compareTo(b.primary);
    });

    return scored.take(12).map((e) => e.tile).toList(growable: false);
  }

  String _prettyCategoryLabel(String raw) {
    final clean = raw.trim();
    if (clean.isEmpty) return 'Word';
    final short = clean.startsWith('requests_')
        ? clean.substring('requests_'.length)
        : clean;
    final words = short.split('_').where((w) => w.isNotEmpty);
    return words
        .map((w) => w[0].toUpperCase() + w.substring(1))
        .join(' ');
  }

  String? _secondaryLabelFor(CommunicationTile tile, String primary) {
    final en = tile.labelEn?.trim() ?? '';
    if (widget.language != 'en' &&
        en.isNotEmpty &&
        en.toLowerCase() != primary.toLowerCase()) {
      return en;
    }
    return null;
  }

  void _selectSuggestion(CommunicationTile tile) {
    _removeOverlay();
    _isUserTyping = false;
    if (_focusNode.hasFocus) _focusNode.unfocus();
    widget.onSelectSuggestion?.call(tile);
  }

  void _handleSubmitOrSpeak() {
    final clean = _controller.text.trim();
    if (clean.isEmpty) return;
    if (_isUserTyping) {
      _removeOverlay();
      _isUserTyping = false;
      if (_focusNode.hasFocus) _focusNode.unfocus();
      final matches = _findMatches(clean);
      if (matches.isNotEmpty &&
          matches.first.displayLabel(widget.language).trim().toLowerCase() ==
              clean.toLowerCase() &&
          widget.onSelectSuggestion != null) {
        widget.onSelectSuggestion!(matches.first);
        return;
      }
      if (widget.onSpeakCustomText != null) {
        widget.onSpeakCustomText!(clean);
        return;
      }
    }
    widget.onSpeak();
  }

  void _handleClearPressed() {
    _controller.clear();
    setState(() => _isUserTyping = false);
    _removeOverlay();
    if (_focusNode.hasFocus) _focusNode.unfocus();
    widget.onClear();
  }

  Widget _buildDropdownOverlay(BuildContext context) {
    final box = _barKey.currentContext?.findRenderObject() as RenderBox?;
    final width = (box != null && box.hasSize) ? box.size.width : 320.0;
    final height = (box != null && box.hasSize) ? box.size.height : 52.0;

    final hc = widget.highContrast;
    final surface = hc ? const Color(0xFF141414) : Colors.white;
    final borderColor = hc ? Colors.white54 : const Color(0xFFE2E8F0);
    final textColor = hc ? Colors.white : const Color(0xFF0F172A);
    final mutedColor = CommunicatorPalette.mutedText(highContrast: hc);
    final pillBg = hc ? const Color(0xFF262626) : const Color(0xFFF1F5F9);
    final thumbBg = hc ? const Color(0xFF1F1F1F) : const Color(0xFFF8FAFC);

    final matches = _findMatches(_controller.text);

    return Positioned(
      width: width,
      child: CompositedTransformFollower(
        link: _layerLink,
        showWhenUnlinked: false,
        offset: Offset(0, height + 6),
        child: TapRegion(
          groupId: _tapRegionGroupId,
          child: Material(
            color: surface,
            elevation: hc ? 0 : 8,
            shadowColor: const Color(0x240F172A),
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: borderColor, width: hc ? 1.5 : 1),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280),
              child: matches.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 14,
                      ),
                      child: Text(
                        widget.strings.noMatches,
                        style: TextStyle(
                          fontFamily: 'Menbere',
                          fontSize: 13.5,
                          color: mutedColor,
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      shrinkWrap: true,
                      itemCount: matches.length,
                      separatorBuilder: (_, __) => Divider(
                        height: 1,
                        thickness: 1,
                        color: borderColor,
                      ),
                      itemBuilder: (context, index) {
                        final tile = matches[index];
                        final primary = tile.displayLabel(widget.language);
                        final secondary = _secondaryLabelFor(tile, primary);
                        final hasImage = !tile.placeholderSymbol &&
                            (tile.imagePath?.trim().isNotEmpty ?? false);

                        return InkWell(
                          key: Key('search_suggestion_${tile.tileKey}'),
                          onTap: () => _selectSuggestion(tile),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 48),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              child: Row(
                                children: [
                                  if (hasImage) ...[
                                    Container(
                                      width: 34,
                                      height: 34,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: thumbBg,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(color: borderColor),
                                      ),
                                      child: AacSymbol(
                                        path: tile.imagePath,
                                        slug: tile.slug,
                                        size: 28,
                                        fallback: const SizedBox.shrink(),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                  ],
                                  Expanded(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          primary,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: 'Menbere',
                                            fontSize: 14.5,
                                            fontWeight: FontWeight.w700,
                                            color: textColor,
                                          ),
                                        ),
                                        if (secondary != null)
                                          Text(
                                            secondary,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontFamily: 'Menbere',
                                              fontSize: 11.5,
                                              color: mutedColor,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: pillBg,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      _prettyCategoryLabel(
                                        tile.communicatorCategory,
                                      ),
                                      style: TextStyle(
                                        fontFamily: 'Menbere',
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: mutedColor,
                                      ),
                                    ),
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
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final surface = CommunicatorPalette.surfaceBackground(
      highContrast: widget.highContrast,
    );
    final borderColor =
        widget.highContrast ? Colors.white70 : const Color(0xFFD5DCE6);
    final textColor =
        CommunicatorPalette.primaryText(highContrast: widget.highContrast);
    final hintColor =
        CommunicatorPalette.mutedText(highContrast: widget.highContrast);

    final speakBg = widget.highContrast ? Colors.white : const Color(0xFF111827);
    final speakFg = widget.highContrast ? Colors.black : Colors.white;

    final hasText = _controller.text.trim().isNotEmpty ||
        widget.sentenceText.trim().isNotEmpty;

    Widget buildTextControl({
      required Key buttonKey,
      required String label,
      required VoidCallback onPressed,
      Color? bgColor,
      Color? fgColor,
      Color? outlineColor,
    }) {
      return Semantics(
        button: true,
        label: label,
        child: OutlinedButton(
          key: buttonKey,
          onPressed: onPressed,
          style: OutlinedButton.styleFrom(
            backgroundColor: bgColor ?? surface,
            foregroundColor: fgColor ?? textColor,
            side: BorderSide(
              color: outlineColor ?? borderColor,
              width: widget.highContrast ? 2.0 : 1.2,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            padding: EdgeInsets.symmetric(
              horizontal:
                  (widget.spec.isPhoneLandscape || widget.spec.isCompactHeader)
                      ? 8
                      : 12,
              vertical: widget.spec.isPhoneLandscape ? 4 : 8,
            ),
            minimumSize: Size(0, widget.spec.isPhoneLandscape ? 44 : 48),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: TextStyle(
                fontFamily: 'Menbere',
                fontWeight: FontWeight.w700,
                fontSize: widget.spec.isPhoneLandscape ? 13 : 15,
              ),
            ),
          ),
        ),
      );
    }

    final speakButton = FilledButton(
      key: const Key('communicator_speak_button'),
      onPressed:
          widget.isSpeaking ? widget.onStop : (hasText ? _handleSubmitOrSpeak : null),
      style: FilledButton.styleFrom(
        backgroundColor: speakBg,
        foregroundColor: speakFg,
        disabledBackgroundColor: widget.highContrast
            ? const Color(0xFF2B2B2B)
            : const Color(0xFF4B5563),
        disabledForegroundColor: Colors.white70,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        padding: EdgeInsets.symmetric(
          horizontal: widget.spec.isPhoneLandscape ? 14 : 18,
          vertical: widget.spec.isPhoneLandscape ? 6 : 10,
        ),
        minimumSize: Size(
          widget.spec.isPhoneLandscape ? 72 : 84,
          widget.spec.isPhoneLandscape ? 40 : 46,
        ),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          widget.isSpeaking ? widget.strings.stop : widget.strings.speak,
          maxLines: 1,
          style: const TextStyle(
            fontFamily: 'Menbere',
            fontWeight: FontWeight.w700,
            fontSize: 16,
          ),
        ),
      ),
    );

    final sentenceCard = TapRegion(
      groupId: _tapRegionGroupId,
      onTapOutside: (_) {
        _removeOverlay();
        if (_focusNode.hasFocus) _focusNode.unfocus();
      },
      child: CompositedTransformTarget(
        link: _layerLink,
        child: KeyedSubtree(
          key: _barKey,
          child: Container(
            key: const Key('communicator_sentence_bar'),
            padding: EdgeInsets.symmetric(
              horizontal: widget.spec.isPhoneLandscape ? 10 : 12,
              vertical: widget.spec.isPhoneLandscape ? 4 : 6,
            ),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: widget.isSpeaking
                    ? (widget.highContrast
                        ? Colors.white
                        : const Color(0xFF111827))
                    : borderColor,
                width: widget.isSpeaking
                    ? 2.5
                    : (widget.highContrast ? 2.0 : 1.2),
              ),
            ),
            child: LayoutBuilder(
              builder: (context, cardConstraints) {
                final gapW = (widget.spec.isPhoneLandscape ||
                        widget.spec.isCompactHeader)
                    ? 4.0
                    : 8.0;
                final buttonsRow = Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.hasDeletableToken && widget.onDeleteLast != null) ...[
                      SizedBox(width: gapW),
                      buildTextControl(
                        buttonKey: const Key('communicator_delete_button'),
                        label: widget.strings.deleteLast,
                        onPressed: widget.onDeleteLast!,
                      ),
                    ],
                    if (hasText) ...[
                      SizedBox(width: gapW),
                      buildTextControl(
                        buttonKey: const Key('communicator_clear_button'),
                        label: widget.strings.clear,
                        onPressed: _handleClearPressed,
                      ),
                    ],
                    SizedBox(width: gapW),
                    speakButton,
                  ],
                );
                return Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('communicator_search_field'),
                        controller: _controller,
                        focusNode: _focusNode,
                        maxLines: 1,
                        textInputAction: TextInputAction.search,
                        style: TextStyle(
                          fontFamily: 'Menbere',
                          fontSize: widget.spec.sentenceFontSize,
                          fontWeight: FontWeight.w700,
                          color: textColor,
                        ),
                        decoration: InputDecoration(
                          hintText: widget.strings.searchHint,
                          hintStyle: TextStyle(
                            fontFamily: 'Menbere',
                            fontSize: widget.spec.sentenceFontSize,
                            fontWeight: FontWeight.w500,
                            color: hintColor,
                          ),
                          border: InputBorder.none,
                          isDense: true,
                          isCollapsed: true,
                          contentPadding: const EdgeInsets.symmetric(vertical: 4),
                        ),
                        onChanged: (v) {
                          setState(() {
                            _isUserTyping = v.trim().isNotEmpty;
                          });
                          _syncOverlay();
                        },
                        onTap: () {
                          if (_controller.text.trim().isNotEmpty && _isUserTyping) {
                            _syncOverlay();
                          }
                        },
                        onSubmitted: (_) => _handleSubmitOrSpeak(),
                      ),
                    ),
                    if (cardConstraints.maxWidth < 340)
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: cardConstraints.maxWidth * 0.65,
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: buttonsRow,
                        ),
                      )
                    else
                      buttonsRow,
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );

    if (widget.spec.isTablet) {
      final keyboardBtn =
          widget.showKeyboardButton && widget.onOpenKeyboard != null
              ? buildTextControl(
                  buttonKey: const Key('communicator_keyboard_button'),
                  label: 'Keyboard',
                  onPressed: widget.onOpenKeyboard!,
                )
              : null;
      final quickAddBtn = widget.onQuickAdd != null
          ? buildTextControl(
              buttonKey: const Key('communicator_quick_add_button'),
              label: '+',
              onPressed: widget.onQuickAdd!,
            )
          : null;
      final searchBtn = (widget.onOpenSearch != null && !widget.isOnSearchPage)
          ? buildTextControl(
              buttonKey: const Key('communicator_open_search_btn'),
              label: widget.strings.searchButton,
              onPressed: widget.onOpenSearch!,
            )
          : null;
      final homeBtn = (widget.canPop && widget.onGoHome != null)
          ? buildTextControl(
              buttonKey: const Key('communicator_home_button'),
              label: widget.strings.homeButton,
              onPressed: widget.onGoHome!,
            )
          : null;

      return Row(
        children: [
          if (widget.canPop) ...[
            buildTextControl(
              buttonKey: const Key('communicator_back_button'),
              label: widget.strings.back,
              onPressed: widget.onBack,
            ),
            const SizedBox(width: 8),
            if (homeBtn != null) ...[
              homeBtn,
              const SizedBox(width: 8),
            ],
          ],
          Expanded(child: sentenceCard),
          if (keyboardBtn != null) ...[
            const SizedBox(width: 8),
            keyboardBtn,
          ],
          if (searchBtn != null) ...[
            const SizedBox(width: 8),
            searchBtn,
          ],
          if (quickAddBtn != null) ...[
            const SizedBox(width: 8),
            quickAddBtn,
          ],
          const SizedBox(width: 8),
          buildTextControl(
            buttonKey: const Key('communicator_settings_button'),
            label: widget.strings.settings,
            onPressed: widget.onSettings,
          ),
        ],
      );
    }

    if (widget.spec.isPhoneLandscape) {
      return SizedBox(
        height: widget.spec.slimHeaderHeight,
        child: Row(
          children: [
            if (widget.canPop) ...[
              buildTextControl(
                buttonKey: const Key('communicator_back_button'),
                label: widget.strings.back,
                onPressed: widget.onBack,
              ),
              const SizedBox(width: 6),
            ],
            Expanded(child: sentenceCard),
          ],
        ),
      );
    }

    if (widget.spec.isCompactHeader) {
      if (!widget.canPop) {
        return sentenceCard;
      }
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: double.infinity,
            child: Row(
              children: [
                buildTextControl(
                  buttonKey: const Key('communicator_back_button'),
                  label: widget.strings.back,
                  onPressed: widget.onBack,
                ),
                if (widget.screenTitle != null &&
                    widget.screenTitle!.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.screenTitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Menbere',
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: textColor,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          sentenceCard,
        ],
      );
    }

    return Row(
      children: [
        if (widget.canPop) ...[
          buildTextControl(
            buttonKey: const Key('communicator_back_button'),
            label: widget.strings.back,
            onPressed: widget.onBack,
          ),
          const SizedBox(width: 8),
        ],
        Expanded(child: sentenceCard),
      ],
    );
  }
}

/// Compact 1-row bottom menu bar housing: Home, Search, Quick Words (drop-up trigger),
/// `+`, and Settings so tiles get maximum screen space above system navigation bars.
class CommunicatorOverlappedBottomMenu extends StatelessWidget {
  const CommunicatorOverlappedBottomMenu({
    super.key,
    required this.spec,
    required this.strings,
    required this.highContrast,
    required this.isHomeActive,
    required this.isSearchOpen,
    required this.isQuickWordsOpen,
    required this.onHome,
    required this.onToggleSearch,
    required this.onToggleQuickWords,
    required this.onQuickAdd,
    required this.onSettings,
  });

  final CommunicatorLayoutSpec spec;
  final CommunicatorStrings strings;
  final bool highContrast;
  final bool isHomeActive;
  final bool isSearchOpen;
  final bool isQuickWordsOpen;
  final VoidCallback onHome;
  final VoidCallback onToggleSearch;
  final VoidCallback onToggleQuickWords;
  final VoidCallback onQuickAdd;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    final dockBg = highContrast
        ? const Color(0xFF141414)
        : Colors.white.withValues(alpha: 0.96);
    final dockBorder =
        highContrast ? Colors.white60 : const Color(0xFFD5DCE6);
    final accentBg =
        highContrast ? Colors.white : const Color(0xFF111827);
    final accentFg = highContrast ? Colors.black : Colors.white;
    final activeBg =
        highContrast ? const Color(0xFF2B2B2B) : const Color(0xFFE0ECFF);
    final activeBorder =
        highContrast ? Colors.white : const Color(0xFF1565C0);
    final normalBg =
        highContrast ? const Color(0xFF1C1C1C) : const Color(0xFFF3F6FA);
    final normalBorder =
        highContrast ? Colors.white38 : const Color(0xFFD5DCE6);
    final normalFg = highContrast ? Colors.white : const Color(0xFF1A1F2C);

    Widget buildMenuButton({
      required Key buttonKey,
      required String label,
      required VoidCallback onPressed,
      bool highlighted = false,
      bool primary = false,
    }) {
      final bg = primary ? accentBg : (highlighted ? activeBg : normalBg);
      final fg = primary
          ? accentFg
          : (highlighted && !highContrast ? const Color(0xFF0F3D8A) : normalFg);
      final border =
          primary ? accentBg : (highlighted ? activeBorder : normalBorder);
      return OutlinedButton(
        key: buttonKey,
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: bg,
          foregroundColor: fg,
          side: BorderSide(
            color: border,
            width: highlighted || primary ? 1.8 : 1.1,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          minimumSize: const Size(0, 44),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            maxLines: 1,
            style: TextStyle(
              fontFamily: 'Menbere',
              fontWeight: FontWeight.w700,
              fontSize: primary ? 20 : (spec.isPhonePortrait ? 12.5 : 13.5),
            ),
          ),
        ),
      );
    }

    return Material(
      key: const Key('communicator_overlapped_bottom_menu'),
      color: dockBg,
      elevation: highContrast ? 0 : 8,
      shadowColor: const Color(0x260F172A),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: dockBorder,
          width: highContrast ? 2.0 : 1.2,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          key: const Key('communicator_bottom_menu_bar'),
          children: [
            Expanded(
              child: buildMenuButton(
                buttonKey: const Key('communicator_home_button'),
                label: strings.homeButton,
                highlighted: isHomeActive && !isSearchOpen && !isQuickWordsOpen,
                onPressed: onHome,
              ),
            ),
            const SizedBox(width: 5),
            Expanded(
              child: buildMenuButton(
                buttonKey: const Key('communicator_open_search_btn'),
                label: strings.searchButton,
                highlighted: isSearchOpen,
                onPressed: onToggleSearch,
              ),
            ),
            const SizedBox(width: 5),
            Expanded(
              child: buildMenuButton(
                buttonKey: const Key('communicator_quick_words_toggle_btn'),
                label: strings.quickWordsButton,
                highlighted: isQuickWordsOpen,
                onPressed: onToggleQuickWords,
              ),
            ),
            const SizedBox(width: 5),
            Expanded(
              child: buildMenuButton(
                buttonKey: const Key('communicator_quick_add_button'),
                label: '+',
                primary: true,
                onPressed: onQuickAdd,
              ),
            ),
            const SizedBox(width: 5),
            Expanded(
              child: buildMenuButton(
                buttonKey: const Key('communicator_settings_button'),
                label: strings.settings,
                onPressed: onSettings,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Interactive tile supporting fixed colors, text-only placeholder rendering,
/// one-tap dot indicator, 60% symbol + 40% label sizing, and tremor hold delay.
class CommunicatorTileCard extends StatefulWidget {
  const CommunicatorTileCard({
    super.key,
    required this.tileKey,
    required this.slug,
    required this.label,
    required this.categoryColorValue,
    required this.highContrast,
    required this.labelFontSize,
    required this.minTouchTarget,
    required this.onActivate,
    this.imagePath,
    this.isPlaceholder = false,
    this.showOneTapDot = false,
    this.isSelected = false,
    this.touchDelayMs = 0,
    this.editMode = false,
    this.needsTranslationBadge = false,
    this.noRecordingBadge = false,
    this.isHiddenTile = false,
    this.isFavoriteTile = false,
    this.isEditedTile = false,
    this.onEditBadgeTap,
    this.editBadgeKey,
    this.onFavoriteTap,
    this.favoriteButtonKey,
    this.onLongPress,
    this.onTripleTap,
    this.tileSizeOverride,
  });

  final String tileKey;
  final String slug;
  final String label;
  final int categoryColorValue;
  final bool highContrast;
  final double labelFontSize;
  final double minTouchTarget;
  final VoidCallback onActivate;
  final String? imagePath;
  final bool isPlaceholder;
  final bool showOneTapDot;
  final bool isSelected;
  final int touchDelayMs;
  final bool editMode;
  final bool needsTranslationBadge;
  final bool noRecordingBadge;
  final bool isHiddenTile;
  final bool isFavoriteTile;
  final bool isEditedTile;
  final VoidCallback? onEditBadgeTap;
  final Key? editBadgeKey;
  final VoidCallback? onFavoriteTap;
  final Key? favoriteButtonKey;
  final VoidCallback? onLongPress;

  /// Called on the third tap within [_tripleTapWindow] (opens edit mode).
  final VoidCallback? onTripleTap;

  /// Optional per-tile size override (`2` = Large, `3` = Medium, `4` = Compact).
  final int? tileSizeOverride;

  @override
  State<CommunicatorTileCard> createState() => _CommunicatorTileCardState();
}

class _CommunicatorTileCardState extends State<CommunicatorTileCard> {
  Timer? _holdTimer;
  bool _isPressed = false;

  @override
  void dispose() {
    _holdTimer?.cancel();
    super.dispose();
  }

  void _cancelHold() {
    _holdTimer?.cancel();
    _holdTimer = null;
    if (_isPressed && mounted) {
      setState(() => _isPressed = false);
    }
  }

  static const Duration _tripleTapWindow = Duration(milliseconds: 700);
  final List<DateTime> _tapTimes = <DateTime>[];

  /// Records a tap. Returns true when it was the third tap in the window.
  bool _registerTapIsTriple() {
    if (widget.onTripleTap == null) return false;
    final now = DateTime.now();
    _tapTimes.removeWhere((t) => now.difference(t) > _tripleTapWindow);
    _tapTimes.add(now);
    if (_tapTimes.length >= 3) {
      _tapTimes.clear();
      return true;
    }
    return false;
  }

  void _onCardTap() {
    if (_registerTapIsTriple()) {
      widget.onTripleTap!();
      return;
    }
    widget.onActivate();
  }

  void _handlePointerDown(PointerDownEvent event) {
    if (widget.touchDelayMs <= 0 || widget.editMode) return;
    _holdTimer?.cancel();
    setState(() => _isPressed = true);
    _holdTimer = Timer(Duration(milliseconds: widget.touchDelayMs), () {
      if (!mounted) return;
      setState(() => _isPressed = false);
      widget.onActivate();
    });
  }

  void _handlePointerUp(PointerUpEvent event) {
    // A quick release (before the hold timer fires) is a tap that should count
    // toward a triple tap without activating the tile.
    final wasQuickTap = _holdTimer?.isActive ?? false;
    _cancelHold();
    if (wasQuickTap && _registerTapIsTriple()) {
      widget.onTripleTap!();
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = CommunicatorPalette.forCategoryColor(
      widget.categoryColorValue,
      highContrast: widget.highContrast,
    );
    final hasImage = !widget.isPlaceholder &&
        widget.imagePath != null &&
        widget.imagePath!.trim().isNotEmpty;

    final effectiveBorderColor = widget.isSelected
        ? tokens.selectedBorder
        : (_isPressed ? tokens.selectedBorder : tokens.border);
    final effectiveBorderWidth = widget.isSelected
        ? 3.5
        : (_isPressed ? 2.5 : (widget.highContrast ? 2.5 : 1.4));

    Widget cardBody = LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        final innerPadding = h < 86 ? 4.0 : 8.0;
        final usableW = (w - innerPadding * 2).clamp(32.0, 500.0);
        final usableH = (h - innerPadding * 2).clamp(32.0, 500.0);
        final symbolSize = (usableH * 0.66).clamp(24.0, usableW * 0.84);

        final labelStyle = TextStyle(
          fontFamily: 'Menbere',
          fontSize: widget.labelFontSize,
          fontWeight: FontWeight.w700,
          color: tokens.textColor,
          height: 1.12,
        );

        Widget content;
        if (!hasImage) {
          content = Container(
            key: Key('placeholder_tile_${widget.tileKey}'),
            width: double.infinity,
            height: double.infinity,
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                color: tokens.placeholderBorder,
                width: 1.5,
              ),
            ),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: SizedBox(
                  width: (usableW - 12).clamp(24.0, 480.0),
                  child: Text(
                    widget.label,
                    textAlign: TextAlign.center,
                    maxLines: 3,
                    softWrap: true,
                    style: labelStyle,
                  ),
                ),
              ),
            ),
          );
        } else {
          content = Column(
            children: [
              Expanded(
                flex: 7,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.contain,
                      child: AacSymbol(
                        path: widget.imagePath,
                        slug: widget.slug,
                        size: symbolSize,
                        fallback: const SizedBox.shrink(),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                flex: 3,
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SizedBox(
                      width: usableW,
                      child: Text(
                        widget.label,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        softWrap: true,
                        style: labelStyle,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        }

        return Stack(
          children: [
            Positioned.fill(
              child: Padding(
                padding: EdgeInsets.all(innerPadding),
                child: content,
              ),
            ),
            if (widget.showOneTapDot && !widget.editMode && widget.onFavoriteTap == null)
              Positioned(
                top: 7,
                right: 7,
                child: Container(
                  key: Key('one_tap_dot_${widget.tileKey}'),
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: tokens.accentColor,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            if (!widget.editMode && widget.onFavoriteTap != null)
              Positioned(
                top: 4,
                right: 4,
                child: Semantics(
                  button: true,
                  toggled: widget.isFavoriteTile,
                  label: widget.isFavoriteTile
                      ? 'Remove ${widget.label} from favorites'
                      : 'Add ${widget.label} to favorites',
                  child: Material(
                    color: widget.isFavoriteTile
                        ? (widget.highContrast
                            ? Colors.white
                            : const Color(0xFFFEF3C7))
                        : (widget.highContrast
                            ? const Color(0xFF262626)
                            : Colors.white.withValues(alpha: 0.9)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: BorderSide(
                        color: widget.isFavoriteTile
                            ? const Color(0xFFD97706)
                            : tokens.border,
                        width: 1,
                      ),
                    ),
                    child: InkWell(
                      key: widget.favoriteButtonKey,
                      onTap: widget.onFavoriteTap,
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        constraints: const BoxConstraints(
                          minWidth: 32,
                          minHeight: 32,
                        ),
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(horizontal: 5),
                        child: Text(
                          widget.isFavoriteTile ? '★' : '☆',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: widget.isFavoriteTile
                                ? (widget.highContrast
                                    ? Colors.black
                                    : const Color(0xFFB45309))
                                : tokens.textColor,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (widget.editMode)
              Positioned(
                top: 4,
                left: 4,
                right: widget.onEditBadgeTap != null ? 52 : 4,
                child: Wrap(
                  spacing: 3,
                  runSpacing: 2,
                  children: [
                    if (widget.isHiddenTile)
                      _editBadge('Hidden', const Color(0xFF475569)),
                    if (widget.needsTranslationBadge)
                      _editBadge('needs translation', const Color(0xFFC2410C)),
                    if (widget.noRecordingBadge)
                      _editBadge('no recording', const Color(0xFF6B21A8)),
                    if (widget.isFavoriteTile)
                      _editBadge('Starred', const Color(0xFF1565C0)),
                    if (widget.isEditedTile)
                      _editBadge('Edited', const Color(0xFF0F766E)),
                  ],
                ),
              ),
            if (widget.editMode && widget.onEditBadgeTap != null)
              Positioned(
                top: 4,
                right: 4,
                child: Material(
                  color: widget.highContrast
                      ? Colors.white
                      : const Color(0xFF111827),
                  borderRadius: BorderRadius.circular(8),
                  child: InkWell(
                    key: widget.editBadgeKey,
                    onTap: widget.onEditBadgeTap,
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      child: Text(
                        'Edit',
                        style: TextStyle(
                          fontFamily: 'Menbere',
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color:
                              widget.highContrast ? Colors.black : Colors.white,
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

    final effectiveOpacity =
        (widget.editMode && widget.isHiddenTile) ? 0.48 : 1.0;
    final useHoldDelay = widget.touchDelayMs > 0 && !widget.editMode;

    final decorated = Opacity(
      opacity: effectiveOpacity,
      child: Material(
      color: tokens.background,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: effectiveBorderColor,
          width: effectiveBorderWidth,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: widget.minTouchTarget,
          minHeight: widget.minTouchTarget,
        ),
        child: !useHoldDelay
            ? InkWell(
                onTap: _onCardTap,
                onLongPress: widget.editMode
                    ? (widget.onEditBadgeTap ?? widget.onLongPress)
                    : widget.onLongPress,
                borderRadius: BorderRadius.circular(16),
                child: cardBody,
              )
            : Listener(
                onPointerDown: _handlePointerDown,
                onPointerUp: _handlePointerUp,
                onPointerCancel: (_) => _cancelHold(),
                behavior: HitTestBehavior.opaque,
                child: cardBody,
              ),
      ),
    ),
    );

    final tileScale = switch (widget.tileSizeOverride) {
      2 => 1.07,
      4 => 0.86,
      _ => 1.0,
    };
    final scaled = tileScale == 1.0
        ? decorated
        : Transform.scale(scale: tileScale, child: decorated);

    return RepaintBoundary(
      child: Semantics(
        button: true,
        label: widget.label,
        selected: widget.isSelected,
        child: scaled,
      ),
    );
  }

  Widget _editBadge(String text, Color bg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontFamily: 'Menbere',
          fontSize: 9.5,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    );
  }
}

/// Fixed Yes / No / Help bar rendered horizontally at bottom (portrait & tablet
/// landscape) or vertically on the right side (`height < 420` phone landscape).
class CommunicatorYesNoHelpBar extends StatelessWidget {
  const CommunicatorYesNoHelpBar({
    super.key,
    required this.axis,
    required this.yesLabel,
    required this.noLabel,
    required this.helpLabel,
    required this.minButtonSize,
    required this.labelFontSize,
    required this.selectedSlug,
    required this.highContrast,
    required this.touchDelayMs,
    required this.onTapYes,
    required this.onTapNo,
    required this.onTapHelp,
    this.yesImagePath = 'symbols/yes.png',
    this.yesIsPlaceholder = false,
    this.noImagePath = 'symbols/no.png',
    this.noIsPlaceholder = false,
    this.helpImagePath = 'symbols/help_me.png',
    this.helpIsPlaceholder = false,
    this.editMode = false,
  });

  final Axis axis;
  final String yesLabel;
  final String noLabel;
  final String helpLabel;
  final double minButtonSize;
  final double labelFontSize;
  final String? selectedSlug;
  final bool highContrast;
  final int touchDelayMs;
  final VoidCallback onTapYes;
  final VoidCallback onTapNo;
  final VoidCallback onTapHelp;
  final String? yesImagePath;
  final bool yesIsPlaceholder;
  final String? noImagePath;
  final bool noIsPlaceholder;
  final String? helpImagePath;
  final bool helpIsPlaceholder;
  final bool editMode;

  @override
  Widget build(BuildContext context) {
    final gap = axis == Axis.horizontal ? 10.0 : 8.0;
    final buttons = <Widget>[
      Expanded(
        child: _FixedBarButton(
          key: const Key('fixed_bar_yes'),
          slug: 'yes',
          imagePath: yesImagePath,
          isPlaceholder: yesIsPlaceholder,
          label: yesLabel,
          backgroundColor: CommunicatorPalette.yesButtonColor(),
          minSize: minButtonSize,
          labelFontSize: labelFontSize,
          isSelected: selectedSlug == 'home.yes' || selectedSlug == 'yes',
          highContrast: highContrast,
          touchDelayMs: touchDelayMs,
          verticalLayout: axis == Axis.vertical,
          editMode: editMode,
          onActivate: onTapYes,
        ),
      ),
      SizedBox(
        width: axis == Axis.horizontal ? gap : 0,
        height: axis == Axis.vertical ? gap : 0,
      ),
      Expanded(
        child: _FixedBarButton(
          key: const Key('fixed_bar_no'),
          slug: 'no',
          imagePath: noImagePath,
          isPlaceholder: noIsPlaceholder,
          label: noLabel,
          backgroundColor: CommunicatorPalette.noButtonColor(),
          minSize: minButtonSize,
          labelFontSize: labelFontSize,
          isSelected: selectedSlug == 'home.no' || selectedSlug == 'no',
          highContrast: highContrast,
          touchDelayMs: touchDelayMs,
          verticalLayout: axis == Axis.vertical,
          editMode: editMode,
          onActivate: onTapNo,
        ),
      ),
      SizedBox(
        width: axis == Axis.horizontal ? gap : 0,
        height: axis == Axis.vertical ? gap : 0,
      ),
      Expanded(
        child: _FixedBarButton(
          key: const Key('fixed_bar_help'),
          slug: 'help_me',
          imagePath: helpImagePath,
          isPlaceholder: helpIsPlaceholder,
          label: helpLabel,
          backgroundColor: CommunicatorPalette.helpButtonColor(),
          minSize: minButtonSize,
          labelFontSize: labelFontSize,
          isSelected:
              selectedSlug == 'home.help_me' || selectedSlug == 'help_me',
          highContrast: highContrast,
          touchDelayMs: touchDelayMs,
          verticalLayout: axis == Axis.vertical,
          editMode: editMode,
          onActivate: onTapHelp,
        ),
      ),
    ];

    return KeyedSubtree(
      key: const Key('communicator_yes_no_help_bar'),
      child: axis == Axis.horizontal
          ? Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: buttons,
                ),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: buttons,
            ),
    );
  }
}

class _FixedBarButton extends StatefulWidget {
  const _FixedBarButton({
    super.key,
    required this.slug,
    required this.imagePath,
    required this.isPlaceholder,
    required this.label,
    required this.backgroundColor,
    required this.minSize,
    required this.labelFontSize,
    required this.isSelected,
    required this.highContrast,
    required this.touchDelayMs,
    required this.verticalLayout,
    required this.editMode,
    required this.onActivate,
  });

  final String slug;
  final String? imagePath;
  final bool isPlaceholder;
  final String label;
  final Color backgroundColor;
  final double minSize;
  final double labelFontSize;
  final bool isSelected;
  final bool highContrast;
  final int touchDelayMs;
  final bool verticalLayout;
  final bool editMode;
  final VoidCallback onActivate;

  @override
  State<_FixedBarButton> createState() => _FixedBarButtonState();
}

class _FixedBarButtonState extends State<_FixedBarButton> {
  Timer? _holdTimer;

  @override
  void dispose() {
    _holdTimer?.cancel();
    super.dispose();
  }

  void _cancelHold() {
    _holdTimer?.cancel();
    _holdTimer = null;
  }

  void _startHold() {
    if (widget.touchDelayMs <= 0 || widget.editMode) return;
    _holdTimer?.cancel();
    _holdTimer = Timer(Duration(milliseconds: widget.touchDelayMs), () {
      if (mounted) widget.onActivate();
    });
  }

  @override
  Widget build(BuildContext context) {
    final accent = widget.backgroundColor;
    final surfaceBg = widget.highContrast
        ? const Color(0xFF141414)
        : (Color.lerp(
              Colors.white,
              accent,
              widget.isSelected ? 0.22 : 0.11,
            ) ??
            Colors.white);
    final borderColor = widget.highContrast
        ? (widget.isSelected ? Colors.white : accent)
        : (widget.isSelected ? accent : accent.withValues(alpha: 0.35));
    final borderWidth = widget.highContrast
        ? (widget.isSelected ? 3.0 : 2.5)
        : (widget.isSelected ? 2.5 : 1.5);
    final textColor = widget.highContrast
        ? Colors.white
        : (Color.lerp(accent, Colors.black, 0.32) ?? const Color(0xFF0F172A));
    final hasImage = !widget.isPlaceholder &&
        widget.imagePath != null &&
        widget.imagePath!.trim().isNotEmpty;

    final inner = LayoutBuilder(
      builder: (context, constraints) {
        final maxH = constraints.maxHeight;
        final maxW = constraints.maxWidth;
        final symbolSize = widget.verticalLayout
            ? (maxH * 0.38).clamp(20.0, 30.0)
            : (maxH * 0.50).clamp(22.0, 32.0);

        final textWidget = Text(
          widget.label,
          maxLines: 1,
          softWrap: false,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'Menbere',
            fontSize: (widget.labelFontSize - 1).clamp(13.0, 17.0),
            fontWeight: FontWeight.w700,
            color: textColor,
          ),
        );

        if (!hasImage) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: ConstrainedBox(
                  constraints:
                      BoxConstraints(maxWidth: (maxW - 24).clamp(24.0, 300.0)),
                  child: textWidget,
                ),
              ),
            ),
          );
        }

        if (widget.verticalLayout) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AacSymbol(
                  path: widget.imagePath,
                  slug: widget.slug,
                  size: symbolSize,
                  fallback: const SizedBox.shrink(),
                ),
                const SizedBox(height: 4),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: (maxW - 12).clamp(24.0, 300.0),
                      ),
                      child: textWidget,
                    ),
                  ),
                ),
              ],
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AacSymbol(
                path: widget.imagePath,
                slug: widget.slug,
                size: symbolSize,
                fallback: const SizedBox.shrink(),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: textWidget,
                ),
              ),
            ],
          ),
        );
      },
    );

    final body = widget.editMode
        ? Stack(
            children: [
              Positioned.fill(child: inner),
              Positioned(
                top: 3,
                right: 5,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    'Edit',
                    style: TextStyle(
                      fontFamily: 'Menbere',
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          )
        : inner;

    final useHoldDelay = widget.touchDelayMs > 0 && !widget.editMode;

    final card = Material(
      color: surfaceBg,
      elevation: widget.highContrast ? 0 : (widget.isSelected ? 2 : 0.5),
      shadowColor: accent.withValues(alpha: 0.18),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: borderColor, width: borderWidth),
      ),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: 48,
          minHeight: widget.minSize,
        ),
        child: !useHoldDelay
            ? InkWell(
                onTap: widget.onActivate,
                borderRadius: BorderRadius.circular(16),
                child: body,
              )
            : Listener(
                onPointerDown: (_) => _startHold(),
                onPointerUp: (_) => _cancelHold(),
                onPointerCancel: (_) => _cancelHold(),
                behavior: HitTestBehavior.opaque,
                child: body,
              ),
      ),
    );

    return Semantics(
      button: true,
      label: widget.label,
      selected: widget.isSelected,
      child: card,
    );
  }
}

/// Text-only PIN verification dialog (no icons).
Future<String?> showCommunicatorPinDialog(
  BuildContext context, {
  required CommunicatorStrings strings,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _CommunicatorPinDialog(strings: strings),
  );
}

class _CommunicatorPinDialog extends StatefulWidget {
  const _CommunicatorPinDialog({required this.strings});

  final CommunicatorStrings strings;

  @override
  State<_CommunicatorPinDialog> createState() => _CommunicatorPinDialogState();
}

class _CommunicatorPinDialogState extends State<_CommunicatorPinDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.strings.pinDialogTitle,
        style: const TextStyle(fontFamily: 'Menbere'),
      ),
      content: TextField(
        key: const Key('communicator_pin_field'),
        controller: _controller,
        autofocus: true,
        keyboardType: TextInputType.number,
        maxLength: 4,
        obscureText: true,
        decoration: const InputDecoration(
          counterText: '',
          border: OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(
            widget.strings.cancel,
            style: const TextStyle(fontFamily: 'Menbere'),
          ),
        ),
        FilledButton(
          key: const Key('communicator_pin_ok'),
          onPressed: () => Navigator.pop(context, _controller.text.trim()),
          child: Text(
            widget.strings.unlock,
            style: const TextStyle(fontFamily: 'Menbere'),
          ),
        ),
      ],
    );
  }
}
