import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:record/record.dart';

import '../data/models.dart';
import '../providers.dart';
import '../services/media_store.dart';
import '../services/update_service.dart';
import 'about_developer_page.dart';
import 'dedicated_mode_dialogs.dart';
import 'pro_subscription_page.dart';
import 'update_dialog.dart';

void showSettingsSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => const SettingsSheetContent(),
  );
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({
    required this.highContrast,
    required this.children,
    this.title,
  });

  final bool highContrast;
  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final surface = highContrast ? const Color(0xFF1A1A1A) : Colors.white;
    final border = highContrast ? Colors.white24 : const Color(0xFFE2E8F0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null) ...[
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              title!,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: highContrast ? Colors.white70 : const Color(0xFF475569),
                letterSpacing: 0.2,
              ),
            ),
          ),
        ],
        Material(
          color: surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: children,
            ),
          ),
        ),
      ],
    );
  }
}

class SettingsSheetContent extends ConsumerWidget {
  const SettingsSheetContent({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final currentPin = ref.watch(editPinProvider);
    final repo = ref.read(repositoryProvider);
    final editMode = ref.watch(editModeProvider);
    final trialState = ref.watch(trialStateProvider);
    final sub = ref.watch(subscriptionProvider);

    final screenWidth = MediaQuery.of(context).size.width;
    final gridWidth = screenWidth >= 600 ? screenWidth - 168 : screenWidth;
    final maxCols = ((gridWidth - 12) ~/ 100).clamp(2, 6);
    final hc = s.highContrast;
    final dividerColor = hc ? Colors.white24 : const Color(0xFFE2E8F0);

    return SafeArea(
      child: Container(
        color: hc ? Colors.black : const Color(0xFFF8FAFC),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'ቅንብሮች • Settings',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                              height: 1.3,
                            ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      tooltip: 'Close',
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // PRO Subscription Card
                Card(
                  key: const Key('sheet_pro_card'),
                  margin: const EdgeInsets.only(bottom: 12),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                  color: sub.isPro
                      ? const Color(0xFFE8F5E9)
                      : const Color(0xFFF3E5F5),
                  child: ListTile(
                    leading: Icon(
                      Icons.workspace_premium_rounded,
                      color: sub.isPro
                          ? const Color(0xFF2E7D32)
                          : const Color(0xFF7B1FA2),
                      size: 28,
                    ),
                    title: Text(
                      sub.isTrial
                          ? 'PRO Free Trial (${sub.daysRemaining} days left)'
                          : sub.isPro
                              ? 'Ethio AAC PRO (${sub.daysRemaining} days left)'
                              : sub.isExpired
                                  ? 'PRO Subscription Expired'
                                  : 'Upgrade to Ethio AAC PRO',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(
                      sub.isPro
                          ? 'Afaan Oromoo, Tigrigna & custom tools unlocked.'
                          : sub.hasUsedTrial
                              ? 'Unlock Afaan Oromoo, Tigrigna & custom tools. Amharic & English stay Free.'
                              : 'Try 1-Month Free PRO Trial! Amharic & English stay Free forever.',
                    ),
                    trailing: FilledButton(
                      key: const Key('sheet_pro_button'),
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => const ProSubscriptionPage()),
                        );
                      },
                      child: Text(sub.isPro ? 'Manage' : 'Upgrade'),
                    ),
                  ),
                ),

                // 0. Language Switcher
                _SettingsCard(
                  highContrast: hc,
                  title: 'ቋንቋ • Language • Afaan • ቋንቋ',
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 6),
                          child: CircleAvatar(
                            backgroundColor: Color(0xFF0288D1),
                            foregroundColor: Colors.white,
                            radius: 18,
                            child: Icon(Icons.language, size: 20),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final opt in const [
                                (code: 'am', label: 'አማርኛ (Amharic)', isProOnly: false),
                                (code: 'en', label: 'English', isProOnly: false),
                                (code: 'om', label: 'Afaan Oromoo', isProOnly: true),
                                (code: 'ti', label: 'ትግርኛ (Tigrigna)', isProOnly: true),
                              ])
                                ChoiceChip(
                                  label: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        opt.label,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w600,
                                          color: s.resolvedLanguage == opt.code
                                              ? Colors.white
                                              : null,
                                        ),
                                      ),
                                      if (opt.isProOnly && !sub.isPro) ...[
                                        const SizedBox(width: 5),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 5, vertical: 1),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF7B1FA2),
                                            borderRadius:
                                                BorderRadius.circular(6),
                                          ),
                                          child: const Text(
                                            'PRO',
                                            style: TextStyle(
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.bold,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  selected: s.resolvedLanguage == opt.code,
                                  selectedColor: const Color(0xFF0288D1),
                                  checkmarkColor: Colors.white,
                                  onSelected: (_) {
                                    if (opt.isProOnly && !sub.isPro) {
                                      Navigator.of(context).push(
                                        MaterialPageRoute(
                                          builder: (_) => ProSubscriptionPage(
                                              requestedFeature: opt.label),
                                        ),
                                      );
                                      return;
                                    }
                                    notifier.setLanguage(opt.code);
                                  },
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // 1. Profile & Mode
                _SettingsCard(
                  highContrast: hc,
                  children: [
                    Builder(
                      builder: (context) {
                        final activePreset =
                            ProfilePreset.fromId(s.activeProfile);
                        return Row(
                          children: [
                            CircleAvatar(
                              backgroundColor: const Color(0xFF0288D1),
                              foregroundColor: Colors.white,
                              radius: 18,
                              child: Icon(
                                activePreset.type == ProfileType.child
                                    ? Icons.child_care
                                    : activePreset.type == ProfileType.adult
                                        ? Icons.person
                                        : activePreset.type ==
                                                ProfileType.olderAdult
                                            ? Icons.elderly
                                            : Icons.grid_view_rounded,
                                size: 19,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                activePreset.nameAm,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                            FilledButton.tonal(
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(64, 34),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 12),
                              ),
                              onPressed: () async {
                                if (currentPin != null &&
                                    currentPin.isNotEmpty) {
                                  final entered = await showPinDialog(
                                    context,
                                    title:
                                        'Enter Caregiver PIN to change profile',
                                  );
                                  if (entered != currentPin) {
                                    if (context.mounted && entered != null) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        const SnackBar(
                                            content: Text(
                                                'Wrong PIN. Profile unchanged.')),
                                      );
                                    }
                                    return;
                                  }
                                }
                                if (!context.mounted) return;
                                showDialog<void>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    title: const Text('Select Profile'),
                                    content: SingleChildScrollView(
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: ProfilePreset.allPresets
                                            .map((preset) {
                                          final isSel =
                                              preset.id == s.activeProfile;
                                          return ListTile(
                                            leading: Icon(
                                              preset.type == ProfileType.child
                                                  ? Icons.child_care
                                                  : preset.type ==
                                                          ProfileType.adult
                                                      ? Icons.person
                                                      : preset.type ==
                                                              ProfileType
                                                                  .olderAdult
                                                          ? Icons.elderly
                                                          : Icons
                                                              .grid_view_rounded,
                                              color: isSel
                                                  ? const Color(0xFF1E88E5)
                                                  : null,
                                            ),
                                            title: Text(
                                              preset.nameAm,
                                              style: TextStyle(
                                                fontWeight: isSel
                                                    ? FontWeight.bold
                                                    : FontWeight.normal,
                                              ),
                                            ),
                                            subtitle:
                                                Text(preset.descriptionAm),
                                            trailing: isSel
                                                ? const Icon(Icons.check,
                                                    color: Color(0xFF1E88E5))
                                                : null,
                                            onTap: () {
                                              notifier
                                                  .setActiveProfile(preset.id);
                                              Navigator.pop(ctx);
                                            },
                                          );
                                        }).toList(),
                                      ),
                                    ),
                                  ),
                                );
                              },
                              child: const Text('Switch'),
                            ),
                          ],
                        );
                      },
                    ),
                    Divider(height: 18, color: dividerColor),
                    SwitchListTile(
                      dense: true,
                      visualDensity: VisualDensity.compact,
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Edit Mode (ማስተካከያ)',
                        style: TextStyle(
                            fontWeight: FontWeight.w600, fontSize: 14.5),
                      ),
                      value: editMode,
                      onChanged: (v) async {
                        if (v && currentPin != null && currentPin.isNotEmpty) {
                          final entered = await showPinDialog(
                            context,
                            title: 'Enter Caregiver PIN',
                          );
                          if (entered == currentPin) {
                            ref.read(editModeProvider.notifier).state = true;
                            notifier.setEditMode(true);
                          } else if (entered != null && context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content:
                                      Text('Wrong PIN. Board remains locked.')),
                            );
                          }
                        } else {
                          ref.read(editModeProvider.notifier).state = v;
                          notifier.setEditMode(v);
                        }
                      },
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<String>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment<String>(
                            value: 'basic',
                            icon: Icon(Icons.grid_view, size: 16),
                            label: Text('Basic'),
                          ),
                          ButtonSegment<String>(
                            value: 'advanced',
                            icon: Icon(Icons.view_module, size: 16),
                            label: Text('Advanced'),
                          ),
                        ],
                        selected: {s.layoutMode},
                        onSelectionChanged: (set) {
                          if (set.isNotEmpty) {
                            final v = set.first;
                            notifier.setLayoutMode(v);
                            notifier.setGridColumns(v == 'basic' ? 3 : 5);
                          }
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // 2. Display
                _SettingsCard(
                  highContrast: hc,
                  children: [
                    SwitchListTile(
                      dense: true,
                      visualDensity: VisualDensity.compact,
                      contentPadding: EdgeInsets.zero,
                      title: const Text('High Contrast',
                          style: TextStyle(
                              fontWeight: FontWeight.w600, fontSize: 14.5)),
                      value: s.highContrast,
                      onChanged: (v) => notifier.setHighContrast(v),
                    ),
                    SwitchListTile(
                      dense: true,
                      visualDensity: VisualDensity.compact,
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Keep Screen Awake',
                          style: TextStyle(
                              fontWeight: FontWeight.w600, fontSize: 14.5)),
                      value: s.keepScreenAwake,
                      onChanged: (v) => notifier.setKeepScreenAwake(v),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<int>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment<int>(value: 0, label: Text('Normal')),
                          ButtonSegment<int>(value: 1, label: Text('Large')),
                          ButtonSegment<int>(value: 2, label: Text('XL')),
                        ],
                        selected: {s.textSize},
                        onSelectionChanged: (set) {
                          if (set.isNotEmpty) notifier.setTextSize(set.first);
                        },
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<String>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment<String>(
                            value: 'auto',
                            icon: Icon(Icons.screen_rotation, size: 15),
                            label: Text('Auto'),
                          ),
                          ButtonSegment<String>(
                            value: 'portrait',
                            icon: Icon(Icons.stay_current_portrait, size: 15),
                            label: Text('Portrait'),
                          ),
                          ButtonSegment<String>(
                            value: 'landscape',
                            icon: Icon(Icons.stay_current_landscape, size: 15),
                            label: Text('Landscape'),
                          ),
                        ],
                        selected: {s.orientationPreference},
                        onSelectionChanged: (set) {
                          if (set.isNotEmpty) {
                            notifier.setOrientationPreference(set.first);
                          }
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // 3. Grid & Timing
                _SettingsCard(
                  highContrast: hc,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Columns: ${s.gridColumns}',
                            style: const TextStyle(
                                fontWeight: FontWeight.w600, fontSize: 14)),
                        if (s.gridColumns > maxCols)
                          Text('Max $maxCols',
                              style: const TextStyle(
                                  color: Colors.orange, fontSize: 12)),
                      ],
                    ),
                    Slider(
                      min: 2,
                      max: 7,
                      divisions: 5,
                      value: s.gridColumns.toDouble().clamp(2, 7),
                      label: '${s.gridColumns}',
                      onChanged: (v) => notifier.setGridColumns(v.round()),
                    ),
                    Text(
                      s.touchDelayMs == 0
                          ? 'Touch Delay: Off'
                          : 'Touch Delay: ${s.touchDelayMs} ms',
                      style: const TextStyle(
                          fontWeight: FontWeight.w600, fontSize: 14),
                    ),
                    Slider(
                      min: 0,
                      max: 1500,
                      divisions: 15,
                      value: s.touchDelayMs.toDouble(),
                      label: '${s.touchDelayMs} ms',
                      onChanged: (v) => notifier.setTouchDelay(v.round()),
                    ),
                    Text('Clip Gap: ${s.clipGapMs} ms',
                        style: const TextStyle(
                            fontWeight: FontWeight.w600, fontSize: 14)),
                    Slider(
                      min: 0,
                      max: 500,
                      divisions: 10,
                      value: s.clipGapMs.toDouble().clamp(0, 500),
                      label: '${s.clipGapMs} ms',
                      onChanged: (v) => notifier.setClipGap(v.round()),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // 4. Security, Backup & Tools
                _SettingsCard(
                  highContrast: hc,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.pin_outlined, size: 20),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text('Caregiver PIN',
                              style: TextStyle(
                                  fontWeight: FontWeight.w600, fontSize: 14.5)),
                        ),
                        if (currentPin == null || currentPin.isEmpty)
                          FilledButton.tonal(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(64, 34),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                            ),
                            onPressed: () async {
                              final pin = await showPinDialog(
                                context,
                                title: 'Set 4-digit PIN',
                                hint: 'Enter 4 digits',
                              );
                              if (pin != null && pin.length == 4) {
                                await repo.saveSetting('edit_pin', pin);
                                ref.read(editPinProvider.notifier).state = pin;
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                        content: Text('PIN set successfully')),
                                  );
                                }
                              }
                            },
                            child: const Text('Set'),
                          )
                        else
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              TextButton(
                                onPressed: () async {
                                  final oldPin = await showPinDialog(
                                    context,
                                    title: 'Enter current PIN',
                                  );
                                  if (oldPin != currentPin) {
                                    if (context.mounted && oldPin != null) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        const SnackBar(
                                            content:
                                                Text('Incorrect current PIN')),
                                      );
                                    }
                                    return;
                                  }
                                  if (!context.mounted) return;
                                  final newPin = await showPinDialog(
                                    context,
                                    title: 'Enter new 4-digit PIN',
                                  );
                                  if (newPin != null && newPin.length == 4) {
                                    await repo.saveSetting('edit_pin', newPin);
                                    ref.read(editPinProvider.notifier).state =
                                        newPin;
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        const SnackBar(
                                            content: Text(
                                                'PIN changed successfully')),
                                      );
                                    }
                                  }
                                },
                                child: const Text('Change'),
                              ),
                              TextButton(
                                onPressed: () async {
                                  final oldPin = await showPinDialog(
                                    context,
                                    title: 'Enter current PIN to remove',
                                  );
                                  if (oldPin == currentPin) {
                                    await repo.saveSetting('edit_pin', '');
                                    ref.read(editPinProvider.notifier).state =
                                        null;
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        const SnackBar(
                                            content: Text('PIN removed')),
                                      );
                                    }
                                  } else if (oldPin != null &&
                                      context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                          content:
                                              Text('Incorrect current PIN')),
                                    );
                                  }
                                },
                                child: const Text('Remove',
                                    style: TextStyle(color: Colors.red)),
                              ),
                            ],
                          ),
                      ],
                    ),
                    Divider(height: 12, color: dividerColor),
                    ExpansionTile(
                      dense: true,
                      visualDensity: VisualDensity.compact,
                      tilePadding: EdgeInsets.zero,
                      leading: const Icon(Icons.security,
                          color: Color(0xFFEF6C00), size: 20),
                      title: const Text(
                        'Backup & Kiosk',
                        style: TextStyle(
                            fontWeight: FontWeight.w600, fontSize: 14.5),
                      ),
                      children: [
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.backup_outlined,
                              color: Color(0xFF1E88E5), size: 20),
                          title: const Text('Export Backup'),
                          onTap: () => showBackupExportDialog(context, ref),
                        ),
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.settings_backup_restore,
                              color: Color(0xFF43A047), size: 20),
                          title: const Text('Import Backup'),
                          onTap: () => showBackupImportDialog(context, ref),
                        ),
                        ListTile(
                          key: const Key('open_dedicated_mode_settings'),
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.lock_person_rounded,
                              color: Color(0xFF1565C0), size: 20),
                          title: const Text(
                            'Dedicated Mode',
                            overflow: TextOverflow.ellipsis,
                          ),
                          onTap: () => showDedicatedModeSettingsDialog(context, ref),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // 5. Info & Developer
                _SettingsCard(
                  highContrast: hc,
                  children: [
                    const ExpansionTile(
                      dense: true,
                      visualDensity: VisualDensity.compact,
                      tilePadding: EdgeInsets.zero,
                      leading: Icon(Icons.help_outline,
                          color: Color(0xFF1E88E5), size: 20),
                      title: Text(
                        'How to use',
                        style: TextStyle(
                            fontWeight: FontWeight.w600, fontSize: 14.5),
                      ),
                      children: [
                        Padding(
                          padding: EdgeInsets.symmetric(vertical: 6),
                          child: Text(
                            '• Tap tiles to build a sentence.\n'
                            '• Tap Speak to hear it in Amharic.\n'
                            '• Long-press or tap "+" tiles for related forms.\n'
                            '• Enable Edit Mode to drag and organize tiles.',
                            style: TextStyle(fontSize: 13, height: 1.5),
                          ),
                        ),
                      ],
                    ),
                    Divider(height: 1, color: dividerColor),
                    const ExpansionTile(
                      dense: true,
                      visualDensity: VisualDensity.compact,
                      tilePadding: EdgeInsets.zero,
                      leading: Icon(Icons.info_outline,
                          color: Color(0xFF43A047), size: 20),
                      title: Text(
                        'About App',
                        style: TextStyle(
                            fontWeight: FontWeight.w600, fontSize: 14.5),
                      ),
                      children: [
                        Padding(
                          padding: EdgeInsets.symmetric(vertical: 6),
                          child: Text(
                            'Ethio AAC — Offline-first Ethiopian AAC app (v1.0.0).',
                            style: TextStyle(fontSize: 13, height: 1.4),
                          ),
                        ),
                      ],
                    ),
                    Divider(height: 1, color: dividerColor),
                    ListTile(
                      dense: true,
                      visualDensity: VisualDensity.compact,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.person_outline_rounded,
                          color: Color(0xFF0288D1), size: 20),
                      title: const Text(
                        'About Developer',
                        style: TextStyle(
                            fontWeight: FontWeight.w600, fontSize: 14.5),
                      ),
                      subtitle: const Text('Habtemariam Delelew',
                          style: TextStyle(fontSize: 12)),
                      trailing: const Icon(Icons.arrow_forward_ios, size: 14),
                      onTap: () {
                        Navigator.pop(context);
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const AboutDeveloperPage(),
                          ),
                        );
                      },
                    ),
                    Divider(height: 1, color: dividerColor),
                    ListTile(
                      dense: true,
                      visualDensity: VisualDensity.compact,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.audio_file_outlined, size: 20),
                      title: const Text('Audio Check',
                          style: TextStyle(
                              fontWeight: FontWeight.w600, fontSize: 14.5)),
                      trailing: const Icon(Icons.arrow_forward_ios, size: 14),
                      onTap: () => showAudioCheckDialog(context, ref),
                    ),
                    Divider(height: 1, color: dividerColor),
                    ListTile(
                      dense: true,
                      visualDensity: VisualDensity.compact,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.auto_fix_high, size: 20),
                      title: const Text('Setup Wizard',
                          style: TextStyle(
                              fontWeight: FontWeight.w600, fontSize: 14.5)),
                      trailing: const Icon(Icons.arrow_forward_ios, size: 14),
                      onTap: () {
                        Navigator.pop(context);
                        notifier.setOnboardingCompleted(false);
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Free Trial Status
                Container(
                  key: const Key('settings_trial_days_remaining'),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: trialState.isTrialExpired
                        ? const Color(0xFFFFF8E1)
                        : const Color(0xFFE3F2FD),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: trialState.isTrialExpired
                          ? const Color(0xFFFFB300)
                          : const Color(0xFF90CAF9),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        trialState.isTrialExpired
                            ? Icons.info_outline
                            : Icons.timer_outlined,
                        size: 18,
                        color: trialState.isTrialExpired
                            ? const Color(0xFFE65100)
                            : const Color(0xFF1565C0),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          trialState.isTrialExpired
                              ? 'Trial expired (0 days left)'
                              : 'Free trial: ${trialState.remainingDays} days left',
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                            color: Color(0xFF1E293B),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Reset All Settings and Data
                FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFFEE2E2),
                    foregroundColor: const Color(0xFFDC2626),
                    minimumSize: const Size(double.infinity, 44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(Icons.restore, size: 19),
                  label: const Text('Reset All Data',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                  onPressed: () => _confirmResetAll(context, ref),
                ),
                const SizedBox(height: 12),
              Center(
                child: Consumer(
                  builder: (context, ref, _) {
                    final versionAsync =
                        ref.watch(installedVersionNameProvider);
                    final versionText = versionAsync.valueOrNull ?? '1.0.0';
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'የአሁኑ ስሪት (Current version): $versionText',
                          key: const Key('settings_current_version_text'),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF475569),
                          ),
                        ),
                        const SizedBox(height: 6),
                        OutlinedButton.icon(
                          key: const Key('settings_check_update_button'),
                          icon: const Icon(Icons.system_update_outlined),
                          label:
                              const Text(UpdateMessagesAm.checkInSettingsLabel),
                          onPressed: () async {
                            final updateService =
                                ref.read(updateServiceProvider);
                            final result = await updateService.checkForUpdate(
                              isManual: true,
                            );
                            final currentVersion =
                                await updateService.getInstalledVersionName();
                            if (!context.mounted) return;
                            if (result.hasUpdate && result.updateInfo != null) {
                              await showAppUpdateDialog(
                                context,
                                result.updateInfo!,
                              );
                            } else if (result.status ==
                                UpdateCheckStatus.upToDate) {
                              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                                const SnackBar(
                                  content: Text(UpdateMessagesAm.upToDate),
                                ),
                              );
                              await showDialog<void>(
                                context: context,
                                builder: (ctx) => AlertDialog(
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  title: const Row(
                                    children: [
                                      Icon(
                                        Icons.check_circle_outline,
                                        color: Color(0xFF2E7D32),
                                      ),
                                      SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          UpdateMessagesAm.upToDate,
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 18,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  content: Text(
                                    'የመተግበሪያው የመጨረሻው ወቅታዊ ስሪት ($currentVersion) ላይ ነዎት።\n(Your app is up to date on version $currentVersion.)',
                                  ),
                                  actions: [
                                    FilledButton(
                                      onPressed: () => Navigator.of(ctx).pop(),
                                      child: const Text('እሺ (OK)'),
                                    ),
                                  ],
                                ),
                              );
                            } else {
                              await showDialog<void>(
                                context: context,
                                builder: (ctx) => AlertDialog(
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  title: const Row(
                                    children: [
                                      Icon(
                                        Icons.wifi_off,
                                        color: Color(0xFFE65100),
                                      ),
                                      SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          'ማሻሻያ ማረጋገጥ አልተቻለም',
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 18,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  content: const Text(
                                    'እባክዎ የኢንተርኔት ግንኙነትዎን ያረጋግጡና እንደገና ይሞክሩ።',
                                  ),
                                  actions: [
                                    FilledButton(
                                      onPressed: () => Navigator.of(ctx).pop(),
                                      child: const Text('እሺ (OK)'),
                                    ),
                                  ],
                                ),
                              );
                            }
                          },
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    ),
    );
  }

  void _confirmResetAll(BuildContext context, WidgetRef ref) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ሁሉንም ውሂብ ዳግም አስጀምር? (Reset All Data?)'),
        content: const Text(
          'ይህ እርምጃ ሁሉንም ቅንብሮች፣ የተቀመጡ አቀማመጦችን፣ ዓረፍተ ነገሮችን እና ብጁ ቃላትን ይሰርዛል። እርግጠኛ ነዎት?\n\n'
          'This will reset all settings, custom positions, saved sentences, and custom words to initial seed data. Are you sure?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('ይቅር (Cancel)'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              Navigator.pop(ctx);
              await ref.read(settingsProvider.notifier).resetAll();
              if (context.mounted) {
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('All data and settings have been reset.')),
                );
              }
            },
            child: const Text('ዳግም አስጀምር (Reset)'),
          ),
        ],
      ),
    );
  }
}

