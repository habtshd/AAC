import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ethiopian_aac/ui/contrast.dart';

void main() {
  test('contrastRatio WCAG edge cases and symmetry', () {
    const black = Color(0xFF000000);
    const white = Color(0xFFFFFFFF);

    // Black on white is 21:1
    expect(contrastRatio(black, white), closeTo(21.0, 0.05));

    // White on white is 1:1
    expect(contrastRatio(white, white), closeTo(1.0, 0.05));

    // Symmetric when colors are swapped
    expect(contrastRatio(white, black), equals(contrastRatio(black, white)));

    const testColor = Color(0xFF1E88E5);
    expect(contrastRatio(testColor, white),
        equals(contrastRatio(white, testColor)));
  });

  test('compute category colors contrast against white text', () {
    const white = Color(0xFFFFFFFF);
    final colors = {
      'Core (#EF6C00)': const Color(0xFFEF6C00),
      'Core candidate C44A00': const Color(0xFFC44A00),
      'Core candidate BF360C': const Color(0xFFBF360C),
      'Core candidate B7410E': const Color(0xFFB7410E),
      'Needs (#1E88E5)': const Color(0xFF1E88E5),
      'Needs candidate 1565C0': const Color(0xFF1565C0),
      'Feelings (#D81B60)': const Color(0xFFD81B60),
      'Eat (#43A047)': const Color(0xFF43A047),
      'Eat candidate 2E7D32': const Color(0xFF2E7D32),
      'Eat candidate 1B5E20': const Color(0xFF1B5E20),
      'People (#8E24AA)': const Color(0xFF8E24AA),
      'Places (#00897B)': const Color(0xFF00897B),
      'Places candidate 00695C': const Color(0xFF00695C),
    };

    for (final entry in colors.entries) {
      final ratio = contrastRatio(white, entry.value);
      // ignore: avoid_print
      print('CONTRAST: ${entry.key} = ${ratio.toStringAsFixed(2)}:1');
    }
  });

  test('AccessibleAacColors meet WCAG AA standards (>= 4.5:1 normal text, >= 3:1 large text)', () {
    const white = Color(0xFFFFFFFF);

    // Core Orange: Preserved identity while surpassing 4.5:1
    final coreRatio = contrastRatio(white, AccessibleAacColors.coreOrange);
    expect(coreRatio, greaterThanOrEqualTo(4.5), reason: 'Core Orange must meet WCAG AA normal text');
    expect(meetsWcagAA(white, AccessibleAacColors.coreOrange), isTrue);
    expect(meetsWcagAA(white, AccessibleAacColors.coreOrange, isLargeText: true), isTrue);

    // Eat Green: Preserved identity while surpassing 4.5:1
    final eatRatio = contrastRatio(white, AccessibleAacColors.eatGreen);
    expect(eatRatio, greaterThanOrEqualTo(4.5), reason: 'Eat Green must meet WCAG AA normal text');
    expect(meetsWcagAA(white, AccessibleAacColors.eatGreen), isTrue);
    expect(meetsWcagAA(white, AccessibleAacColors.eatGreen, isLargeText: true), isTrue);

    // Dynamic remap of legacy values
    expect(AccessibleAacColors.ensureAccessible(const Color(0xFFEF6C00)), equals(AccessibleAacColors.coreOrange));
    expect(AccessibleAacColors.ensureAccessible(const Color(0xFF43A047)), equals(AccessibleAacColors.eatGreen));

    // Accessible text color selector
    expect(accessibleTextColor(AccessibleAacColors.coreOrange), equals(Colors.white));
    expect(accessibleTextColor(AccessibleAacColors.eatGreen), equals(Colors.white));
    expect(accessibleTextColor(const Color(0xFFFFFFFF)), equals(const Color(0xFF1F1F1F)));
  });
}

