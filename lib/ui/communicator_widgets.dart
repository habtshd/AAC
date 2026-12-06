import 'dart:async';

import 'package:flutter/material.dart';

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
}

/// Top zone sentence bar with optional Back, rounded sentence display, Clear,
/// primary dark Speak/Stop button, and Settings button. Uses text labels only.
class CommunicatorSentenceBar extends StatelessWidget {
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

  @override
  Widget build(BuildContext context) {
    final surface = CommunicatorPalette.surfaceBackground(highContrast: highContrast);
    final borderColor = highContrast ? Colors.white70 : const Color(0xFFD5DCE6);
    final textColor = CommunicatorPalette.primaryText(highContrast: highContrast);
    final hintColor = CommunicatorPalette.mutedText(highContrast: highContrast);

    final speakBg = highContrast ? Colors.white : const Color(0xFF111827);
    final speakFg = highContrast ? Colors.black : Colors.white;

    final hasSentence = sentenceText.trim().isNotEmpty;
    final displayText = hasSentence ? sentenceText : strings.homeTitle;

    Widget buildTextControl({
      required Key buttonKey,
      required String label,
      required VoidCallback onPressed,
      Color? bgColor,
      Color? fgColor,
      Color? outlineColor,
    }) {
      return OutlinedButton(
        key: buttonKey,
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: bgColor ?? surface,
          foregroundColor: fgColor ?? textColor,
          side: BorderSide(
            color: outlineColor ?? borderColor,
            width: highContrast ? 2.0 : 1.2,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          padding: EdgeInsets.symmetric(
            horizontal: spec.isPhoneLandscape ? 10 : 12,
            vertical: spec.isPhoneLandscape ? 6 : 8,
          ),
          minimumSize: Size(0, spec.isPhoneLandscape ? 40 : 44),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            maxLines: 1,
            style: const TextStyle(
              fontFamily: 'Menbere',
              fontWeight: FontWeight.w700,
              fontSize: 15,
            ),
          ),
        ),
      );
    }