Future<String?> showPinDialog(
  BuildContext context, {
  required String title,
  String hint = '4 digits',
}) async {
  final controller = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        keyboardType: TextInputType.number,
        maxLength: 4,
        obscureText: true,
        decoration: InputDecoration(
          hintText: hint,
          counterText: '',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, controller.text.trim()),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}

Future<void> showSavedSentencesDialog(BuildContext context, WidgetRef ref) async {
  final currentMessage = ref.read(messageProvider);
  final repo = ref.read(repositoryProvider);

  showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: const Text('አስታዉስ / አስቀምጥ (Sentences)'),
        content: SizedBox(
          width: 500,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (currentMessage.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: FilledButton.icon(
                    icon: const Icon(Icons.bookmark_add),
                    label: Text(
                      'የአሁኑን አስቀምጥ: "${currentMessage.map((e) => e.labelAm).join(' ')}"',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onPressed: () async {
                      final ids = currentMessage.map((e) => e.id).toList();
                      final text = currentMessage.map((e) => e.labelAm).join(' ');
                      await repo.saveSentence(ids, text);
                      ref.invalidate(savedSentencesProvider);
                      setState(() {});
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Sentence saved!')),
                        );
                      }
                    },
                  ),
                ),
              const Text(
                'የተቀመጡ ዓረፍተ ነገሮች (Saved Sentences):',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              FutureBuilder<List<SavedSentence>>(
                future: repo.getSavedSentences(),
                builder: (context, snapshot) {
                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final list = snapshot.data!;
                  if (list.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'ምንም የተቀመጡ ዓረፍተ ነገሮች የሉም።\n(No saved sentences yet)',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.grey),
                      ),
                    );
                  }
                  return ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 280),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: list.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final saved = list[i];
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            saved.sentenceText,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.volume_up, color: Colors.blue),
                                tooltip: 'Load and Speak',
                                onPressed: () async {
                                  final all = await repo.allItems();
                                  final itemsToLoad = <Item>[];
                                  for (final id in saved.tileIds) {
                                    final match = all.where((it) => it.id == id);
                                    if (match.isNotEmpty) {
                                      itemsToLoad.add(match.first);
                                    }
                                  }
                                  ref.read(messageProvider.notifier).setItems(itemsToLoad);
                                  ref.read(audioServiceProvider).speak(itemsToLoad);
                                  if (ctx.mounted) Navigator.pop(ctx);
                                },
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline, color: Colors.red),
                                tooltip: 'Delete',
                                onPressed: () async {
                                  await repo.deleteSavedSentence(saved.id);
                                  ref.invalidate(savedSentencesProvider);
                                  setState(() {});
                                },
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  );
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('ዝጋ (Close)'),
          ),
        ],
      ),
    ),
  );
}

