import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'communicator_responsive.dart';
import 'symbol_widget.dart';
import 'forgot_pin_dialog.dart';

/// Localized UI labels for communicator controls (no icons).
/// Menus and buttons are always Amharic. The chosen language only changes the
/// cards and what is spoken.
const String kUiLanguage = 'am';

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

  String get close => switch (language) {
        'en' => 'Close',
        'om' => 'Cufi',
        'ti' => 'ዕጸው',
        _ => 'ዝጋ',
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

  String get forgotPin => switch (language) {
        'en' => 'Forgot PIN?',
        'om' => 'PIN dagattee?',
        'ti' => 'PIN ረሲዕካ?',
        _ => 'PIN ረሱ?',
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

  String get hideFavoritesFromHome => switch (language) {
        'en' => 'Remove favorites from Home',
        'om' => 'Jaallatamoo Mana irraa kaasi',
        'ti' => 'ዝተፈተዉ ካብ መበገሲ ኣልግስ',
        _ => 'ተወዳጆችን ከመነሻ ገጽ አንሳ',
      };

  String get showFavoritesOnHome => switch (language) {
        'en' => 'Show favorites on Home',
        'om' => 'Jaallatamoo Mana irratti agarsiisi',
        'ti' => 'ዝተፈተዉ ኣብ መበገሲ ኣርእይ',
        _ => 'ተወዳጆችን በመነሻ ገጽ አሳይ',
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

/// The spoken sentence, large, over a blurred screen. It closes by itself a few
/// seconds after the voice stops, or when the person taps outside or Close.
class CommunicatorSentencePopup extends StatefulWidget {
  const CommunicatorSentencePopup({
    super.key,
    required this.spec,
    required this.strings,
    required this.text,
    required this.isSpeaking,
    required this.highContrast,
    required this.onSpeak,
    required this.onStop,
    required this.onClose,
    this.imagePath,
    this.slug = '',
  });

  final CommunicatorLayoutSpec spec;
  final CommunicatorStrings strings;
  final String text;
  final String? imagePath;
  final String slug;
  final bool isSpeaking;
  final bool highContrast;
  final VoidCallback onSpeak;
  final VoidCallback onStop;
  final VoidCallback onClose;

  /// How long the sentence stays readable once nothing is being spoken.
  static const Duration closeDelay = Duration(seconds: 5);

  @override
  State<CommunicatorSentencePopup> createState() =>
      _CommunicatorSentencePopupState();
}

class _CommunicatorSentencePopupState extends State<CommunicatorSentencePopup> {
  Timer? _closeTimer;

  @override
  void initState() {
    super.initState();
    _restartTimer();
  }

  @override
  void didUpdateWidget(covariant CommunicatorSentencePopup oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isSpeaking != widget.isSpeaking ||
        oldWidget.text != widget.text) {
      _restartTimer();
    }
  }

  @override
  void dispose() {
    _closeTimer?.cancel();
    super.dispose();
  }

  void _restartTimer() {
    _closeTimer?.cancel();
    if (widget.isSpeaking) return;
    _closeTimer = Timer(CommunicatorSentencePopup.closeDelay, () {
      if (mounted) widget.onClose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final hc = widget.highContrast;
    final surface = CommunicatorPalette.surfaceBackground(highContrast: hc);
    final textColor = CommunicatorPalette.primaryText(highContrast: hc);
    final hasImage = widget.imagePath?.trim().isNotEmpty ?? false;
    final imageSize = widget.spec.isPhoneLandscape
        ? 88.0
        : (widget.spec.isTablet ? 200.0 : 150.0);

    ButtonStyle buttonStyle(Color bg, Color fg, Color border) =>
        FilledButton.styleFrom(
          backgroundColor: bg,
          foregroundColor: fg,
          minimumSize: const Size(0, 56),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: border, width: 1.5),
          ),
        );
    Widget buttonLabel(String label) => FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            maxLines: 1,
            style: const TextStyle(
              fontFamily: 'Menbere',
              fontWeight: FontWeight.w700,
              fontSize: 18,
            ),
          ),
        );
    final speakBg = hc ? Colors.white : const Color(0xFF111827);

    return BlockSemantics(
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              key: const Key('sentence_popup_barrier'),
              behavior: HitTestBehavior.opaque,
              onTap: widget.onClose,
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                child: ColoredBox(color: Colors.black.withValues(alpha: 0.28)),
              ),
            ),
          ),
          SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Material(
                    key: const Key('communicator_sentence_popup'),
                    color: surface,
                    elevation: hc ? 0 : 12,
                    clipBehavior: Clip.antiAlias,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(28),
                      side: hc
                          ? const BorderSide(color: Colors.white, width: 2)
                          : BorderSide.none,
                    ),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (hasImage) ...[
                            Center(
                              child: AacSymbol(
                                path: widget.imagePath,
                                slug: widget.slug,
                                size: imageSize,
                                fallback: const SizedBox.shrink(),
                              ),
                            ),
                            const SizedBox(height: 14),
                          ],
                          Text(
                            widget.text,
                            key: const Key('sentence_popup_text'),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: 'Menbere',
                              fontSize: widget.spec.sentenceFontSize + 6,
                              fontWeight: FontWeight.w700,
                              color: textColor,
                            ),
                          ),
                          const SizedBox(height: 20),
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton(
                                  key: const Key('sentence_popup_close'),
                                  onPressed: widget.onClose,
                                  style: buttonStyle(
                                    surface,
                                    textColor,
                                    hc
                                        ? Colors.white70
                                        : const Color(0xFFD5DCE6),
                                  ),
                                  child: buttonLabel(widget.strings.close),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: FilledButton(
                                  key: const Key('communicator_speak_button'),
                                  onPressed: widget.isSpeaking
                                      ? widget.onStop
                                      : widget.onSpeak,
                                  style: buttonStyle(
                                    speakBg,
                                    hc ? Colors.black : Colors.white,
                                    speakBg,
                                  ),
                                  child: buttonLabel(widget.isSpeaking
                                      ? widget.strings.stop
                                      : widget.strings.speak),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Orange mark: downloaded sounds have a newer version to download.
class SoundUpdateMark extends StatelessWidget {
  const SoundUpdateMark({super.key});

  @override
  Widget build(BuildContext context) => Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(
          color: const Color(0xFFC2410C),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 1.5),
        ),
        child: const Icon(
          Icons.sync_rounded,
          size: 14,
          color: Colors.white,
          semanticLabel: 'Sound update',
        ),
      );
}

