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
      'Needs (#1E88E5)': const Color(0xFF1E88E5),
      'Feelings (#D81B60)': const Color(0xFFD81B60),
      'Eat (#43A047)': const Color(0xFF43A047),
      'People (#8E24AA)': const Color(0xFF8E24AA),
      'Places (#00897B)': const Color(0xFF00897B),
    };

    for (final entry in colors.entries) {
      final ratio = contrastRatio(white, entry.value);
      // ignore: avoid_print
      print('CONTRAST: ${entry.key} = ${ratio.toStringAsFixed(2)}:1');
    }
  });
}