void showRelatedFormsDialog(BuildContext context, WidgetRef ref, Item item) {
  final forms = item.relatedForms;
  if (forms.isEmpty) return;
  final lang = ref.read(settingsProvider).resolvedLanguage;

  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.add_circle_outline, color: Color(0xFF673AB7)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              lang == 'en'
                  ? 'Related Forms (${item.primaryLabel(lang)})'
                  : 'ተዛማጅ ቅርጾች (${item.labelAm})',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            children: forms.asMap().entries.map((entry) {
              final index = entry.key;
              final form = entry.value;
              final am = form['am'] ?? '';
              final en = form['en'] ?? '';
              final om = form['om'] ?? '';
              final ti = form['ti'] ?? '';
              final primaryText = switch (lang) {
                'en' when en.isNotEmpty => en,
                'om' when om.isNotEmpty => om,
                'ti' when ti.isNotEmpty => ti,
                _ => am,
              };
              final secondaryText = switch (lang) {
                'en' when en.isNotEmpty => am,
                'om' when om.isNotEmpty => (en.isNotEmpty ? en : am),
                'ti' when ti.isNotEmpty => (en.isNotEmpty ? en : am),
                _ => en,
              };
              final baseSlug = item.slug ?? 'item_${item.id}';
              final relSlug = index == 0 && am == item.labelAm
                  ? baseSlug
                  : '${baseSlug}_rel_$index';
              return Semantics(
                button: true,
                label: '$primaryText${secondaryText.isNotEmpty ? ', $secondaryText' : ''}',
                child: Material(
                  color: const Color(0xFFEDE7F6),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: const BorderSide(
                        color: Color(0xFF673AB7), width: 1.5),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () {
                      HapticFeedback.lightImpact();
                      final formItem = item.copyWith(
                        slug: relSlug,
                        labelAm: am,
                        labelEn: en,
                        labelOm: om.isNotEmpty ? om : null,
                        labelTi: ti.isNotEmpty ? ti : null,
                        ttsText: am,
                        audioPath: 'audio/am/$relSlug.mp3',
                      );
                      ref.read(messageProvider.notifier).add(formItem);
                      ref.read(audioServiceProvider).speak([formItem]);
                      Navigator.pop(ctx);
                    },
                    child: Container(
                      constraints:
                          const BoxConstraints(minWidth: 100, minHeight: 48),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 8),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            primaryText,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                              color: Color(0xFF311B92),
                            ),
                          ),
                          if (secondaryText.isNotEmpty &&
                              secondaryText != primaryText)
                            Text(
                              secondaryText,
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey.shade700,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ),
      actions: [
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size(80, 48)),
          onPressed: () => Navigator.pop(ctx),
          child: const Text('ተመለስ (Close)'),
        ),
      ],
    ),
  );
}

