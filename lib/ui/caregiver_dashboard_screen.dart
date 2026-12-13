import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import 'category_management_screen.dart';
import 'communicator_responsive.dart';
import 'item_management_screen.dart';

/// Caregiver management hub providing organized offline CRUD access for
/// categories, communication items, existing images/audio, Amharic text,
/// folders, and safe return to Child Mode.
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
    final border = hc ? Colors.white54 : const Color(0xFFE2E8F0);

    final cards = <({
      Key key,
      String title,
      String subtitle,
      Color accent,
      VoidCallback onTap,
    })>[
      (
        key: const Key('caregiver_card_categories'),
        title: '1. Manage Categories',
        subtitle: 'Create, reorder, hide, or remove intention categories',
        accent: const Color(CommunicatorPalette.requestsColor),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const CategoryManagementScreen(
              initialTab: 'categories',
            ),
          ),
        ),
      ),
      (
        key: const Key('caregiver_card_items'),
        title: '2. Manage Communication Items',
        subtitle: 'Add, edit, assign categories, or safely delete items',
        accent: const Color(CommunicatorPalette.responsesColor),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const ItemManagementScreen(),
          ),
        ),
      ),
      (
        key: const Key('caregiver_card_images'),
        title: '3. Manage Images',
        subtitle: 'Preview and assign existing bundled AAC symbols',
        accent: const Color(CommunicatorPalette.thingsColor),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const ItemManagementScreen(initialFocus: 'image'),
          ),
        ),
      ),
      (
        key: const Key('caregiver_card_audio'),
        title: '4. Manage Audio',
        subtitle: 'Preview and assign existing bundled Amharic recordings',
        accent: const Color(CommunicatorPalette.actionsColor),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const ItemManagementScreen(initialFocus: 'audio'),
          ),
        ),
      ),
      (
        key: const Key('caregiver_card_amharic_text'),
        title: '5. Edit Amharic Text',
        subtitle: 'Edit item labels and contextual Amharic expressions',
        accent: const Color(CommunicatorPalette.placesColor),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) =>
                const ItemManagementScreen(initialFocus: 'amharic_text'),
          ),
        ),
      ),
      (
        key: const Key('caregiver_card_organization'),
        title: '6. Content Organization',
        subtitle: 'Create folders and organize reusable items',
        accent: const Color(CommunicatorPalette.peopleColor),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const CategoryManagementScreen(
              initialTab: 'folders',
            ),
          ),
        ),
      ),
      (
        key: const Key('caregiver_card_preview_child'),
        title: '7. Preview Child Mode',
        subtitle: 'Exit Caregiver Mode and return to Child communication board',
        accent: const Color(0xFF059669),
        onTap: () async {
          await ref.read(settingsProvider.notifier).setEditMode(false);
          if (context.mounted) {
            Navigator.of(context).popUntil((route) => route.isFirst);
          }
        },
      ),
    ];

    return Scaffold(
      key: const Key('caregiver_dashboard_screen'),
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: surface,
        foregroundColor: textColor,
        title: const Text(
          'Caregiver Dashboard',
          style: TextStyle(fontFamily: 'Menbere', fontWeight: FontWeight.w700),
        ),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final cols = constraints.maxWidth >= 720 ? 2 : 1;
          return GridView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: cards.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: cols,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              mainAxisExtent: 112,
            ),
            itemBuilder: (context, index) {
              final card = cards[index];
              return Material(
                color: surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(
                    color: hc ? Colors.white70 : border,
                    width: hc ? 2 : 1,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: card.key,
                  onTap: card.onTap,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Container(
                          width: 8,
                          height: double.infinity,
                          decoration: BoxDecoration(
                            color: card.accent,
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                card.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: 'Menbere',
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: textColor,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                card.subtitle,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: 'Menbere',
                                  fontSize: 12.5,
                                  color: muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