/// Compact 1-row bottom menu bar housing: Home, Search, `+`,
/// and Settings so tiles get maximum screen space above system navigation bars.
class CommunicatorOverlappedBottomMenu extends StatelessWidget {
  const CommunicatorOverlappedBottomMenu({
    super.key,
    required this.spec,
    required this.strings,
    required this.highContrast,
    required this.isHomeActive,
    required this.isSearchOpen,
    required this.onHome,
    required this.onToggleSearch,
    required this.onQuickAdd,
    required this.onSettings,
    this.soundUpdate = false,
  });

  final CommunicatorLayoutSpec spec;
  final CommunicatorStrings strings;
  final bool highContrast;
  final bool isHomeActive;
  final bool isSearchOpen;
  final VoidCallback onHome;
  final VoidCallback onToggleSearch;
  final VoidCallback onQuickAdd;
  final VoidCallback onSettings;

  /// Shows the update mark on Settings: downloaded sounds have a new version.
  final bool soundUpdate;

  /// Space the menu takes; pages add it below their last tile.
  static const double height = 64;

  @override
  Widget build(BuildContext context) {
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
      IconData? icon,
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
          elevation: highContrast ? 0 : 5,
          shadowColor: const Color(0x660F172A),
          side: BorderSide(
            color: border,
            width: highlighted || primary ? 1.8 : 1.1,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          minimumSize: const Size(0, 52),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 15),
                const SizedBox(width: 3),
              ],
              Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  fontFamily: 'Menbere',
                  fontWeight: FontWeight.w700,
                  fontSize:
                      primary ? 20 : (spec.isPhonePortrait ? 12.5 : 13.5),
                ),
              ),
            ],
          ),
        ),
      );
    }

    // No dock background: the buttons float over the scrolling tiles.
    return Material(
      key: const Key('communicator_overlapped_bottom_menu'),
      color: Colors.transparent,
      elevation: 0,
      clipBehavior: Clip.none,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          key: const Key('communicator_bottom_menu_bar'),
          children: [
            Expanded(
              child: buildMenuButton(
                buttonKey: const Key('communicator_home_button'),
                label: strings.homeButton,
                highlighted: isHomeActive && !isSearchOpen,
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
                buttonKey: const Key('communicator_quick_add_button'),
                label: '+',
                primary: true,
                onPressed: onQuickAdd,
              ),
            ),
            const SizedBox(width: 5),
            Expanded(
              child: Stack(
                clipBehavior: Clip.none,
                fit: StackFit.passthrough,
                children: [
                  buildMenuButton(
                    buttonKey: const Key('communicator_settings_button'),
                    label: strings.settings,
                    // Only the installed Android app downloads updates.
                    icon: !kIsWeb &&
                            defaultTargetPlatform == TargetPlatform.android
                        ? Icons.download_rounded
                        : null,
                    onPressed: onSettings,
                  ),
                  if (soundUpdate)
                    const Positioned(
                      top: -5,
                      right: -3,
                      child: IgnorePointer(child: SoundUpdateMark()),
                    ),
                ],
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
                          minWidth: 44,
                          minHeight: 44,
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
                onTap: widget.onActivate,
                onLongPress: widget.onLongPress ??
                    (widget.editMode ? widget.onEditBadgeTap : null),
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
        // Hold-to-press only watches raw touches, which TalkBack and Switch
        // Access never send, so give them a direct activate action.
        onTap: useHoldDelay ? widget.onActivate : null,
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

/// Fixed Yes / No bar at the top of every page.
class CommunicatorYesNoBar extends StatelessWidget {
  const CommunicatorYesNoBar({
    super.key,
    required this.yesLabel,
    required this.noLabel,
    required this.minButtonSize,
    required this.labelFontSize,
    required this.selectedSlug,
    required this.highContrast,
    required this.touchDelayMs,
    required this.onTapYes,
    required this.onTapNo,
    this.yesImagePath = 'symbols/yes.png',
    this.yesIsPlaceholder = false,
    this.noImagePath = 'symbols/no.png',
    this.noIsPlaceholder = false,
    this.editMode = false,
  });

  final String yesLabel;
  final String noLabel;
  final double minButtonSize;
  final double labelFontSize;
  final String? selectedSlug;
  final bool highContrast;
  final int touchDelayMs;
  final VoidCallback onTapYes;
  final VoidCallback onTapNo;
  final String? yesImagePath;
  final bool yesIsPlaceholder;
  final String? noImagePath;
  final bool noIsPlaceholder;
  final bool editMode;

  @override
  Widget build(BuildContext context) {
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
          editMode: editMode,
          onActivate: onTapYes,
        ),
      ),
      const SizedBox(width: 10),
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
          editMode: editMode,
          onActivate: onTapNo,
        ),
      ),
    ];

    return KeyedSubtree(
      key: const Key('communicator_yes_no_bar'),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: buttons,
          ),
        ),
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
        final symbolSize = (maxH * 0.50).clamp(22.0, 32.0);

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
      // Hold-to-press only watches raw touches, which TalkBack and Switch
      // Access never send, so give them a direct activate action.
      onTap: useHoldDelay ? widget.onActivate : null,
      child: card,
    );
  }
}

/// Text-only PIN verification dialog (no icons).
Future<String?> showCommunicatorPinDialog(
  BuildContext context, {
  required CommunicatorStrings strings,
  bool canReset = false,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) =>
        _CommunicatorPinDialog(strings: strings, canReset: canReset),
  );
}

class _CommunicatorPinDialog extends StatefulWidget {
  const _CommunicatorPinDialog(
      {required this.strings, required this.canReset});

  final CommunicatorStrings strings;

  /// True when unlocking, false when choosing a new PIN.
  final bool canReset;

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
        if (widget.canReset)
          TextButton(
            key: const Key('communicator_pin_forgot'),
            onPressed: () async {
              final reset = await showForgotPinDialog(context,
                  language: widget.strings.language);
              if (reset && context.mounted) Navigator.pop(context);
            },
            child: Text(
              widget.strings.forgotPin,
              style: const TextStyle(fontFamily: 'Menbere'),
            ),
          ),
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