Future<void> showAudioCheckDialog(BuildContext context, WidgetRef ref) async {
  final repo = ref.read(repositoryProvider);
  final audio = ref.read(audioServiceProvider);

  showDialog<void>(
    context: context,
    builder: (ctx) => FutureBuilder<List<Item>>(
      future: repo.allItems(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const AlertDialog(
            content: SizedBox(
              height: 100,
              child: Center(child: CircularProgressIndicator()),
            ),
          );
        }
        final allItems = snapshot.data!;
        return FutureBuilder<List<Item>>(
          future: () async {
            final missing = <Item>[];
            for (final item in allItems) {
              if (!await audio.hasClip(item)) {
                missing.add(item);
              }
            }
            return missing;
          }(),
          builder: (context, missingSnap) {
            if (!missingSnap.hasData) {
              return const AlertDialog(
                content: SizedBox(
                  height: 100,
                  child: Center(child: CircularProgressIndicator()),
                ),
              );
            }
            final missing = missingSnap.data!;
            final total = allItems.length;
            final haveAudio = total - missing.length;

            return AlertDialog(
              title: Text('$haveAudio of $total have audio'),
              content: SizedBox(
                width: double.maxFinite,
                child: missing.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Text(
                          'All items have playable audio clips!',
                          textAlign: TextAlign.center,
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        itemCount: missing.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (_, i) {
                          final item = missing[i];
                          return ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              item.labelAm,
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle:
                                item.labelEn != null ? Text(item.labelEn!) : null,
                            leading: const Icon(Icons.volume_off, color: Colors.orange),
                          );
                        },
                      ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Close'),
                ),
              ],
            );
          },
        );
      },
    ),
  );
}

