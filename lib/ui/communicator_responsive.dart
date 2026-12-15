import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'contrast.dart';

/// Responsive layout metrics computed from current viewport constraints and
/// accessibility settings (Section 5 and Section 5B).
class CommunicatorLayoutSpec {
  const CommunicatorLayoutSpec._({
    required this.viewportSize,
    required this.isTablet,
    required this.isPhoneLandscape,
    required this.isCompactHeader,
    required this.maxContentWidth,
    required this.minTileSize,
    required this.gridSpacing,
    required this.outerPadding,
    required this.yesNoHelpHeight,
    required this.yesNoHelpSideWidth,
    required this.slimHeaderHeight,
    required this.baseLabelFontSize,
    required this.sentenceFontSize,
    required this.preferredColumns,
    required this.textScaleFactor,
  });

  factory CommunicatorLayoutSpec.fromConstraints({
    required Size viewportSize,
    required int preferredColumns,
    required int textSizeIndex,
    required double textScaleFactor,
  }) {
    final isTablet = viewportSize.shortestSide >= 600;
    final isPhoneLandscape = viewportSize.height < 420;
    final isPhonePortrait =
        !isTablet && !isPhoneLandscape && viewportSize.width < 600;
    final isCompactHeader = viewportSize.width < 560 && !isPhoneLandscape;
    final maxContentWidth =
        viewportSize.width > 1200 ? 1200.0 : viewportSize.width;
    final minTileSize = isTablet ? 88.0 : (isPhonePortrait ? 84.0 : 72.0);
    final gridSpacing = isTablet ? 12.0 : 10.0;
    final outerPadding = isPhoneLandscape
        ? const EdgeInsets.symmetric(horizontal: 10, vertical: 6)
        : EdgeInsets.symmetric(
            horizontal: isTablet ? 16 : 12,
            vertical: isTablet ? 12 : 8,
          );
    final sizeDelta = textSizeIndex.clamp(0, 2) * 2.0;
    final baseLabelFontSize = (isTablet ? 16.0 : 14.0) + sizeDelta;
    final sentenceFontSize =
        (isPhoneLandscape ? 20.0 : (isTablet ? 24.0 : 20.0)) + sizeDelta;

    return CommunicatorLayoutSpec._(
      viewportSize: viewportSize,
      isTablet: isTablet,
      isPhoneLandscape: isPhoneLandscape,
      isCompactHeader: isCompactHeader,
      maxContentWidth: maxContentWidth,
      minTileSize: minTileSize,
      gridSpacing: gridSpacing,
      outerPadding: outerPadding,
      yesNoHelpHeight: isTablet ? 60.0 : (isPhonePortrait ? 56.0 : 54.0),
      yesNoHelpSideWidth: 88.0,
      slimHeaderHeight: 54.0,
      baseLabelFontSize: baseLabelFontSize,
      sentenceFontSize: sentenceFontSize,
      preferredColumns: preferredColumns.clamp(2, 6),
      textScaleFactor: textScaleFactor,
    );
  }

  final Size viewportSize;
  final bool isTablet;
  final bool isPhoneLandscape;
  final bool isCompactHeader;
  final double maxContentWidth;
  final double minTileSize;
  final double gridSpacing;
  final EdgeInsets outerPadding;
  final double yesNoHelpHeight;
  final double yesNoHelpSideWidth;
  final double slimHeaderHeight;
  final double baseLabelFontSize;
  final double sentenceFontSize;
  final int preferredColumns;
  final double textScaleFactor;

  int get homeColumns => 3;

  bool get isPhonePortrait =>
      !isTablet && !isPhoneLandscape && viewportSize.width < 600;

  /// Computes Main Hub column count: adapts to 2 columns on phone portrait
  /// (for clean 2x3 grids per screen), or user's preferred columns on larger screens.
  int computeHubColumns(double availableWidth) {
    if (isPhonePortrait) {
      return availableWidth >= (minTileSize * 2 + gridSpacing) ? 2 : 1;
    }
    final int maxCols = (availableWidth < 520 && !isPhoneLandscape) ? 3 : 4;
    final fitMax = ((availableWidth + gridSpacing) / (minTileSize + gridSpacing))
        .floor()
        .clamp(1, maxCols);
    return math.min(preferredColumns.clamp(2, maxCols), fitMax).clamp(1, maxCols);
  }

  /// Computes category grid column count: 2 columns by default on phone portrait
  /// (so 2x3 = 6 tiles fill one screen cleanly), bounded by Settings & screen class.
  int computeCategoryColumns(double availableWidth) {
    final int sizeClassMax;
    if (isPhoneLandscape) {
      sizeClassMax = 4;
    } else if (isPhonePortrait) {
      sizeClassMax = preferredColumns >= 6 ? 3 : 2;
    } else if (viewportSize.width < 600) {
      sizeClassMax = 3;
    } else if (viewportSize.width < 900) {
      sizeClassMax = 5;
    } else {
      sizeClassMax = 6;
    }

    final fitMax = ((availableWidth + gridSpacing) / (minTileSize + gridSpacing))
        .floor()
        .clamp(1, 6);

    return math.min(math.min(preferredColumns, sizeClassMax), fitMax).clamp(1, 6);
  }

