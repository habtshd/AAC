import 'package:flutter/material.dart';

import 'admin_widgets.dart';

/// One entry of a portal sidebar.
class PortalSection {
  const PortalSection(this.id, this.label, this.icon);
  final String id;
  final String label;
  final IconData icon;
}

/// Shared layout of the Clinical Admin portal and the caregiver portals:
/// a sidebar on wide screens, an icon rail on medium ones and a drawer on
/// phones, with the page content on the right.
class PortalShell extends StatefulWidget {
  const PortalShell({
    super.key,
    required this.sections,
    required this.current,
    required this.onSelect,
    required this.content,
    required this.brandTitle,
    required this.brandSubtitle,
    required this.brandIcon,
    required this.footerLabel,
    required this.footerIcon,
    required this.onFooter,
    this.keyPrefix = 'portal',
    this.appBarActions = const [],
    this.loading = false,
    this.error,
    this.onRetry,
    this.maxContentWidth = 1200,
  });

  final List<PortalSection> sections;
  final String current;
  final ValueChanged<String> onSelect;
  final Widget content;
  final String brandTitle;
  final String brandSubtitle;
  final IconData brandIcon;
  final String footerLabel;
  final IconData footerIcon;
  final VoidCallback onFooter;
  final String keyPrefix;
  final List<Widget> appBarActions;
  final bool loading;
  final String? error;
  final VoidCallback? onRetry;
  final double maxContentWidth;

  @override
  State<PortalShell> createState() => _PortalShellState();
}

class _PortalShellState extends State<PortalShell> {
  final _scaffold = GlobalKey<ScaffoldState>();

  void _select(String id) {
    if (_scaffold.currentState?.isDrawerOpen ?? false) Navigator.of(context).pop();
    widget.onSelect(id);
  }

  Widget _navItem(PortalSection s, bool compact) {
    final active = widget.current == s.id;
    final fg = active ? AdminColors.brand : AdminColors.muted;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.5),
      child: Tooltip(
        message: compact ? s.label : '',
        child: Material(
          color: active ? AdminColors.brand.withValues(alpha: 0.09) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            key: Key('${widget.keyPrefix}_nav_${s.id}'),
            borderRadius: BorderRadius.circular(10),
            onTap: () => _select(s.id),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: compact ? 0 : 12, vertical: 11),
              child: compact
                  ? Center(child: Icon(s.icon, size: 22, color: fg))
                  : Row(children: [
                      Icon(s.icon, size: 20, color: fg),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(s.label,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 14,
                                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                                color: active ? AdminColors.brand : AdminColors.ink)),
                      ),
                    ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _nav({required bool compact}) {
    final logo = Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF14B8A6), AdminColors.brand],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(widget.brandIcon, color: Colors.white, size: 19),
    );
    return Column(
      children: [
        if (compact)
          Padding(padding: const EdgeInsets.fromLTRB(0, 14, 0, 10), child: Center(child: logo))
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Row(children: [
              logo,
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.brandTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w800, letterSpacing: -0.2)),
                    Text(widget.brandSubtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, color: AdminColors.muted)),
                  ],
                ),
              ),
            ]),
          ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            children: [for (final s in widget.sections) _navItem(s, compact)],
          ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.all(10),
          child: Tooltip(
            message: compact ? widget.footerLabel : '',
            child: InkWell(
              key: Key('${widget.keyPrefix}_footer'),
              borderRadius: BorderRadius.circular(10),
              onTap: widget.onFooter,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: compact ? 0 : 12, vertical: 10),
                child: compact
                    ? Center(child: Icon(widget.footerIcon, size: 20, color: AdminColors.muted))
                    : Row(children: [
                        Icon(widget.footerIcon, size: 19, color: AdminColors.muted),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(widget.footerLabel,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                  color: AdminColors.muted)),
                        ),
                      ]),
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).copyWith(
      colorScheme: ColorScheme.fromSeed(seedColor: AdminColors.brand),
      scaffoldBackgroundColor: AdminColors.surface,
      cardColor: Colors.white,
      dividerColor: AdminColors.line,
      visualDensity: VisualDensity.compact,
      dialogTheme: DialogThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
    );
    return Theme(
      data: theme,
      child: LayoutBuilder(builder: (context, box) {
        final mode = box.maxWidth >= 1000 ? 2 : box.maxWidth >= 700 ? 1 : 0; // full, rail, drawer
        final current = widget.sections.firstWhere((s) => s.id == widget.current,
            orElse: () => widget.sections.first);
        return Scaffold(
          key: _scaffold,
          drawer: mode == 0 ? Drawer(child: SafeArea(child: _nav(compact: false))) : null,
          appBar: AppBar(
            toolbarHeight: 64,
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            shape: const Border(bottom: BorderSide(color: AdminColors.line)),
            automaticallyImplyLeading: mode == 0,
            titleSpacing: mode == 0 ? 0 : 24,
            title: Text(current.label,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontWeight: FontWeight.w700, fontSize: 16, letterSpacing: -0.2)),
            actions: [...widget.appBarActions, SizedBox(width: mode == 0 ? 4 : 20)],
          ),
          body: Row(
            children: [
              if (mode >= 1)
                Container(
                  width: mode == 2 ? 270 : 68,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(right: BorderSide(color: AdminColors.line)),
                  ),
                  child: _nav(compact: mode == 1),
                ),
              Expanded(
                child: widget.loading
                    ? const Center(child: CircularProgressIndicator())
                    : widget.error != null
                        ? ErrorState(widget.error!, onRetry: widget.onRetry ?? () {})
                        : Padding(
                            padding: EdgeInsets.fromLTRB(mode == 0 ? 14 : 28,
                                mode == 0 ? 16 : 28, mode == 0 ? 14 : 28, 0),
                            child: Align(
                              alignment: Alignment.topCenter,
                              child: ConstrainedBox(
                                constraints: BoxConstraints(maxWidth: widget.maxContentWidth),
                                child: widget.content,
                              ),
                            ),
                          ),
              ),
            ],
          ),
        );
      }),
    );
  }
}