void showItemEditScreen(
  BuildContext context,
  WidgetRef ref,
  int categoryId, {
  Item? existingItem,
}) {
  Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => ItemEditScreen(
        categoryId: categoryId,
        existingItem: existingItem,
      ),
    ),
  );
}

Future<void> showAddItemDialog(BuildContext context, WidgetRef ref) async {
  final categoryId = ref.read(selectedCategoryProvider) ??
      ref.read(categoriesProvider).valueOrNull?.firstOrNull?.id ?? 1;
  showItemEditScreen(context, ref, categoryId);
}

Future<void> confirmDeleteItem(
    BuildContext context, WidgetRef ref, int itemId, int categoryId) async {
  final item = await ref.read(repositoryProvider).getItem(itemId);
  if (item != null && context.mounted) {
    showItemEditScreen(context, ref, categoryId, existingItem: item);
  }
}

class ItemEditScreen extends ConsumerStatefulWidget {
  const ItemEditScreen({
    super.key,
    required this.categoryId,
    this.existingItem,
  });

  final int categoryId;
  final Item? existingItem;

  @override
  ConsumerState<ItemEditScreen> createState() => _ItemEditScreenState();
}

class _ItemEditScreenState extends ConsumerState<ItemEditScreen> {
  late final TextEditingController _amController;
  late final TextEditingController _enController;
  String? _amError;

