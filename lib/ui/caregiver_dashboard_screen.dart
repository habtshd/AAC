import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import 'caregiver_ui.dart';
import 'category_management_screen.dart';
import 'clinic_auth.dart';
import 'communicator_responsive.dart';
import 'item_management_screen.dart';

/// Caregiver management hub. Two tools:
///  * Words & Items: add/edit/hide items and set their pictures, sounds and
///    Amharic text in one editor.
///  * Categories & Folders: create, order, hide and organize.
/// Plus a safe way back to Child Mode.
class CaregiverDashboardScreen extends ConsumerWidget {
  const CaregiverDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final hc = settings.highContrast;
    final bg = CommunicatorPalette.scaffoldBackground(highContrast: hc);
    final surface = CommunicatorPalette.surfaceBackground(highContrast: hc);
    final textColor = CommunicatorPalette.primaryText(highContrast: hc);
    final muted = CommunicatorPalette.mutedText(highContrast: hc);
    final scheme = Theme.of(context).colorScheme;

    final tools = <({
      Key key,
      String title,
      String subtitle,
      IconData icon,
      Color accent,
      List<(IconData, String)> features,
      VoidCallback onTap,
    })>[
      (
        key: const Key('caregiver_card_items'),
        title: 'Words & Items',
        subtitle: 'Everything about the words your child uses, in one place.',
        icon: Icons.dashboard_customize_outlined,
        accent: const Color(CommunicatorPalette.responsesColor),
        features: const [
          (Icons.add_circle_outline, 'Add & edit'),
          (Icons.image_outlined, 'Pictures'),
          (Icons.graphic_eq_rounded, 'Sounds'),
          (Icons.translate_rounded, 'Amharic text'),
          (Icons.visibility_off_outlined, 'Hide / delete'),
        ],
        onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const ItemManagementScreen(),
              ),
            ),
      ),
      (
        key: const Key('caregiver_card_categories'),
        title: 'Categories & Folders',
        subtitle: 'Decide where words appear and keep them organized.',
        icon: Icons.category_outlined,
        accent: const Color(CommunicatorPalette.requestsColor),
        features: const [
          (Icons.add_circle_outline, 'Create'),
          (Icons.swap_vert_rounded, 'Reorder'),
          (Icons.visibility_outlined, 'Show / hide'),
          (Icons.folder_open_outlined, 'Folders'),
        ],
        onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const CategoryManagementScreen(
                  initialTab: 'categories',
                ),
              ),
            ),
      ),
    ];

    return OrgAccessGate(
        child: Scaffold(
      key: const Key('caregiver_dashboard_screen'),
      backgroundColor: bg,
      appBar: cgAppBar(title: 'Caregiver Dashboard', textColor: textColor),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
            children: [
              // Hero header.
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(28),
                  gradient: LinearGradient(
                    colors: [scheme.primary, scheme.tertiary],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: const Icon(Icons.tune_rounded,
                          color: Colors.white, size: 28),
                    ),
                    const SizedBox(width: 16),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Caregiver tools',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'Manage the words, pictures and sounds your child uses.',
                            style: TextStyle(color: Colors.white70),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              for (final tool in tools) ...[
                Material(
                  color: Colors.transparent,
                  child: Ink(
                    decoration: cgCardDecoration(surface: surface, hc: hc),
                    child: InkWell(
                      key: tool.key,
                      borderRadius: BorderRadius.circular(22),
                      onTap: tool.onTap,
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                cgBadge(
                                  color: tool.accent,
                                  icon: tool.icon,
                                  size: 58,
                                  radius: 18,
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        tool.title,
                                        style: TextStyle(
                                          fontFamily: 'Menbere',
                                          fontSize: 19,
                                          fontWeight: FontWeight.w800,
                                          color: textColor,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        tool.subtitle,
                                        style: TextStyle(
                                          fontFamily: 'Menbere',
                                          fontSize: 13,
                                          color: muted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Icon(Icons.chevron_right_rounded, color: muted),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final f in tool.features)
                                  cgPill(f.$2, tool.accent, icon: f.$1),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
              ],
              const SizedBox(height: 4),
              // Exit action.
              SizedBox(
                height: 64,
                child: FilledButton.icon(
                  key: const Key('caregiver_card_preview_child'),
                  onPressed: () async {
                    await ref
                        .read(settingsProvider.notifier)
                        .setEditMode(false);
                    if (context.mounted) {
                      Navigator.of(context).popUntil((route) => route.isFirst);
                    }
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF059669),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(22),
                    ),
                  ),
                  icon: const Icon(Icons.child_care_outlined),
                  label: const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'Preview Child Mode',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w800),
                      ),
                      Text(
                        'Exit Caregiver Mode and return to the child board',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 11.5, fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ));
  }
}
