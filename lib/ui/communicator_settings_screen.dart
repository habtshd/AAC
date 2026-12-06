import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import '../services/tts_service.dart';
import 'communicator_responsive.dart';
import 'communicator_widgets.dart';
import 'custom_word_screen.dart';
import 'pro_subscription_page.dart';

/// Phase 5 Settings screen (Section 7): Voice & language, grid size (3..6),
/// text size, high contrast, touch hold delay (0, 0.3s, 0.5s), caregiver edit
/// mode (PIN protected) + custom word & backup tools, PRO/subscription, and
/// two optional toggles (OFF by default: prediction strip, Ethiopic keyboard).
/// Uses text labels only (zero icons).
class CommunicatorSettingsScreen extends ConsumerWidget {
  const CommunicatorSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final lang = settings.resolvedLanguage;
    final hc = settings.highContrast;
    final sub = ref.watch(subscriptionProvider);
    final currentPin = ref.watch(editPinProvider);
    final tts = ref.watch(ttsServiceProvider);
    final strings = CommunicatorStrings(lang);

    final bg = CommunicatorPalette.scaffoldBackground(highContrast: hc);
    final surface = CommunicatorPalette.surfaceBackground(highContrast: hc);
    final textColor = CommunicatorPalette.primaryText(highContrast: hc);
    final muted = CommunicatorPalette.mutedText(highContrast: hc);
    final borderColor = hc ? Colors.white54 : const Color(0xFFD5DCE6);

