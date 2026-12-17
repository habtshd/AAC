import 'package:flutter/material.dart';

import 'admin_widgets.dart';

/// Page title block shared by every portal page.
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
  });

  final String title;
  final String? subtitle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
            style: const TextStyle(
                fontSize: 26,
                height: 1.15,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
                color: AdminColors.ink)),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          Text(subtitle!,
              style: const TextStyle(fontSize: 14, color: AdminColors.muted)),
        ],
      ],
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: LayoutBuilder(builder: (context, c) {
        if (actions.isEmpty) return text;
        if (c.maxWidth < 620) {
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            text,
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: actions),
          ]);
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(child: text),
            const SizedBox(width: 16),
            Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: actions),
          ],
        );
      }),
    );
  }
}

/// Small uppercase label that introduces a group of cards.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 10),
        child: Text(text.toUpperCase(),
            style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.9,
                color: AdminColors.muted)),
      );
}

class SegmentItem {
  const SegmentItem(this.id, this.label, {this.count, this.icon});
  final String id;
  final String label;
  final int? count;
  final IconData? icon;
}

/// Pill-shaped segmented control (used for tabs and date ranges).
class SegmentTabs extends StatelessWidget {
  const SegmentTabs({
    super.key,
    required this.items,
    required this.selected,
    required this.onSelected,
  });

  final List<SegmentItem> items;
  final String? selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: const Color(0xFFE9EDF2),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final i in items)
              _Segment(
                item: i,
                active: i.id == selected,
                onTap: () => onSelected(i.id),
              ),
          ],
        ),
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({required this.item, required this.active, required this.onTap});
  final SegmentItem item;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: active,
      label: item.label,
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: active ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            boxShadow: active
                ? const [
                    BoxShadow(
                        color: Color(0x14101828), blurRadius: 4, offset: Offset(0, 1))
                  ]
                : null,
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (item.icon != null) ...[
              Icon(item.icon, size: 16, color: active ? AdminColors.brand : AdminColors.muted),
              const SizedBox(width: 6),
            ],
            Text(item.label,
                style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                    color: active ? AdminColors.ink : AdminColors.muted)),
            if (item.count != null) ...[
              const SizedBox(width: 7),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                decoration: BoxDecoration(
                  color: active
                      ? AdminColors.brand.withValues(alpha: 0.12)
                      : const Color(0xFFD9DEE5),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text('${item.count}',
                    style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: active ? AdminColors.brand : AdminColors.muted)),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}

/// A compact dropdown-style filter ("Status: Any").
class FilterMenu<T> extends StatelessWidget {
  const FilterMenu({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.defaultValue,
    this.icon,
  });

  final String label;
  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;
  final T? defaultValue;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final active = defaultValue != null && value != defaultValue;
    return PopupMenuButton<T>(
      tooltip: label,
      position: PopupMenuPosition.under,
      initialValue: value,
      onSelected: onChanged,
      itemBuilder: (_) => [
        for (final e in options.entries)
          PopupMenuItem<T>(value: e.key, child: Text(e.value)),
      ],
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: active ? AdminColors.brand.withValues(alpha: 0.08) : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
              color: active ? AdminColors.brand.withValues(alpha: 0.5) : AdminColors.line),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[
            Icon(icon, size: 17, color: active ? AdminColors.brand : AdminColors.muted),
            const SizedBox(width: 7),
          ],
          Text('$label: ',
              style: const TextStyle(fontSize: 13.5, color: AdminColors.muted)),
          Text(options[value] ?? '',
              style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: active ? AdminColors.brand : AdminColors.ink)),
          const SizedBox(width: 4),
          const Icon(Icons.expand_more, size: 18, color: AdminColors.muted),
        ]),
      ),
    );
  }
}

/// Outlined button that matches [FilterMenu] (date pickers, clear, etc.).
class ToolbarButton extends StatelessWidget {
  const ToolbarButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.active = false,
  });

  final String label;
  final VoidCallback onPressed;
  final IconData? icon;
  final bool active;

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onPressed,
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: active ? AdminColors.brand.withValues(alpha: 0.08) : Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
                color: active ? AdminColors.brand.withValues(alpha: 0.5) : AdminColors.line),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[
              Icon(icon, size: 17, color: active ? AdminColors.brand : AdminColors.muted),
              const SizedBox(width: 7),
            ],
            Text(label,
                style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: active ? AdminColors.brand : AdminColors.ink)),
          ]),
        ),
      );
}

/// Round icon button for toolbars.
class SquareIconButton extends StatelessWidget {
  const SquareIconButton({super.key, required this.icon, required this.tooltip, required this.onPressed});
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onPressed,
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AdminColors.line),
            ),
            child: Icon(icon, size: 19, color: AdminColors.muted),
          ),
        ),
      );
}

/// Soft coloured banner for things that need the owner's attention.
class AttentionBanner extends StatelessWidget {
  const AttentionBanner({
    super.key,
    required this.message,
    required this.actionLabel,
    required this.onAction,
    this.color = AdminColors.warn,
    this.icon = Icons.hourglass_top,
    this.bannerKey,
  });

  final String message;
  final String actionLabel;
  final VoidCallback onAction;
  final Color color;
  final IconData icon;
  final Key? bannerKey;

  @override
  Widget build(BuildContext context) => Container(
        key: bannerKey,
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Row(children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
              child: Text(message,
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5))),
          TextButton(onPressed: onAction, child: Text(actionLabel)),
        ]),
      );
}