  /// Computes Requests hub / category grid column count: 2 columns on phone
  /// portrait (2x3 per screen), or user's preferred size on larger viewports.
  int computeRequestsColumns(double availableWidth) {
    if (isPhonePortrait) {
      return availableWidth >= (minTileSize * 2 + gridSpacing) ? 2 : 1;
    }
    final int maxCols = isPhoneLandscape
        ? 4
        : (viewportSize.width < 600 ? 3 : 4);
    final fitMax = ((availableWidth + gridSpacing) / (minTileSize + gridSpacing))
        .floor()
        .clamp(1, maxCols);
    return math.min(preferredColumns.clamp(2, maxCols), fitMax).clamp(1, maxCols);
  }

  /// Computes adaptable tile height. On mobile portrait with known [availableHeight],
  /// sizes each row so 3 rows fit cleanly in one screen (2 cols x 3 rows = 6 tiles).
  double computeTileHeight(
    double tileWidth, {
    double? availableHeight,
    bool isRequestsHub = false,
  }) {
    if (isPhonePortrait && availableHeight != null && availableHeight > 0) {
      final threeRowHeight = (availableHeight - 2 * gridSpacing) / 3;
      return threeRowHeight.clamp(minTileSize, 178.0);
    }
    if (isPhoneLandscape && availableHeight != null && availableHeight > 0) {
      final twoRowHeight = (availableHeight - gridSpacing) / 2;
      return twoRowHeight.clamp(minTileSize, 130.0);
    }
    final ratio = isRequestsHub ? 0.85 : 0.92;
    final scaleBoost = textScaleFactor > 1.2 ? 1.08 : 1.0;
    final candidate = tileWidth * ratio * scaleBoost;
    final ceiling = isTablet ? 196.0 : 150.0;
    return math.max(minTileSize, candidate.clamp(minTileSize, ceiling));
  }
}

/// Visual tokens for communicator categories and tiles supporting standard and
/// high-contrast modes using existing [AccessibleAacColors].
class TileColorTokens {
  const TileColorTokens({
    required this.background,
    required this.border,
    required this.selectedBorder,
    required this.textColor,
    required this.accentColor,
    required this.placeholderBorder,
  });

  final Color background;
  final Color border;
  final Color selectedBorder;
  final Color textColor;
  final Color accentColor;
  final Color placeholderBorder;
}

class CommunicatorPalette {
  const CommunicatorPalette._();

  static const int responsesColor = 0xFF1565C0;
  static const int requestsColor = 0xFF6A1B9A;
  static const int feelingsColor = 0xFFF9A825;
  static const int peopleColor = 0xFFC2185B;
  static const int placesColor = 0xFFE65100;
  static const int thingsColor = 0xFF00838F;
  static const int actionsColor = 0xFF2E7D32;
  static const int neutralColor = 0xFF455A64;

  static Color accessibleAccentFor(int rawColorValue) {
    final base = Color(rawColorValue);
    final argb = base.toARGB32();
    if (argb == feelingsColor) {
      // Darken yellow slightly for clear border/dot contrast on light cards.
      return const Color(0xFFB26A00);
    }
    if (argb == placesColor) {
      return AccessibleAacColors.coreOrange;
    }
    return AccessibleAacColors.ensureAccessible(base);
  }

  static TileColorTokens forCategoryColor(
    int colorValue, {
    required bool highContrast,
  }) {
    final base = Color(colorValue);
    final accent = accessibleAccentFor(colorValue);

    if (highContrast) {
      return TileColorTokens(
        background: const Color(0xFF121212),
        border: accent,
        selectedBorder: Colors.white,
        textColor: Colors.white,
        accentColor: Colors.white,
        placeholderBorder: Colors.white70,
      );
    }

    return TileColorTokens(
      background: Color.lerp(Colors.white, base, 0.14) ?? const Color(0xFFF3F6FA),
      border: base.withValues(alpha: 0.36),
      selectedBorder: accent,
      textColor: const Color(0xFF1A1F2C),
      accentColor: accent,
      placeholderBorder: accent.withValues(alpha: 0.65),
    );
  }

  static Color scaffoldBackground({required bool highContrast}) =>
      highContrast ? Colors.black : const Color(0xFFF6F8FB);

  static Color surfaceBackground({required bool highContrast}) =>
      highContrast ? const Color(0xFF141414) : Colors.white;

  static Color primaryText({required bool highContrast}) =>
      highContrast ? Colors.white : const Color(0xFF1A1F2C);

  static Color mutedText({required bool highContrast}) =>
      highContrast ? Colors.white70 : const Color(0xFF64748B);

  static Color yesButtonColor() => const Color(0xFF059669);
  static Color noButtonColor() => const Color(0xFFE11D48);
  static Color helpButtonColor() => const Color(0xFFEA580C);
}