    Widget sectionCard({required String title, required List<Widget> children}) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Material(
          color: surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: borderColor, width: hc ? 2 : 1),
          ),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontFamily: 'Menbere',
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: textColor,
                  ),
                ),
                const SizedBox(height: 10),
                ...children,
              ],
            ),
          ),
        ),
      );
    }

    Future<void> toggleEditMode(bool next) async {
      if (next && currentPin != null && currentPin.isNotEmpty) {
        final entered = await showCommunicatorPinDialog(
          context,
          strings: strings,
        );
        if (!context.mounted || entered == null) return;
        if (entered != currentPin) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text(strings.pinWrong)));
          return;
        }
      }
      await notifier.setEditMode(next);
    }

    Future<void> managePin() async {
      if (currentPin == null || currentPin.isEmpty) {
        final newPin = await showCommunicatorPinDialog(
          context,
          strings: strings,
        );
        if (newPin != null && newPin.length == 4) {
          await ref.read(repositoryProvider).saveSetting('edit_pin', newPin);
          ref.read(editPinProvider.notifier).state = newPin;
        }
        return;
      }
      final action = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(
            'Caregiver PIN',
            style: TextStyle(fontFamily: 'Menbere', color: textColor),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'change'),
              child: const Text('Change PIN', style: TextStyle(fontFamily: 'Menbere')),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'remove'),
              child: const Text('Remove PIN', style: TextStyle(fontFamily: 'Menbere')),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel', style: TextStyle(fontFamily: 'Menbere')),
            ),
          ],
        ),
      );
      if (!context.mounted || action == null) return;
      if (action == 'remove') {
        await ref.read(repositoryProvider).saveSetting('edit_pin', '');
        ref.read(editPinProvider.notifier).state = null;
      } else if (action == 'change') {
        final next = await showCommunicatorPinDialog(context, strings: strings);
        if (next != null && next.length == 4) {
          await ref.read(repositoryProvider).saveSetting('edit_pin', next);
          ref.read(editPinProvider.notifier).state = next;
        }
      }
    }

    Future<void> exportBackupToClipboard() async {
      final backup = await ref.read(repositoryProvider).exportBackup();
      await Clipboard.setData(ClipboardData(text: jsonEncode(backup)));
      if (context.mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text('Backup JSON (including custom media) copied to clipboard.'),
            ),
          );
      }
    }

    Future<void> restoreBackupFromClipboard() async {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final raw = data?.text?.trim();
      if (raw == null || raw.isEmpty) return;
      try {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        await ref.read(repositoryProvider).importBackup(decoded);
        ref.invalidate(allItemsProvider);
        ref.invalidate(tileRepositoryProvider);
        if (context.mounted) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              const SnackBar(content: Text('Backup restored.')),
            );
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text('Invalid backup data: $e')));
        }
      }
    }

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                  child: Row(
                    children: [
                      OutlinedButton(
                        key: const Key('settings_back_button'),
                        onPressed: () => Navigator.pop(context),
                        child: Text(
                          strings.back,
                          style: TextStyle(
                            fontFamily: 'Menbere',
                            fontWeight: FontWeight.w700,
                            color: textColor,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          strings.settings,
                          style: TextStyle(
                            fontFamily: 'Menbere',
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: textColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                      sectionCard(
                        title: 'Voice & Language',
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final opt in const [
                                (code: 'am', label: 'አማርኛ (Amharic)', pro: false),
                                (code: 'en', label: 'English', pro: false),
                                (code: 'om', label: 'Afaan Oromoo', pro: true),
                                (code: 'ti', label: 'ትግርኛ (Tigrigna)', pro: true),
                              ])
                                ChoiceChip(
                                  key: Key('settings_lang_${opt.code}'),
                                  showCheckmark: false,
                                  selected: lang == opt.code,
                                  selectedColor: hc
                                      ? Colors.white
                                      : const Color(0xFF1565C0),
                                  label: Text(
                                    opt.pro && !sub.isPro
                                        ? '${opt.label} (PRO)'
                                        : opt.label,
                                    style: TextStyle(
                                      fontFamily: 'Menbere',
                                      fontWeight: FontWeight.w700,
                                      color: lang == opt.code
                                          ? (hc ? Colors.black : Colors.white)
                                          : textColor,
                                    ),
                                  ),
                                  onSelected: (_) {
                                    if (opt.pro && !sub.isPro) {
                                      Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) => ProSubscriptionPage(
                                            requestedFeature: opt.label,
                                          ),
                                        ),
                                      );
                                      return;
                                    }
                                    notifier.setLanguage(opt.code);
                                  },
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          ValueListenableBuilder<TtsVoiceStatus>(
                            valueListenable: tts.statusFor(lang),
                            builder: (_, status, __) => Text(
                              'Voice status ($lang): ${status.name}',
                              key: Key('settings_tts_status_$lang'),
                              style: TextStyle(
                                fontFamily: 'Menbere',
                                color: muted,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              OutlinedButton(
                                key: Key('settings_test_voice_$lang'),
                                onPressed: () =>
                                    ref.read(audioServiceProvider).speakTtsOnly(
                                          switch (lang) {
                                            'en' => 'Hello, I am ready to speak.',
                                            'om' => 'Akkam, dubbachuuf qophiidha.',
                                            'ti' => 'ሰላም፣ ንምዝራብ ድሉው እየ።',
                                            _ => 'ሰላም፣ ለመናገር ዝግጁ ነኝ።',
                                          },
                                          languageOverride: lang,
                                        ),
                                child: Text('Test Voice',
                                    style: TextStyle(
                                        fontFamily: 'Menbere', color: textColor)),
                              ),
                              OutlinedButton(
                                key: const Key('settings_open_tts_btn'),
                                onPressed: () => tts.openTtsSettings(),
                                child: Text('Device Voice Settings',
                                    style: TextStyle(
                                        fontFamily: 'Menbere', color: textColor)),
                              ),
                            ],
                          ),
                        ],
                      ),
                      sectionCard(
                        title: 'Grid Size (3 to 6 columns in categories)',
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final cols in const [3, 4, 5, 6])
                                ChoiceChip(
                                  key: Key('settings_grid_cols_$cols'),
                                  showCheckmark: false,
                                  selected: settings.gridColumns == cols,
                                  selectedColor: hc
                                      ? Colors.white
                                      : const Color(0xFF1565C0),
                                  label: Text(
                                    '$cols Columns',
                                    style: TextStyle(
                                      fontFamily: 'Menbere',
                                      fontWeight: FontWeight.w700,
                                      color: settings.gridColumns == cols
                                          ? (hc ? Colors.black : Colors.white)
                                          : textColor,
                                    ),
                                  ),
                                  onSelected: (_) => notifier.setGridColumns(cols),
                                ),
                            ],
                          ),
                        ],
                      ),
                      sectionCard(
                        title: 'Display & Touch Accessibility',
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final opt in const [
                                (value: 0, label: 'Text: Normal'),
                                (value: 1, label: 'Text: Large'),
                                (value: 2, label: 'Text: Extra Large'),
                              ])
                                ChoiceChip(
                                  key: Key('settings_text_size_${opt.value}'),
                                  showCheckmark: false,
                                  selected: settings.textSize == opt.value,
                                  selectedColor: hc
                                      ? Colors.white
                                      : const Color(0xFF1565C0),
                                  label: Text(
                                    opt.label,
                                    style: TextStyle(
                                      fontFamily: 'Menbere',
                                      fontWeight: FontWeight.w700,
                                      color: settings.textSize == opt.value
                                          ? (hc ? Colors.black : Colors.white)
                                          : textColor,
                                    ),
                                  ),
                                  onSelected: (_) =>
                                      notifier.setTextSize(opt.value),
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          SwitchListTile(
                            key: const Key('settings_high_contrast_switch'),
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              'High Contrast Mode',
                              style: TextStyle(
                                fontFamily: 'Menbere',
                                fontWeight: FontWeight.w700,
                                color: textColor,
                              ),
                            ),
                            value: settings.highContrast,
                            onChanged: (v) => notifier.setHighContrast(v),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Touch Hold Delay (tremor support)',
                            style: TextStyle(
                              fontFamily: 'Menbere',
                              fontWeight: FontWeight.w700,
                              color: textColor,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final d in const [
                                (ms: 0, label: '0s (Tap)'),
                                (ms: 300, label: '0.3s Hold'),
                                (ms: 500, label: '0.5s Hold'),
                              ])
                                ChoiceChip(
                                  key: Key('settings_touch_delay_${d.ms}'),
                                  showCheckmark: false,
                                  selected: settings.touchDelayMs == d.ms,
                                  selectedColor: hc
                                      ? Colors.white
                                      : const Color(0xFF1565C0),
                                  label: Text(
                                    d.label,
                                    style: TextStyle(
                                      fontFamily: 'Menbere',
                                      fontWeight: FontWeight.w700,
                                      color: settings.touchDelayMs == d.ms
                                          ? (hc ? Colors.black : Colors.white)
                                          : textColor,
                                    ),
                                  ),
                                  onSelected: (_) => notifier.setTouchDelay(d.ms),
                                ),
                            ],
                          ),
                        ],
                      ),
                      sectionCard(
                        title: 'Caregiver Edit Mode & Custom Words',
                        children: [
                          SwitchListTile(
                            key: const Key('settings_edit_mode_switch'),
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              'Caregiver Edit Mode',
                              style: TextStyle(
                                fontFamily: 'Menbere',
                                fontWeight: FontWeight.w700,
                                color: textColor,
                              ),
                            ),
                            subtitle: Text(
                              'Add, edit, hide, reorder, or star tiles.',
                              style: TextStyle(fontFamily: 'Menbere', color: muted),
                            ),
                            value: settings.editMode,
                            onChanged: toggleEditMode,
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              OutlinedButton(
                                key: const Key('settings_add_custom_word_btn'),
                                onPressed: () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => const CustomWordFormScreen(),
                                    ),
                                  );
                                },
                                child: Text('+ Add Custom Word',
                                    style: TextStyle(
                                        fontFamily: 'Menbere', color: textColor)),
                              ),
                              OutlinedButton(
                                key: const Key('settings_pin_action_btn'),
                                onPressed: managePin,
                                child: Text(
                                  (currentPin == null || currentPin.isEmpty)
                                      ? 'Set Caregiver PIN'
                                      : 'Change / Remove PIN',
                                  style: TextStyle(
                                      fontFamily: 'Menbere', color: textColor),
                                ),
                              ),
                              OutlinedButton(
                                key: const Key('settings_export_backup_btn'),
                                onPressed: exportBackupToClipboard,
                                child: Text('Backup (Copy)',
                                    style: TextStyle(
                                        fontFamily: 'Menbere', color: textColor)),
                              ),
                              OutlinedButton(
                                key: const Key('settings_restore_backup_btn'),
                                onPressed: restoreBackupFromClipboard,
                                child: Text('Restore (Paste)',
                                    style: TextStyle(
                                        fontFamily: 'Menbere', color: textColor)),
                              ),
                            ],
                          ),
                        ],
                      ),
                      sectionCard(
                        title: 'PRO / Subscription',
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  sub.isTrial
                                      ? 'PRO Free Trial (${sub.daysRemaining} days left)'
                                      : sub.isPro
                                          ? 'Ethio AAC PRO Active'
                                          : 'Free Plan (Amharic & English)',
                                  style: TextStyle(
                                    fontFamily: 'Menbere',
                                    fontWeight: FontWeight.w700,
                                    color: textColor,
                                  ),
                                ),
                              ),
                              OutlinedButton(
                                key: const Key('communicator_settings_pro_btn'),
                                onPressed: () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => const ProSubscriptionPage(),
                                    ),
                                  );
                                },
                                child: Text(
                                  sub.isPro ? 'Manage' : 'Upgrade',
                                  style: TextStyle(
                                      fontFamily: 'Menbere', color: textColor),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      sectionCard(
                        title: 'Optional Features (OFF by default)',
                        children: [
                          SwitchListTile(
                            key: const Key('settings_prediction_strip_switch'),
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              'Prediction Strip',
                              style: TextStyle(
                                fontFamily: 'Menbere',
                                fontWeight: FontWeight.w700,
                                color: textColor,
                              ),
                            ),
                            value: settings.showPredictionStrip,
                            onChanged: (v) => notifier.setShowPredictionStrip(v),
                          ),
                          SwitchListTile(
                            key: const Key('settings_ethiopic_keyboard_switch'),
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              'Ethiopic / Amharic Keyboard',
                              style: TextStyle(
                                fontFamily: 'Menbere',
                                fontWeight: FontWeight.w700,
                                color: textColor,
                              ),
                            ),
                            value: settings.showAmharicKeyboard,
                            onChanged: (v) =>
                                notifier.setShowAmharicKeyboard(v),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