    final speakButton = FilledButton(
      key: const Key('communicator_speak_button'),
      onPressed: isSpeaking ? onStop : (hasSentence ? onSpeak : null),
      style: FilledButton.styleFrom(
        backgroundColor: speakBg,
        foregroundColor: speakFg,
        disabledBackgroundColor:
            highContrast ? const Color(0xFF2B2B2B) : const Color(0xFF4B5563),
        disabledForegroundColor: Colors.white70,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        padding: EdgeInsets.symmetric(
          horizontal: spec.isPhoneLandscape ? 14 : 18,
          vertical: spec.isPhoneLandscape ? 6 : 10,
        ),
        minimumSize: Size(spec.isPhoneLandscape ? 72 : 84, spec.isPhoneLandscape ? 40 : 46),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          isSpeaking ? strings.stop : strings.speak,
          maxLines: 1,
          style: const TextStyle(
            fontFamily: 'Menbere',
            fontWeight: FontWeight.w700,
            fontSize: 16,
          ),
        ),
      ),
    );

    final sentenceCard = Container(
      key: const Key('communicator_sentence_bar'),
      padding: EdgeInsets.symmetric(
        horizontal: spec.isPhoneLandscape ? 10 : 12,
        vertical: spec.isPhoneLandscape ? 4 : 6,
      ),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isSpeaking
              ? (highContrast ? Colors.white : const Color(0xFF111827))
              : borderColor,
          width: isSpeaking ? 2.5 : (highContrast ? 2.0 : 1.2),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  displayText,
                  maxLines: 1,
                  style: TextStyle(
                    fontFamily: 'Menbere',
                    fontSize: spec.sentenceFontSize,
                    fontWeight: hasSentence ? FontWeight.w700 : FontWeight.w500,
                    color: hasSentence ? textColor : hintColor,
                  ),
                ),
              ),
            ),
          ),
          if (hasSentence) ...[
            const SizedBox(width: 8),
            buildTextControl(
              buttonKey: const Key('communicator_clear_button'),
              label: strings.clear,
              onPressed: onClear,
            ),
          ],
          const SizedBox(width: 8),
          speakButton,
        ],
      ),
    );

    final keyboardBtn = showKeyboardButton && onOpenKeyboard != null
        ? buildTextControl(
            buttonKey: const Key('communicator_keyboard_button'),
            label: 'Keyboard',
            onPressed: onOpenKeyboard!,
          )
        : null;

    if (spec.isPhoneLandscape) {
      return SizedBox(
        height: spec.slimHeaderHeight,
        child: Row(
          children: [
            if (canPop) ...[
              buildTextControl(
                buttonKey: const Key('communicator_back_button'),
                label: strings.back,
                onPressed: onBack,
              ),
              const SizedBox(width: 8),
            ],
            Expanded(child: sentenceCard),
            if (keyboardBtn != null) ...[
              const SizedBox(width: 8),
              keyboardBtn,
            ],
            const SizedBox(width: 8),
            buildTextControl(
              buttonKey: const Key('communicator_settings_button'),
              label: strings.settings,
              onPressed: onSettings,
            ),
          ],
        ),
      );
    }

    if (spec.isCompactHeader) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              if (canPop)
                buildTextControl(
                  buttonKey: const Key('communicator_back_button'),
                  label: strings.back,
                  onPressed: onBack,
                ),
              if (canPop && screenTitle != null && screenTitle!.isNotEmpty) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    screenTitle!,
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
              ] else
                const Spacer(),
              if (keyboardBtn != null) ...[
                keyboardBtn,
                const SizedBox(width: 8),
              ],
              buildTextControl(
                buttonKey: const Key('communicator_settings_button'),
                label: strings.settings,
                onPressed: onSettings,
              ),
            ],
          ),
          const SizedBox(height: 8),
          sentenceCard,
        ],
      );
    }

    return Row(
      children: [
        if (canPop) ...[
          buildTextControl(
            buttonKey: const Key('communicator_back_button'),
            label: strings.back,
            onPressed: onBack,
          ),
          const SizedBox(width: 10),
        ],
        Expanded(child: sentenceCard),
        if (keyboardBtn != null) ...[
          const SizedBox(width: 10),
          keyboardBtn,
        ],
        const SizedBox(width: 10),
        buildTextControl(
          buttonKey: const Key('communicator_settings_button'),
          label: strings.settings,
          onPressed: onSettings,
        ),
      ],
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

  void _handlePointerDown(PointerDownEvent event) {
    if (widget.touchDelayMs <= 0) return;
    _holdTimer?.cancel();
    setState(() => _isPressed = true);
    _holdTimer = Timer(Duration(milliseconds: widget.touchDelayMs), () {
      if (!mounted) return;
      setState(() => _isPressed = false);
      widget.onActivate();
    });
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
        final symbolSize = (usableH * 0.58).clamp(24.0, usableW * 0.78);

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
                flex: 6,
                child: Center(
                  child: AacSymbol(
                    path: widget.imagePath,
                    slug: widget.slug,
                    size: symbolSize,
                    fallback: const SizedBox.shrink(),
                  ),
                ),
              ),
              Expanded(
                flex: 4,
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
            if (widget.showOneTapDot && !widget.editMode)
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
            if (widget.editMode)
              Positioned(
                top: 4,
                left: 4,
                right: 4,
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
                  ],
                ),
              ),
          ],
        );
      },
    );

    final effectiveOpacity =
        (widget.editMode && widget.isHiddenTile) ? 0.48 : 1.0;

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
        child: widget.touchDelayMs <= 0
            ? InkWell(
                onTap: widget.onActivate,
                borderRadius: BorderRadius.circular(16),
                child: cardBody,
              )
            : Listener(
                onPointerDown: _handlePointerDown,
                onPointerUp: (_) => _cancelHold(),
                onPointerCancel: (_) => _cancelHold(),
                behavior: HitTestBehavior.opaque,
                child: cardBody,
              ),
      ),
    ),
    );

    return Semantics(
      button: true,
      label: widget.label,
      selected: widget.isSelected,
      child: decorated,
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

  @override
  Widget build(BuildContext context) {
    final gap = axis == Axis.horizontal ? 10.0 : 8.0;
    final buttons = <Widget>[
      Expanded(
        child: _FixedBarButton(
          key: const Key('fixed_bar_yes'),
          slug: 'yes',
          imagePath: 'symbols/yes.png',
          label: yesLabel,
          backgroundColor: CommunicatorPalette.yesButtonColor(),
          minSize: minButtonSize,
          labelFontSize: labelFontSize,
          isSelected: selectedSlug == 'home.yes' || selectedSlug == 'yes',
          highContrast: highContrast,
          touchDelayMs: touchDelayMs,
          verticalLayout: axis == Axis.vertical,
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
          imagePath: 'symbols/no.png',
          label: noLabel,
          backgroundColor: CommunicatorPalette.noButtonColor(),
          minSize: minButtonSize,
          labelFontSize: labelFontSize,
          isSelected: selectedSlug == 'home.no' || selectedSlug == 'no',
          highContrast: highContrast,
          touchDelayMs: touchDelayMs,
          verticalLayout: axis == Axis.vertical,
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
          imagePath: 'symbols/help_me.png',
          label: helpLabel,
          backgroundColor: CommunicatorPalette.helpButtonColor(),
          minSize: minButtonSize,
          labelFontSize: labelFontSize,
          isSelected:
              selectedSlug == 'home.help_me' || selectedSlug == 'help_me',
          highContrast: highContrast,
          touchDelayMs: touchDelayMs,
          verticalLayout: axis == Axis.vertical,
          onActivate: onTapHelp,
        ),
      ),
    ];

    return KeyedSubtree(
      key: const Key('communicator_yes_no_help_bar'),
      child: axis == Axis.horizontal
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: buttons,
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
    required this.label,
    required this.backgroundColor,
    required this.minSize,
    required this.labelFontSize,
    required this.isSelected,
    required this.highContrast,
    required this.touchDelayMs,
    required this.verticalLayout,
    required this.onActivate,
  });

  final String slug;
  final String imagePath;
  final String label;
  final Color backgroundColor;
  final double minSize;
  final double labelFontSize;
  final bool isSelected;
  final bool highContrast;
  final int touchDelayMs;
  final bool verticalLayout;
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
    if (widget.touchDelayMs <= 0) return;
    _holdTimer?.cancel();
    _holdTimer = Timer(Duration(milliseconds: widget.touchDelayMs), () {
      if (mounted) widget.onActivate();
    });
  }

  @override
  Widget build(BuildContext context) {
    final borderColor = widget.isSelected
        ? Colors.white
        : (widget.highContrast ? Colors.white : Colors.black26);
    final borderWidth = widget.isSelected ? 3.5 : (widget.highContrast ? 2.5 : 1.0);

    final inner = LayoutBuilder(
      builder: (context, constraints) {
        final maxH = constraints.maxHeight;
        final maxW = constraints.maxWidth;
        final symbolSize = widget.verticalLayout
            ? (maxH * 0.42).clamp(22.0, 42.0)
            : (maxH * 0.52).clamp(24.0, 44.0);

        final textWidget = Text(
          widget.label,
          maxLines: 1,
          softWrap: false,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'Menbere',
            fontSize: widget.labelFontSize,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        );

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
                      constraints: BoxConstraints(maxWidth: (maxW - 12).clamp(24.0, 300.0)),
                      child: textWidget,
                    ),
                  ),
                ),
              ],
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AacSymbol(
                path: widget.imagePath,
                slug: widget.slug,
                size: symbolSize,
                fallback: const SizedBox.shrink(),
              ),
              const SizedBox(width: 6),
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

    final card = Material(
      color: widget.backgroundColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: borderColor, width: borderWidth),
      ),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: widget.minSize,
          minHeight: widget.minSize,
        ),
        child: widget.touchDelayMs <= 0
            ? InkWell(
                onTap: widget.onActivate,
                borderRadius: BorderRadius.circular(16),
                child: inner,
              )
            : Listener(
                onPointerDown: (_) => _startHold(),
                onPointerUp: (_) => _cancelHold(),
                onPointerCancel: (_) => _cancelHold(),
                behavior: HitTestBehavior.opaque,
                child: inner,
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
