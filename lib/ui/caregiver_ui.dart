import 'package:flutter/material.dart';

/// Shared modern styling for the caregiver pages (dashboard, categories,
/// items, pickers, dialogs). Keeps the look consistent and high-contrast
/// aware without repeating the same decorations everywhere.

/// Rounded white card with a soft shadow (or a bold outline in high contrast).
BoxDecoration cgCardDecoration({
  required Color surface,
  required bool hc,
  Color? outline,
  double radius = 22,
}) =>
    BoxDecoration(
      color: surface,
      borderRadius: BorderRadius.circular(radius),
      border: hc ? Border.all(color: outline ?? Colors.white70, width: 1.5) : null,
      boxShadow: hc
          ? null
          : [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 22,
                offset: const Offset(0, 8),
              ),
            ],
    );

/// A tinted rounded square holding an icon (or any child).
Widget cgBadge({
  required Color color,
  IconData? icon,
  Widget? child,
  double size = 48,
  double radius = 16,
}) =>
    Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: child ?? Icon(icon, color: color, size: size * 0.5),
    );

/// Small rounded status pill ("12 items", "Hidden"...).
Widget cgPill(String text, Color color, {IconData? icon}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            text,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w700,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );

/// Filled, rounded input decoration with a leading icon.
InputDecoration cgInput({
  String? label,
  String? hint,
  IconData? icon,
  bool hc = false,
  Color? hintColor,
  Widget? suffix,
}) =>
    InputDecoration(
      labelText: label,
      hintText: hint,
      hintStyle: hintColor == null ? null : TextStyle(color: hintColor),
      prefixIcon: icon == null ? null : Icon(icon, size: 20),
      suffixIcon: suffix,
      filled: true,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: hc ? const BorderSide() : BorderSide.none,
      ),
    );

/// Centered empty-state message with a big soft icon.
Widget cgEmptyState({
  required IconData icon,
  required String message,
  required Color color,
}) =>
    Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 52, color: color.withValues(alpha: 0.5)),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: 'Menbere', color: color),
            ),
          ],
        ),
      ),
    );

/// Soft red notice used for load/validation errors.
Widget cgErrorNotice(String text) => Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.red.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: Colors.red),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: Colors.red,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );

/// Modern rounded dialog; same arguments as [AlertDialog] for the cases the
/// caregiver pages use.
AlertDialog cgAlertDialog({
  Key? key,
  Color? backgroundColor,
  Widget? title,
  Widget? content,
  List<Widget>? actions,
}) =>
    AlertDialog(
      key: key,
      backgroundColor: backgroundColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      titlePadding: const EdgeInsets.fromLTRB(24, 22, 24, 8),
      contentPadding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
      actionsPadding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      title: title,
      content: content,
      actions: actions,
    );

/// A segmented, pill-shaped container for a row of [ChoiceChip]s.
Widget cgChipBar({required Color surface, required List<Widget> children}) =>
    Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: children,
    );

/// Rounded chip shape used with [ChoiceChip]/[FilterChip].
final OutlinedBorder cgChipShape =
    RoundedRectangleBorder(borderRadius: BorderRadius.circular(20));

/// Standard transparent app bar with a bold title.
AppBar cgAppBar({
  required String title,
  required Color textColor,
  List<Widget>? actions,
}) =>
    AppBar(
      backgroundColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      foregroundColor: textColor,
      centerTitle: false,
      title: Text(
        title,
        style: const TextStyle(fontFamily: 'Menbere', fontWeight: FontWeight.w800),
      ),
      actions: actions,
    );
