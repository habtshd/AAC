import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Calculates the relative luminance of a color according to WCAG 2.1.
double relativeLuminance(Color color) {
  double channel(double c) =>
      c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

  // Normalize channel values to [0.0, 1.0]
  final r = channel(color.r);
  final g = channel(color.g);
  final b = channel(color.b);

  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

/// Computes the contrast ratio between two colors according to the WCAG 2.1 formula.
///
/// Returns a ratio from 1.0 (no contrast) to 21.0 (maximum contrast).
/// The function is symmetric: contrastRatio(a, b) == contrastRatio(b, a).
double contrastRatio(Color a, Color b) {
  final l1 = relativeLuminance(a);
  final l2 = relativeLuminance(b);
  final lighter = math.max(l1, l2);
  final darker = math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}