  String? _photoPath;
  String? _audioPath;

  final AudioRecorder _recorder = AudioRecorder();
  final AudioPlayer _previewPlayer = AudioPlayer();
  final ImagePicker _picker = ImagePicker();

  bool _isRecording = false;
  bool _isPlayingAudio = false;
  bool _micPermissionDenied = false;
  int _recordSecondsRemaining = 10;
  Timer? _recordTimer;

  String? _originalPhotoPath;
  String? _originalAudioPath;

  @override
  void initState() {
    super.initState();
    final item = widget.existingItem;
    _amController = TextEditingController(text: item?.labelAm ?? '');
    _enController = TextEditingController(text: item?.labelEn ?? '');
    _photoPath = item?.symbolPath;
    _audioPath = item?.audioPath;
    _originalPhotoPath = item?.symbolPath;
    _originalAudioPath = item?.audioPath;

    _previewPlayer.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _isPlayingAudio = false);
    });
  }

  @override
  void dispose() {
    _recordTimer?.cancel();
    _recorder.dispose();
    _previewPlayer.dispose();
    _amController.dispose();
    _enController.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(source: source);
      if (picked == null) return;

      final savedPath = await MediaStore.saveImage(File(picked.path));

      if (_photoPath != null && _photoPath != _originalPhotoPath) {
        await MediaStore.deleteFile(_photoPath);
      }

      setState(() => _photoPath = savedPath);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not pick image: $e')),
        );
      }
    }
  }

  Future<void> _removePhoto() async {
    if (_photoPath != null && _photoPath != _originalPhotoPath) {
      await MediaStore.deleteFile(_photoPath);
    }
    setState(() => _photoPath = null);
  }

  Future<void> _startRecording() async {
    try {
      final hasPerm = await _recorder.hasPermission();
      if (!hasPerm) {
        setState(() => _micPermissionDenied = true);
        return;
      }
      setState(() => _micPermissionDenied = false);

      final path = await MediaStore.newAudioPath();
      await _recorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc),
        path: path,
      );

      setState(() {
        _isRecording = true;
        _recordSecondsRemaining = 10;
      });

      _recordTimer?.cancel();
      _recordTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (_recordSecondsRemaining <= 1) {
          _stopRecording();
        } else {
          setState(() => _recordSecondsRemaining--);
        }
      });
    } catch (e) {
      setState(() => _micPermissionDenied = true);
    }
  }

  Future<void> _stopRecording() async {
    _recordTimer?.cancel();
    try {
      final path = await _recorder.stop();
      if (_audioPath != null && _audioPath != _originalAudioPath) {
        await MediaStore.deleteFile(_audioPath);
      }
      setState(() {
        _isRecording = false;
        if (path != null) _audioPath = path;
      });
    } catch (_) {
      setState(() => _isRecording = false);
    }
  }

  Future<void> _playPreview() async {
    if (_audioPath == null) return;
    try {
      setState(() => _isPlayingAudio = true);
      await _previewPlayer.play(DeviceFileSource(_audioPath!));
    } catch (_) {
      setState(() => _isPlayingAudio = false);
    }
  }

  Future<void> _stopPreview() async {
    await _previewPlayer.stop();
    setState(() => _isPlayingAudio = false);
  }

  Future<void> _removeAudio() async {
    if (_isPlayingAudio) await _stopPreview();
    if (_audioPath != null && _audioPath != _originalAudioPath) {
      await MediaStore.deleteFile(_audioPath);
    }
    setState(() => _audioPath = null);
  }

  Future<void> _save() async {
    final am = _amController.text.trim();
    if (am.isEmpty) {
      setState(() => _amError = 'Amharic label is required');
      return;
    }

    final repo = ref.read(repositoryProvider);
    final en = _enController.text.trim().isEmpty ? null : _enController.text.trim();

    if (widget.existingItem != null) {
      await repo.updateCustomItem(
        widget.existingItem!.id,
        am,
        en,
        _photoPath,
        _audioPath,
      );
      if (_originalPhotoPath != null && _originalPhotoPath != _photoPath) {
        await MediaStore.deleteFile(_originalPhotoPath);
      }
      if (_originalAudioPath != null && _originalAudioPath != _audioPath) {
        await MediaStore.deleteFile(_originalAudioPath);
      }
    } else {
      await repo.addCustomItem(
        categoryId: widget.categoryId,
        labelAm: am,
        labelEn: en,
        symbolPath: _photoPath,
        audioPath: _audioPath,
      );
    }

    ref.invalidate(itemsProvider(widget.categoryId));
    if (mounted) Navigator.pop(context);
  }

  Future<void> _delete() async {
    final item = widget.existingItem;
    if (item == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete word?'),
        content: Text('Are you sure you want to delete "${item.labelAm}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      final repo = ref.read(repositoryProvider);
      await repo.deleteCustomItem(item.id);
      await MediaStore.deleteFile(item.symbolPath);
      await MediaStore.deleteFile(item.audioPath);
      ref.invalidate(itemsProvider(widget.categoryId));
      if (mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.existingItem != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(isEditing ? 'Edit Word' : 'አዲስ ቃል (Add Word)'),
        actions: [
          if (isEditing)
            IconButton(
              icon: const Icon(Icons.delete_outline, color: Colors.red),
              onPressed: _delete,
              tooltip: 'Delete word',
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _amController,
              decoration: InputDecoration(
                labelText: 'የአማርኛ ስም (Amharic label) *',
                errorText: _amError,
                border: const OutlineInputBorder(),
              ),
              onChanged: (_) {
                if (_amError != null) setState(() => _amError = null);
              },
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _enController,
              decoration: const InputDecoration(
                labelText: 'English label (optional)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'ምስል (Photo / Image)',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                if (!kIsWeb &&
                    _photoPath != null &&
                    (_photoPath!.startsWith('/') ||
                        (_photoPath!.length > 2 && _photoPath![1] == ':'))) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.file(
                      File(_photoPath!),
                      width: 80,
                      height: 80,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(width: 12),
                  IconButton(
                    icon: const Icon(Icons.delete, color: Colors.red),
                    onPressed: _removePhoto,
                    tooltip: 'Remove photo',
                  ),
                ] else ...[
                  OutlinedButton.icon(
                    icon: const Icon(Icons.camera_alt),
                    label: const Text('Camera'),
                    onPressed: () => _pickImage(ImageSource.camera),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.photo_library),
                    label: const Text('Gallery'),
                    onPressed: () => _pickImage(ImageSource.gallery),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 24),
            Text(
              'የድምጽ ቅጂ (Audio recording)',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            if (_micPermissionDenied)
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text(
                  'Microphone permission is required to record audio.',
                  style: TextStyle(color: Colors.red),
                ),
              ),
            Row(
              children: [
                if (_isRecording)
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: Colors.red),
                    icon: const Icon(Icons.stop),
                    label: Text('Stop (${_recordSecondsRemaining}s)'),
                    onPressed: _stopRecording,
                  )
                else
                  OutlinedButton.icon(
                    icon: const Icon(Icons.mic),
                    label: Text(_audioPath == null ? 'Record Audio' : 'Re-record'),
                    onPressed: _startRecording,
                  ),
                if (_audioPath != null && !_isRecording) ...[
                  const SizedBox(width: 8),
                  if (_isPlayingAudio)
                    IconButton(
                      icon: const Icon(Icons.stop, color: Colors.blue),
                      onPressed: _stopPreview,
                    )
                  else
                    IconButton(
                      icon: const Icon(Icons.play_arrow, color: Colors.blue),
                      onPressed: _playPreview,
                    ),
                  IconButton(
                    icon: const Icon(Icons.delete, color: Colors.red),
                    onPressed: _removeAudio,
                    tooltip: 'Remove audio',
                  ),
                ],
              ],
            ),
            const SizedBox(height: 36),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 50)),
              onPressed: _save,
              child: const Text('Save Word'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Dialog displaying exported JSON backup for user layouts, custom vocabulary, and settings.
Future<void> showBackupExportDialog(BuildContext context, WidgetRef ref) async {
  final repo = ref.read(repositoryProvider);
  final backupData = await repo.exportBackup();
  final jsonString = const JsonEncoder.withIndent('  ').convert(backupData);

  if (!context.mounted) return;

  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.backup, color: Color(0xFF1E88E5)),
          SizedBox(width: 10),
          Expanded(child: Text('ውሂብ አስቀምጥ/ላክ (Backup Data)')),
        ],
      ),
      content: SizedBox(
        width: 500,
        height: 320,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'የብጁ ቃላት፣ የቦታ አቀማመጥ እና የቅንብሮች መረጃ። ይህን ኮድ ገልብጠው ያስቀምጡ።',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: SingleChildScrollView(
                  child: SelectableText(
                    jsonString,
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('ዝጋ (Close)'),
        ),
        FilledButton.icon(
          icon: const Icon(Icons.copy),
          label: const Text('ወደ ቅንጥብ ሰሌዳ ቅዳ (Copy)'),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: jsonString));
            if (ctx.mounted) {
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('የመጠባበቂያ ውሂብ ወደ ቅንጥብ ሰሌዳ ተቀድቷል (Copied to clipboard)'),
                ),
              );
            }
          },
        ),
      ],
    ),
  );
}

/// Dialog allowing caregiver to paste and restore JSON backup data.
Future<void> showBackupImportDialog(BuildContext context, WidgetRef ref) async {
  final controller = TextEditingController();

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.settings_backup_restore, color: Color(0xFF43A047)),
          SizedBox(width: 10),
          Expanded(child: Text('ውሂብ አስመጣ (Import Backup)')),
        ],
      ),
      content: SizedBox(
        width: 500,
        height: 260,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'ቀደም ሲል የተቀመጠውን የመጠባበቂያ JSON ኮድ እዚህ ይለጥፉ፡',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: TextField(
                controller: controller,
                maxLines: null,
                expands: true,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
                decoration: const InputDecoration(
                  hintText: '{"version": 1, ...}',
                  border: OutlineInputBorder(),
                  contentPadding: EdgeInsets.all(10),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('ተው (Cancel)'),
        ),
        FilledButton.icon(
          icon: const Icon(Icons.download_done),
          label: const Text('አስመጣ (Restore)'),
          onPressed: () => Navigator.pop(ctx, true),
        ),
      ],
    ),
  );

  if (confirmed == true && context.mounted) {
    final text = controller.text.trim();
    if (text.isEmpty) return;

    try {
      final decoded = jsonDecode(text) as Map<String, dynamic>;
      final repo = ref.read(repositoryProvider);
      await repo.importBackup(decoded);

      // Invalidate relevant providers to refresh the UI immediately
      ref.invalidate(allItemsProvider);
      ref.invalidate(categoriesProvider);
      ref.invalidate(settingsProvider);

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: Color(0xFF2E7D32),
            content: Text('ውሂብ በተሳካ ሁኔታ ተመልሷል (Data restored successfully)'),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.red.shade700,
            content: Text('የተሳሳተ የውሂብ ቅርጽ፡ $e (Invalid backup format)'),
          ),
        );
      }
    }
  }
}

/// Educational dialog showing caregivers how to enable Kiosk / App Pinning on Android.
Future<void> showKioskModeGuideDialog(BuildContext context) async {
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.screen_lock_portrait, color: Color(0xFFEF6C00)),
          SizedBox(width: 10),
          Expanded(child: Text('መተግበሪያውን ቆልፍ (Kiosk / App Pinning)')),
        ],
      ),
      content: const SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'ህጻናት ወይም ተጠቃሚዎች በአጋጣሚ ከመተግበሪያው እንዳይወጡ ስክሪኑን በአንድሮይድ App Pinning ቆልፈው ማቆየት ይችላሉ።\n\n'
              'Follow these steps to lock this AAC app on screen:',
              style: TextStyle(fontSize: 13, height: 1.4),
            ),
            SizedBox(height: 14),
            _KioskStep(
              step: '1',
              titleAm: 'የአንድሮይድ ቅንብሮች ይክፈቱ',
              titleEn: 'Settings -> Security -> App Pinning',
              desc: 'በስልኩ ቅንብሮች ውስጥ "App Pinning" (የመተግበሪያ መሰኪያ) የሚለውን ያብሩ።',
            ),
            SizedBox(height: 10),
            _KioskStep(
              step: '2',
              titleAm: 'የቅርብ መተግበሪያዎችን ይክፈቱ',
              titleEn: 'Open Recent Apps',
              desc: 'የአማርኛ AAC መተግበሪያውን ከፍተው በስልኩ ታችኛው ክፍል ወደ ላይ በማንሸራተት የተከፈቱ መተግበሪያዎችን ያሳዩ።',
            ),
            SizedBox(height: 10),
            _KioskStep(
              step: '3',
              titleAm: '"ይሰኩ" (Pin) የሚለውን ይምረጡ',
              titleEn: 'Tap app icon -> Pin',
              desc: 'በመተግበሪያው አዶ ላይ በመንካት "ይሰኩ" (Pin) የሚለውን ይምረጡ። አሁን መተግበሪያው ተቆልፏል!',
            ),
            SizedBox(height: 10),
            _KioskStep(
              step: '4',
              titleAm: 'ለመውጣት / ለመክፈት',
              titleEn: 'How to Unpin',
              desc: 'መተግበሪያውን ለመልቀቅ የኋሊት (Back) እና የመነሻ (Home) ቁልፎችን በአንድነት ተጭነው ይያዙ።',
            ),
          ],
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('ተረድቻለሁ (Understood)'),
        ),
      ],
    ),
  );
}

class _KioskStep extends StatelessWidget {
  const _KioskStep({
    required this.step,
    required this.titleAm,
    required this.titleEn,
    required this.desc,
  });

  final String step;
  final String titleAm;
  final String titleEn;
  final String desc;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 12,
          backgroundColor: const Color(0xFFEF6C00),
          child: Text(step, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('$titleAm ($titleEn)', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              const SizedBox(height: 2),
              Text(desc, style: const TextStyle(fontSize: 12, color: Colors.black87)),
            ],
          ),
        ),
      ],
    );
  }
}
