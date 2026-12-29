import 'dart:convert';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../data/free_tier_limits.dart';
import '../data/models.dart';
import '../providers.dart';
import '../services/account_api.dart';
import '../services/tts_service.dart';
import 'account_profile_screen.dart';
import 'caregiver_dashboard_screen.dart';
import 'communicator_widgets.dart';
import 'communicator_screen.dart' show mainHubDestinations;
import 'custom_word_screen.dart';
import 'device_account_gate.dart';
import 'feedback_sheet.dart';
import 'pro_subscription_page.dart';
import 'voice_packs_screen.dart';
import 'update_dialog.dart';
import '../services/update_service.dart';
import '../services/voice_pack_store.dart';

/// Every folder, hidden ones included, so each can be switched back on.
final _settingsFoldersProvider =
    FutureProvider.autoDispose<List<CommunicationFolder>>((ref) {
  ref.watch(tileDataVersionProvider);
  return ref.watch(tileRepositoryProvider).getFolders(includeHidden: true);
});

/// Simplified, modern Settings screen (icon-free, WCAG AA, localized in 4 languages).
/// Covers Language & Voice, Display & Touch (grid 3..6, text size, touch hold,
/// high contrast), Caregiver & Words (edit mode, PIN, custom words, backup),
/// and Optional Features & PRO plan.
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
    final tilePrefs = ref.watch(communicatorTilePrefsProvider).valueOrNull ??
        const <String, CommunicatorTilePref>{};
    final folders = ref.watch(_settingsFoldersProvider).valueOrNull ??
        const <CommunicationFolder>[];
    final strings = CommunicatorStrings(kUiLanguage);

    final bg = hc ? Colors.black : const Color(0xFFF3F6FB);
    final surface = hc ? const Color(0xFF121212) : Colors.white;
    final trackBg = hc ? const Color(0xFF1F1F1F) : const Color(0xFFF1F5F9);
    final textColor = hc ? Colors.white : const Color(0xFF0F172A);
    final muted = hc ? Colors.white70 : const Color(0xFF64748B);
    final accent = hc ? Colors.white : const Color(0xFF2563EB);
    final onAccent = hc ? Colors.black : Colors.white;
    final borderColor = hc ? Colors.white54 : const Color(0xFFE2E8F0);
    final dividerColor = hc ? Colors.white24 : const Color(0xFFF1F5F9);

    String t(String en, String am, String om, String ti) => switch (kUiLanguage) {
          'en' => en,
          'om' => om,
          'ti' => ti,
          _ => am,
        };

    String voiceStatusLabel(TtsVoiceStatus status) => switch (status) {
          TtsVoiceStatus.available => t(
              'Voice ready',
              'ድምፅ ዝግጁ ነው',
              'Sagaleen qophiidha',
              'ድምፂ ድሉው እዩ',
            ),
          TtsVoiceStatus.notInitialized => t(
              'Checking voice...',
              'ድምፅ በመፈተሽ ላይ...',
              'Sagalee sakatta\'aa jira...',
              'ድምፂ ይምርመር ኣሎ...',
            ),
          TtsVoiceStatus.missingData ||
          TtsVoiceStatus.notSupported ||
          TtsVoiceStatus.networkRequired ||
          TtsVoiceStatus.unsupportedPlatform =>
            t(
              'Built-in audio active',
              'የተቀረፀ ድምፅ ዝግጁ ነው',
              'Sagaleen waraabame qophiidha',
              'ዝተቐድሐ ድምፂ ድሉው እዩ',
            ),
        };

    Widget sectionGroup({
      required String title,
      required List<Widget> children,
    }) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 6, bottom: 8),
              child: Text(
                title,
                style: TextStyle(
                  fontFamily: 'Menbere',
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.3,
                  color: muted,
                ),
              ),
            ),
            Container(
              decoration: BoxDecoration(
                color: surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: borderColor, width: hc ? 2 : 1),
                boxShadow: hc
                    ? null
                    : [
                        BoxShadow(
                          color:
                              const Color(0xFF0F172A).withValues(alpha: 0.04),
                          blurRadius: 16,
                          offset: const Offset(0, 4),
                        ),
                      ],
              ),
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(20),
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: children,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    Widget segmentTrack({
      required List<Widget> items,
    }) {
      return Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: trackBg,
          borderRadius: BorderRadius.circular(14),
          border: hc ? Border.all(color: Colors.white38) : null,
        ),
        child: Row(
          children: [
            for (int i = 0; i < items.length; i++) ...[
              if (i > 0) const SizedBox(width: 4),
              Expanded(child: items[i]),
            ],
          ],
        ),
      );
    }

    Widget segmentButton({
      required Key buttonKey,
      required String label,
      required bool selected,
      required VoidCallback onTap,
    }) {
      return Material(
        key: buttonKey,
        color: selected ? accent : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 42),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            alignment: Alignment.center,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  fontFamily: 'Menbere',
                  fontSize: 13.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  color: selected ? onAccent : textColor,
                ),
              ),
            ),
          ),
        ),
      );
    }

    Widget actionPill({
      required Key buttonKey,
      required String label,
      required VoidCallback onTap,
      bool primary = false,
      IconData? icon,
      Widget? trailing,
    }) {
      return Material(
        key: buttonKey,
        color: primary ? accent : trackBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: primary ? accent : borderColor,
            width: hc ? 1.5 : 1,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 42),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 16, color: primary ? onAccent : textColor),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontFamily: 'Menbere',
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: primary ? onAccent : textColor,
                    ),
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: 8),
                  trailing,
                ],
              ],
            ),
          ),
        ),
      );
    }

    Widget settingLabel(String text) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            text,
            style: TextStyle(
              fontFamily: 'Menbere',
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: textColor,
            ),
          ),
        );

    Future<void> setHubVisible(String slug, bool visible) async {
      await ref.read(tileRepositoryProvider).setTileHidden(
            'home_cat:$slug',
            !visible,
            categorySlug: 'home',
          );
      ref.read(tileDataVersionProvider.notifier).state++;
      ref.invalidate(communicatorTilePrefsProvider);
    }

    Future<void> setFolderVisible(
      CommunicationFolder folder,
      bool visible,
    ) async {
      await ref
          .read(repositoryProvider)
          .saveFolder(folder.copyWith(isVisible: visible));
      ref.read(tileDataVersionProvider.notifier).state++;
    }

    Future<void> restoreAllDefaultHubs() async {
      final tileRepo = ref.read(tileRepositoryProvider);
      for (final folder in folders.where((f) => !f.isVisible)) {
        await ref
            .read(repositoryProvider)
            .saveFolder(folder.copyWith(isVisible: true));
      }
      for (final hub in mainHubDestinations) {
        if (tilePrefs['home_cat:${hub.slug}']?.isHidden == true) {
          await tileRepo.setTileHidden(
            'home_cat:${hub.slug}',
            false,
            categorySlug: 'home',
          );
        }
      }
      ref.read(tileDataVersionProvider.notifier).state++;
      ref.invalidate(communicatorTilePrefsProvider);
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
            t('Caregiver PIN', 'የአሳዳጊ PIN', 'PIN Kunuunsaa', 'PIN ኣላዪ'),
            style: TextStyle(fontFamily: 'Menbere', color: textColor),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'change'),
              child: Text(
                t('Change PIN', 'PIN ቀይር', 'PIN Jijjiiri', 'PIN ቀይር'),
                style: const TextStyle(fontFamily: 'Menbere'),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'remove'),
              child: Text(
                t('Remove PIN', 'PIN አጥፋ', 'PIN Haqi', 'PIN ኣጥፍእ'),
                style: const TextStyle(fontFamily: 'Menbere'),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(
                strings.cancel,
                style: const TextStyle(fontFamily: 'Menbere'),
              ),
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

    Future<void> checkForAppUpdate() async {
      final result = await ref.read(updateServiceProvider).checkForUpdate();
      if (!context.mounted) return;
      if (result.hasUpdate) {
        await showAppUpdateDialog(context, result.updateInfo!);
        return;
      }
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(result.status == UpdateCheckStatus.upToDate
              ? t('The app is up to date.', 'መተግበሪያው ወቅታዊ ነው',
                  'Appiin haaraadha.', 'ኣፕ ሓድሽ እዩ።')
              : result.status == UpdateCheckStatus.serverUnavailable
                  ? t(
                      'The update is not available right now. Try again later.',
                      'ማሻሻያው አሁን አይገኝም። ቆይተው እንደገና ይሞክሩ።',
                      'Haaromsi amma hin argamu. Booda irra deebi\'ii yaali.',
                      'እቲ ምምሕያሽ ሕጂ ኣይርከብን። ድሕሪ ግዜ ፈትኑ።')
                  : t(
                  'Could not check. Connect to the internet and try again.',
                  'መፈተሽ አልተቻለም። ኢንተርኔት አገናኝተው እንደገና ይሞክሩ።',
                  'Ilaaluun hin danda\'amne. Interneetii qabsiisii yaali.',
                  'ምፍታሽ ኣይተኻእለን። ኢንተርኔት ኣራኺብኩም ፈትኑ።')),
        ));
    }

    Future<void> exportBackupToClipboard() async {
      final backup = await ref.read(repositoryProvider).exportBackup();
      await Clipboard.setData(ClipboardData(text: jsonEncode(backup)));
      if (context.mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text(
                'Backup JSON (including custom media) copied to clipboard.',
              ),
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
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              children: [
                // Clean, compact top header bar
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                  child: Row(
                    children: [
                      actionPill(
                        buttonKey: const Key('settings_back_button'),
                        label: strings.back,
                        onTap: () => Navigator.pop(context),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          strings.settings,
                          style: TextStyle(
                            fontFamily: 'Menbere',
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                            color: textColor,
                          ),
                        ),
                      ),
                      _ProfileButton(
                        t: t,
                        accent: accent,
                        onAccent: onAccent,
                        textColor: textColor,
                        muted: muted,
                      ),
                    ],
                  ),
                ),

                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // 1. Language & Voice
                        sectionGroup(
                          title: t(
                            'LANGUAGE & VOICE',
                            'ቋንቋ እና ድምፅ',
                            'AFAAN FI SAGALEE',
                            'ቋንቋን ድምፅን',
                          ),
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final opt in const [
                                  (code: 'am', label: 'አማርኛ', pro: false),
                                  (code: 'en', label: 'English', pro: true),
                                  (
                                    code: 'om',
                                    label: 'Afaan Oromoo',
                                    pro: true
                                  ),
                                  (code: 'ti', label: 'ትግርኛ', pro: true),
                                ])
                                  Material(
                                    key: Key('settings_lang_${opt.code}'),
                                    color: lang == opt.code ? accent : trackBg,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      side: BorderSide(
                                        color: lang == opt.code
                                            ? accent
                                            : borderColor,
                                        width: hc ? 1.5 : 1,
                                      ),
                                    ),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(12),
                                      onTap: () async {
                                        if (opt.pro && !sub.hasAllVoices) {
                                          Navigator.of(context).push(
                                            MaterialPageRoute<void>(
                                              builder: (_) =>
                                                  ProSubscriptionPage(
                                                requestedFeature: opt.label,
                                              ),
                                            ),
                                          );
                                          return;
                                        }
                                        final gender = ref
                                            .read(settingsProvider)
                                            .voiceGender;
                                        await notifier.setLanguage(opt.code);
                                        // Oromo and Tigrinya sounds are not in
                                        // the app: offer the download. The web
                                        // streams them instead.
                                        if (kIsWeb ||
                                            (opt.code != 'om' &&
                                                opt.code != 'ti')) {
                                          return;
                                        }
                                        if (await isVoicePackDownloaded(
                                            '${opt.code}_$gender')) {
                                          return;
                                        }
                                        if (!context.mounted) return;
                                        await Navigator.of(context).push(
                                          MaterialPageRoute<void>(
                                            builder: (_) =>
                                                const VoicePacksScreen(),
                                          ),
                                        );
                                      },
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                          vertical: 11,
                                        ),
                                        child: Text(
                                          opt.pro && !sub.hasAllVoices
                                              ? '${opt.label} · PRO'
                                              : opt.label,
                                          style: TextStyle(
                                            fontFamily: 'Menbere',
                                            fontSize: 14,
                                            fontWeight: FontWeight.w700,
                                            color: lang == opt.code
                                                ? onAccent
                                                : textColor,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              child: Divider(height: 1, color: dividerColor),
                            ),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                Text(
                                  t('Voice', 'ድምፅ', 'Sagalee', 'ድምፂ'),
                                  style: TextStyle(
                                    fontFamily: 'Menbere',
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: muted,
                                  ),
                                ),
                                actionPill(
                                  buttonKey: const Key('settings_voice_female'),
                                  label: (settings.voiceGender != 'male'
                                          ? '● '
                                          : '') +
                                      t('Female', 'ሴት', 'Dubartii', 'ሴት'),
                                  onTap: () => ref
                                      .read(settingsProvider.notifier)
                                      .setVoiceGender('female'),
                                ),
                                actionPill(
                                  buttonKey: const Key('settings_voice_male'),
                                  label: (settings.voiceGender == 'male'
                                          ? '● '
                                          : '') +
                                      t('Male', 'ወንድ', 'Dhiira', 'ወንድ') +
                                      (!sub.hasAllVoices ? ' · PRO' : ''),
                                  onTap: () async {
                                    if (FreeTierLimits.voicesLimited) {
                                      await openProUpgradePage(
                                        context,
                                        requestedFeature: 'Male voice',
                                      );
                                      return;
                                    }
                                    final ready =
                                        await ensureMaleVoicePackOrPrompt(
                                            context, ref, lang);
                                    if (ready) {
                                      await ref
                                          .read(settingsProvider.notifier)
                                          .setVoiceGender('male');
                                    }
                                  },
                                ),
                                actionPill(
                                  buttonKey: const Key('settings_voice_packs'),
                                  trailing: (ref
                                              .watch(voicePackUpdatesProvider)
                                              .valueOrNull
                                              ?.isNotEmpty ??
                                          false)
                                      ? const SoundUpdateMark()
                                      : null,
                                  label: t(
                                        'Voice Packs',
                                        'የድምፅ ጥቅሎች',
                                        'Kuusaa Sagalee',
                                        'ጥቕልታት ድምፂ',
                                      ) +
                                      (!sub.hasAllVoices ? ' · PRO' : ''),
                                  onTap: () {
                                    if (!sub.hasAllVoices) {
                                      openProUpgradePage(
                                        context,
                                        requestedFeature: t(
                                          'Voice Packs',
                                          'የድምፅ ጥቅሎች',
                                          'Kuusaa Sagalee',
                                          'ጥቕልታት ድምፂ',
                                        ),
                                      );
                                      return;
                                    }
                                    Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) =>
                                            const VoicePacksScreen(),
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ),
                            Wrap(
                              spacing: 8,
                              runSpacing: 10,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              alignment: WrapAlignment.spaceBetween,
                              children: [
                                ValueListenableBuilder<TtsVoiceStatus>(
                                  valueListenable: tts.statusFor(lang),
                                  builder: (_, status, __) => Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: trackBg,
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Text(
                                      voiceStatusLabel(status),
                                      key: Key('settings_tts_status_$lang'),
                                      style: TextStyle(
                                        fontFamily: 'Menbere',
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: muted,
                                      ),
                                    ),
                                  ),
                                ),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    actionPill(
                                      buttonKey:
                                          Key('settings_test_voice_$lang'),
                                      label: t(
                                        'Test Voice',
                                        'ድምፅ ሞክር',
                                        'Sagalee Yaali',
                                        'ድምፂ ፈትን',
                                      ),
                                      onTap: () => ref
                                          .read(audioServiceProvider)
                                          .playVoiceSample(
                                            languageOverride: lang,
                                            genderOverride:
                                                settings.voiceGender,
                                          ),
                                    ),
                                    actionPill(
                                      buttonKey:
                                          const Key('settings_open_tts_btn'),
                                      label: t(
                                            'Voice Settings',
                                            'የድምፅ ቅንብር',
                                            'Qindaa\'ina Sagalee',
                                            'ቅንብር ድምፂ',
                                          ) +
                                          (!sub.isPro ? ' · PRO' : ''),
                                      onTap: () {
                                        if (!sub.isPro) {
                                          openProUpgradePage(
                                            context,
                                            requestedFeature: t(
                                              'Voice Settings',
                                              'የድምፅ ቅንብር',
                                              'Qindaa\'ina Sagalee',
                                              'ቅንብር ድምፂ',
                                            ),
                                          );
                                          return;
                                        }
                                        tts.openTtsSettings();
                                      },
                                    ),
                                    if (tts is MethodChannelTtsService)
                                      actionPill(
                                        buttonKey:
                                            Key('settings_install_tts_$lang'),
                                        label: t(
                                              'Install Voice',
                                              'ድምፅ ጫን',
                                              'Sagalee Fe\'i',
                                              'ድምፂ ጽዓን',
                                            ) +
                                            (!sub.isPro ? ' · PRO' : ''),
                                        onTap: () {
                                          if (!sub.isPro) {
                                            Navigator.of(context).push(
                                              MaterialPageRoute<void>(
                                                builder: (_) =>
                                                    ProSubscriptionPage(
                                                  requestedFeature: t(
                                                    'Install Voice',
                                                    'ድምፅ ጫን',
                                                    'Sagalee Fe\'i',
                                                    'ድምፂ ጽዓን',
                                                  ),
                                                ),
                                              ),
                                            );
                                            return;
                                          }
                                          tts.installVoiceData();
                                        },
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ],
                        ),

                        // 2. Display & Touch (Grid Size + Text + Touch Hold + High Contrast)
                        sectionGroup(
                          title: t(
                            'DISPLAY & TOUCH',
                            'ማሳያ እና ንክኪ',
                            'MUL\'ATA FI TUQAA',
                            'መርኣዪን ምትንኻፍን',
                          ),
                          children: [
                            settingLabel(
                              t(
                                'Grid Columns',
                                'የሰሌዳ አምዶች',
                                'Tarree Gabatee',
                                'ዓምድታት ሰሌዳ',
                              ),
                            ),
                            segmentTrack(
                              items: [
                                for (final cols in const [3, 4, 5, 6])
                                  segmentButton(
                                    buttonKey: Key('settings_grid_cols_$cols'),
                                    label: '$cols',
                                    selected: settings.gridColumns == cols,
                                    onTap: () => notifier.setGridColumns(cols),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            settingLabel(
                              t(
                                'Text Size',
                                'የጽሁፍ መጠን',
                                'Hanga Barreeffamaa',
                                'ዓቐን ጽሑፍ',
                              ),
                            ),
                            segmentTrack(
                              items: [
                                for (final opt in [
                                  (
                                    value: 0,
                                    label: t('Normal', 'መደበኛ', 'Idilee', 'ንቡር'),
                                  ),
                                  (
                                    value: 1,
                                    label: t('Large', 'ትልቅ', 'Guddaa', 'ዓቢ'),
                                  ),
                                  (
                                    value: 2,
                                    label: t(
                                      'Extra Large',
                                      'በጣም ትልቅ',
                                      'Baay\'ee Guddaa',
                                      'ኣዝዩ ዓቢ',
                                    ),
                                  ),
                                ])
                                  segmentButton(
                                    buttonKey:
                                        Key('settings_text_size_${opt.value}'),
                                    label: opt.label,
                                    selected: settings.textSize == opt.value,
                                    onTap: () =>
                                        notifier.setTextSize(opt.value),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            settingLabel(
                              t(
                                'Touch Hold Delay',
                                'የንክኪ መቆያ ጊዜ',
                                'Turmaata Tuqaa',
                                'ግዜ ምፅናሕ ምትንኻፍ',
                              ),
                            ),
                            segmentTrack(
                              items: [
                                for (final d in [
                                  (
                                    ms: 0,
                                    label:
                                        t('Instant', 'ፈጣን', 'Battala', 'ቅልጡፍ'),
                                  ),
                                  (ms: 300, label: '0.3s'),
                                  (ms: 500, label: '0.5s'),
                                ])
                                  segmentButton(
                                    buttonKey:
                                        Key('settings_touch_delay_${d.ms}'),
                                    label: d.label,
                                    selected: settings.touchDelayMs == d.ms,
                                    onTap: () => notifier.setTouchDelay(d.ms),
                                  ),
                              ],
                            ),
                            Padding(
                              padding:
                                  const EdgeInsets.only(top: 14, bottom: 4),
                              child: Divider(height: 1, color: dividerColor),
                            ),
                            SwitchListTile(
                              key: const Key('settings_high_contrast_switch'),
                              contentPadding: EdgeInsets.zero,
                              activeThumbColor: onAccent,
                              activeTrackColor: accent,
                              title: Text(
                                t(
                                  'High Contrast',
                                  'ከፍተኛ ንፅፅር',
                                  'Ifa Ol\'aanaa',
                                  'ልዑል ንፅፅር',
                                ),
                                style: TextStyle(
                                  fontFamily: 'Menbere',
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                  color: textColor,
                                ),
                              ),
                              subtitle: Text(
                                t(
                                  'Dark background with bold outlines',
                                  'ጥቁር ጀርባና ደማቅ መስመሮች',
                                  'Duubee gurraacha fi sarara ifaa',
                                  'ጸሊም ድሕረ ባይታን ድሙቕ መስመራትን',
                                ),
                                style: TextStyle(
                                  fontFamily: 'Menbere',
                                  fontSize: 12.5,
                                  color: muted,
                                ),
                              ),
                              value: settings.highContrast,
                              onChanged: (v) => notifier.setHighContrast(v),
                            ),
                          ],
                        ),

                        // 3. Caregiver & Custom Words
                        sectionGroup(
                          title: t(
                            'CAREGIVER & WORDS',
                            'አሳዳጊ እና ቃላት',
                            'KUNUUNSAA FI JECHOOTA',
                            'ኣላዪን ቃላትን',
                          ),
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                actionPill(
                                  buttonKey: const Key(
                                      'settings_open_caregiver_dashboard'),
                                  label: t(
                                    'Caregiver Dashboard',
                                    'የአሳዳጊ ዳሽቦርድ',
                                    'Daashboordii Kunuunsaa',
                                    'ዳሽቦርድ ኣላዪ',
                                  ),
                                  primary: true,
                                  onTap: () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) =>
                                            const CaregiverDashboardScreen(),
                                      ),
                                    );
                                  },
                                ),
                                actionPill(
                                  buttonKey:
                                      const Key('settings_add_custom_word_btn'),
                                  label: t(
                                    '+ Add Word',
                                    '+ አዲስ ቃል',
                                    '+ Jecha Haaraa',
                                    '+ ሓድሽ ቃል',
                                  ),
                                  primary: false,
                                  onTap: () async {
                                    if (FreeTierLimits.limited) {
                                      final items = await ref
                                          .read(repositoryProvider)
                                          .allItems();
                                      if (items.where((i) => i.isCustom).length >=
                                          FreeTierLimits.maxCustomTiles) {
                                        if (context.mounted) {
                                          await openProUpgradePage(
                                            context,
                                            requestedFeature:
                                                'Unlimited words and photos',
                                          );
                                        }
                                        return;
                                      }
                                    }
                                    if (!context.mounted) return;
                                    final changed =
                                        await Navigator.of(context).push<bool>(
                                      MaterialPageRoute<bool>(
                                        builder: (_) =>
                                            const CustomWordFormScreen(),
                                      ),
                                    );
                                    if (changed == true) {
                                      ref.invalidate(allItemsProvider);
                                      ref.invalidate(tileRepositoryProvider);
                                    }
                                  },
                                ),
                                actionPill(
                                  buttonKey:
                                      const Key('settings_pin_action_btn'),
                                  label:
                                      (currentPin == null || currentPin.isEmpty)
                                          ? t(
                                              'Set PIN',
                                              'PIN አዘጋጅ',
                                              'PIN Kaa\'i',
                                              'PIN ኣዳሉ',
                                            )
                                          : t(
                                              'Manage PIN',
                                              'PIN አስተካክል',
                                              'PIN Bulchi',
                                              'PIN ኣመሓድር',
                                            ),
                                  onTap: managePin,
                                ),
                                actionPill(
                                  buttonKey:
                                      const Key('settings_export_backup_btn'),
                                  label: t(
                                    'Backup',
                                    'ቅጂ አስቀምጥ',
                                    'Kuusaa Olkaa\'i',
                                    'ቅዳሕ ዓቅብ',
                                  ),
                                  onTap: exportBackupToClipboard,
                                ),
                                actionPill(
                                  buttonKey:
                                      const Key('settings_restore_backup_btn'),
                                  label: t(
                                    'Restore',
                                    'ቅጂ መልስ',
                                    'Deebisi',
                                    'ቅዳሕ ምለስ',
                                  ),
                                  onTap: restoreBackupFromClipboard,
                                ),
                                // Only the installed Android app updates itself.
                                if (!kIsWeb &&
                                    defaultTargetPlatform ==
                                        TargetPlatform.android)
                                  actionPill(
                                    buttonKey:
                                        const Key('settings_check_update_btn'),
                                    label: t(
                                      'Check for update',
                                      'ማሻሻያ ይፈልጉ',
                                      'Haaromsa barbaadi',
                                      'ምምሕያሽ ድለ',
                                    ),
                                    icon: Icons.download_rounded,
                                    onTap: checkForAppUpdate,
                                  ),
                              ],
                            ),
                            if (!kIsWeb &&
                                defaultTargetPlatform == TargetPlatform.android)
                              Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Text(
                                  t(
                                    'Tap "Check for update" to get the new version of the app. Internet is needed.',
                                    'አዲሱን የመተግበሪያ ስሪት ለማግኘት "ማሻሻያ ይፈልጉ" የሚለውን ይንኩ። ኢንተርኔት ያስፈልጋል።',
                                    'Appii haaraa argachuuf "Haaromsa barbaadi" tuqi. Interneetiin barbaachisaadha.',
                                    'ሓድሽ ስሪት ናይቲ ኣፕ ንምርካብ "ምምሕያሽ ድለ" ጠውቑ። ኢንተርኔት የድሊ።',
                                  ),
                                  style: TextStyle(
                                    fontFamily: 'Menbere',
                                    fontSize: 12.5,
                                    color: textColor,
                                  ),
                                ),
                              ),
                          ],
                        ),

                        // 4. Main Hub Cards (restore or hide default hubs)
                        sectionGroup(
                          title: t(
                            'MAIN HUB CARDS',
                            'የዋና ገፅ ካርዶች',
                            'KAARDIIWWAN FUULA DURA',
                            'ቀንዲ ካርድታት',
                          ),
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Text(
                                t(
                                  'Show or hide cards on the main screen',
                                  'በዋናው ገፅ ላይ ያሉ ካርዶችን ያሳዩ ወይም ይደብቁ',
                                  'Kaardiiwwan fuula duraa agarsiisi ykn dhoksi',
                                  'ኣብ ቀንዲ ገፅ ዘለዉ ካርድታት ኣርኢ ወይ ሕባእ',
                                ),
                                style: TextStyle(
                                  fontFamily: 'Menbere',
                                  fontSize: 12.5,
                                  color: muted,
                                ),
                              ),
                            ),
                            for (final (i, card) in <({
                              String key,
                              String label,
                              bool visible,
                              ValueChanged<bool> onChanged,
                            })>[
                              for (final hub in mainHubDestinations)
                                (
                                  key: hub.slug,
                                  label: hub.labelFor(kUiLanguage),
                                  visible: tilePrefs['home_cat:${hub.slug}']
                                          ?.isHidden !=
                                      true,
                                  onChanged: (v) => setHubVisible(hub.slug, v),
                                ),
                              for (final folder in folders)
                                (
                                  key: 'folder_${folder.id}',
                                  label: folder.primaryName(kUiLanguage),
                                  visible: folder.isVisible,
                                  onChanged: (v) => setFolderVisible(folder, v),
                                ),
                            ].indexed) ...[
                              if (i > 0)
                                Divider(height: 1, color: dividerColor),
                              SwitchListTile(
                                key: Key('settings_hub_toggle_${card.key}'),
                                contentPadding: EdgeInsets.zero,
                                activeThumbColor: onAccent,
                                activeTrackColor: accent,
                                title: Text(
                                  card.label,
                                  style: TextStyle(
                                    fontFamily: 'Menbere',
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w700,
                                    color: textColor,
                                  ),
                                ),
                                value: card.visible,
                                onChanged: card.onChanged,
                              ),
                            ],
                            const SizedBox(height: 10),
                            actionPill(
                              buttonKey: const Key(
                                'settings_restore_all_hubs_btn',
                              ),
                              label: t(
                                'Restore All Default Cards',
                                'ሁሉንም ነባሪ ካርዶች መልስ',
                                'Kaardiiwwan Hundaa Deebisi',
                                'ኩሎም ነባሪ ካርድታት ምለስ',
                              ),
                              onTap: restoreAllDefaultHubs,
                            ),
                          ],
                        ),

                        // 5. More Options & Plan
                        sectionGroup(
                          title: t(
                            'MORE & PLAN',
                            'ተጨማሪ እና ዕቅድ',
                            'DABALATAA FI KAROORA',
                            'ተወሳኽን መደብን',
                          ),
                          children: [
                            SwitchListTile(
                              key:
                                  const Key('settings_prediction_strip_switch'),
                              contentPadding: EdgeInsets.zero,
                              activeThumbColor: onAccent,
                              activeTrackColor: accent,
                              title: Text(
                                t(
                                  'Word Suggestions',
                                  'የቃላት ጥቆማ',
                                  'Yaada Jechootaa',
                                  'ሓሳብ ቃላት',
                                ),
                                style: TextStyle(
                                  fontFamily: 'Menbere',
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                  color: textColor,
                                ),
                              ),
                              value: settings.showPredictionStrip,
                              onChanged: (v) =>
                                  notifier.setShowPredictionStrip(v),
                            ),
                            Divider(height: 1, color: dividerColor),
                            SwitchListTile(
                              key: const Key(
                                  'settings_ethiopic_keyboard_switch'),
                              contentPadding: EdgeInsets.zero,
                              activeThumbColor: onAccent,
                              activeTrackColor: accent,
                              title: Text(
                                t(
                                  'Ethiopic Keyboard',
                                  'የግዕዝ ቁልፍ ሰሌዳ',
                                  'Kiiboordii Ge\'ez',
                                  'ቁልፊ ሰሌዳ ግዕዝ',
                                ),
                                style: TextStyle(
                                  fontFamily: 'Menbere',
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                  color: textColor,
                                ),
                              ),
                              value: settings.showAmharicKeyboard,
                              onChanged: (v) =>
                                  notifier.setShowAmharicKeyboard(v),
                            ),
                            Divider(height: 1, color: dividerColor),
                            Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          sub.isTrial
                                              ? t(
                                                  'PRO Trial (${sub.daysRemaining}d left)',
                                                  'የPRO ሙከራ (${sub.daysRemaining} ቀን)',
                                                  'Yaalii PRO (${sub.daysRemaining}g)',
                                                  'ፈተነ PRO (${sub.daysRemaining} መዓልቲ)',
                                                )
                                              : sub.isPro
                                                  ? 'Ethio AAC PRO'
                                                  : t(
                                                      'Free Plan',
                                                      'ነፃ ዕቅድ',
                                                      'Karoora Bilisaa',
                                                      'ናጻ መደብ',
                                                    ),
                                          style: TextStyle(
                                            fontFamily: 'Menbere',
                                            fontSize: 14.5,
                                            fontWeight: FontWeight.w700,
                                            color: textColor,
                                          ),
                                        ),
                                        Text(
                                          sub.isPro
                                              ? t(
                                                  'All 4 languages unlocked',
                                                  'ሁሉም 4 ቋንቋዎች ተከፍተዋል',
                                                  'Afaanota 4n hundi banamaniiru',
                                                  'ኩሎም 4 ቋንቋታት ተኸፊቶም',
                                                )
                                              : t(
                                                  'Amharic & English included',
                                                  'አማርኛ እና እንግሊዝኛ ነፃ ናቸው',
                                                  'Amaariffaa fi Ingiliffaa bilisa',
                                                  'ኣምሓርኛን እንግሊዝኛን ብናጻ',
                                                ),
                                          style: TextStyle(
                                            fontFamily: 'Menbere',
                                            fontSize: 12.5,
                                            color: muted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  actionPill(
                                    buttonKey: const Key(
                                        'communicator_settings_pro_btn'),
                                    label: sub.isPro
                                        ? t('Manage', 'አስተዳድር', 'Bulchi',
                                            'ኣመሓድር')
                                        : t('Upgrade', 'አሻሽል', 'Olkaasi',
                                            'ኣዕቢ'),
                                    primary: !sub.isPro,
                                    onTap: () {
                                      Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const ProSubscriptionPage(),
                                        ),
                                      );
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),

                        // 6. Help & Feedback
                        sectionGroup(
                          title: t(
                            'HELP & FEEDBACK',
                            'እገዛ እና አስተያየት',
                            // TODO: native review
                            'GARGAARSA FI YAADA',
                            // TODO: native review
                            'ሓገዝን ርእይቶን',
                          ),
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        t(
                                          'Send feedback',
                                          'አስተያየት ይላኩ',
                                          // TODO: native review
                                          'Yaada ergi',
                                          // TODO: native review
                                          'ርእይቶ ስደድ',
                                        ),
                                        style: TextStyle(
                                          fontFamily: 'Menbere',
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w700,
                                          color: textColor,
                                        ),
                                      ),
                                      Text(
                                        t(
                                          'Tell us what works and what to improve',
                                          'የሚሰራውን እና መሻሻል ያለበትን ይንገሩን',
                                          // TODO: native review
                                          'Maal akka hojjetuu fi maal fooyya\'uu akka qabu nutti himi',
                                          // TODO: native review
                                          'እንታይ ከም ዝሰርሕን እንታይ ክመሓየሽ ከም ዘለዎን ንገሩና',
                                        ),
                                        style: TextStyle(
                                          fontFamily: 'Menbere',
                                          fontSize: 12.5,
                                          color: muted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                                actionPill(
                                  buttonKey: const Key(
                                      'communicator_settings_feedback_btn'),
                                  label: t('Send', 'ላክ', 'Ergi', 'ስደድ'), // TODO: native review (om, ti)
                                  primary: true,
                                  onTap: () => showFeedbackSheet(
                                    context,
                                    language: lang,
                                    highContrast: hc,
                                  ),
                                ),
                              ],
                            ),
                            // The start-up offer appears only once; this reopens it.
                            if (kIsWeb)
                              TextButton(
                                style: TextButton.styleFrom(
                                    minimumSize: const Size(72, 48)),
                                onPressed: () async {
                                  final messenger =
                                      ScaffoldMessenger.of(context);
                                  final shown = await showDeviceAccountDialog(
                                      context, AccountApi());
                                  if (!shown) {
                                    messenger.showSnackBar(const SnackBar(
                                        content: Text(
                                            'There is no account to set up.')));
                                  }
                                },
                                child: const Text('Set up my account'),
                              ),
                          ],
                        ),

                        // 7. About
                        sectionGroup(
                          title: t(
                            'ABOUT',
                            'ስለ መተግበሪያው',
                            'WAA\'EE',
                            'ብዛዕባ',
                          ),
                          children: [
                            _AboutSectionBody(
                              t: t,
                              textColor: textColor,
                              muted: muted,
                              trackBg: trackBg,
                              borderColor: borderColor,
                              dividerColor: dividerColor,
                              hc: hc,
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

/// App identity, version, supported languages, and open-source licenses.
class _AboutSectionBody extends StatefulWidget {
  const _AboutSectionBody({
    required this.t,
    required this.textColor,
    required this.muted,
    required this.trackBg,
    required this.borderColor,
    required this.dividerColor,
    required this.hc,
  });

  final String Function(String en, String am, String om, String ti) t;
  final Color textColor;
  final Color muted;
  final Color trackBg;
  final Color borderColor;
  final Color dividerColor;
  final bool hc;

  @override
  State<_AboutSectionBody> createState() => _AboutSectionBodyState();
}

class _AboutSectionBodyState extends State<_AboutSectionBody> {
  String _version = '';

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (!mounted) return;
      final label = info.buildNumber.isEmpty
          ? info.version
          : '${info.version} (${info.buildNumber})';
      setState(() => _version = label);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final logo = ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Image.asset(
        'assets/logo/app_logo_liquid_glass.png',
        width: 52,
        height: 52,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => Container(
          width: 52,
          height: 52,
          color: widget.trackBg,
          alignment: Alignment.center,
          child: Icon(Icons.forum_rounded, color: widget.textColor, size: 26),
        ),
      ),
    );

    return Column(
      key: const Key('settings_about_section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            logo,
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Ethio AAC',
                    style: TextStyle(
                      fontFamily: 'Menbere',
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: widget.textColor,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    t(
                      'Offline-first communication aid for Ethiopia',
                      'ለኢትዮጵያ የተዘጋጀ ከኢንተርኔት ውጭ የሚሰራ የመግባቢያ መተግበሪያ',
                      'Meeshaa wal-qunnamtii Itiyoophiyaaf qophaa\'e kan interneetii malee hojjetu',
                      'ንኢትዮጵያ ዝተዳለወ ብዘይ ኢንተርኔት ዝሰርሕ መራኸቢ ኣፕ',
                    ),
                    style: TextStyle(
                      fontFamily: 'Menbere',
                      fontSize: 12.5,
                      color: widget.muted,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Divider(height: 1, color: widget.dividerColor),
        ),
        if (_version.isNotEmpty) ...[
          Row(
            children: [
              Text(
                t('Version', 'ስሪት', 'Gosa', 'ስሪት'),
                style: TextStyle(
                  fontFamily: 'Menbere',
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: widget.textColor,
                ),
              ),
              const Spacer(),
              Text(
                _version,
                key: const Key('settings_about_version'),
                style: TextStyle(
                  fontFamily: 'Menbere',
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: widget.muted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
        ],
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              t('Languages', 'ቋንቋዎች', 'Afaanota', 'ቋንቋታት'),
              style: TextStyle(
                fontFamily: 'Menbere',
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: widget.textColor,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'አማርኛ · English · Afaan Oromoo · ትግርኛ',
                textAlign: TextAlign.end,
                style: TextStyle(
                  fontFamily: 'Menbere',
                  fontSize: 13,
                  color: widget.muted,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Align(
          alignment: Alignment.centerLeft,
          child: Material(
            key: const Key('settings_about_licenses_btn'),
            color: widget.trackBg,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(
                color: widget.borderColor,
                width: widget.hc ? 1.5 : 1,
              ),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => showLicensePage(
                context: context,
                applicationName: 'Ethio AAC',
                applicationVersion: _version.isEmpty ? null : _version,
                applicationIcon: Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: logo,
                ),
              ),
              child: Container(
                constraints: const BoxConstraints(minHeight: 42),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9,
                ),
                child: Text(
                  t(
                    'Open-source licenses',
                    'የክፍት ምንጭ ፈቃዶች',
                    'Hayyama madda banaa',
                    'ፍቓዳት ክፉት ምንጪ',
                  ),
                  style: TextStyle(
                    fontFamily: 'Menbere',
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: widget.textColor,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Name and plan of whoever is signed in; a tap opens the full profile page.
class _ProfileButton extends StatefulWidget {
  const _ProfileButton({
    required this.t,
    required this.accent,
    required this.onAccent,
    required this.textColor,
    required this.muted,
  });

  final String Function(String en, String am, String om, String ti) t;
  final Color accent;
  final Color onAccent;
  final Color textColor;
  final Color muted;

  @override
  State<_ProfileButton> createState() => _ProfileButtonState();
}

class _ProfileButtonState extends State<_ProfileButton> {
  final AccountApi _api = AccountApi();
  AccountInfo? _account;
  Map<dynamic, dynamic>? _plan;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Offline or signed out, the button only offers to open the profile page.
  Future<void> _load() async {
    AccountInfo? account;
    Map<dynamic, dynamic>? plan;
    try {
      account = await _api.me();
      if (account != null) plan = await _api.plan();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _account = account;
      _plan = plan;
    });
  }

  String? _planLine() {
    final p = _plan;
    if (p == null) return null;
    final t = widget.t;
    final paidUntil = (p['paid_until'] as num?)?.toInt();
    final until = paidUntil == null
        ? ''
        : ' · ${DateTime.fromMillisecondsSinceEpoch(paidUntil).toString().split(' ').first}';
    return switch ('${p['plan']}') {
      'free' => '${t('Free trial', 'ነፃ ሙከራ', 'Yaalii bilisaa', 'ነፃ ፈተነ')} · '
          '${p['free_days_left']} ${t('days left', 'ቀናት ቀርተዋል', 'guyyoota hafan', 'መዓልታት ተሪፎም')}',
      'free_ended' => t('Free plan', 'ነፃ ዕቅድ', 'Karoora bilisaa', 'ነፃ መደብ'),
      'pro' => 'PRO$until',
      'clinic' => '${t('Clinic plan', 'የክሊኒክ ዕቅድ', 'Karoora kilinikaa', 'መደብ ክሊኒክ')}$until',
      'admin' => t('Administrator', 'አስተዳዳሪ', 'Bulchaa', 'ኣመሓዳሪ'),
      final other => other,
    };
  }

  @override
  Widget build(BuildContext context) {
    final a = _account;
    final name = a == null
        ? ''
        : [a.displayName, a.username ?? '', a.phone]
            .firstWhere((v) => v.isNotEmpty, orElse: () => a.id);
    final plan = _planLine();
    Widget line(String text, Key key, Color color, double size) => Text(
          text,
          key: key,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: 'Menbere',
            fontSize: size,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        );
    return Tooltip(
      message: widget.t('Profile & Account', 'መገለጫ እና መለያ',
          'Ibsa fi Akkaawuntii', 'መግለጺን ኣካውንትን'),
      child: InkWell(
        key: const Key('settings_open_account_profile'),
        borderRadius: BorderRadius.circular(24),
        onTap: () async {
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => AccountProfileScreen(lang: kUiLanguage),
            ),
          );
          // Signed in, renamed or signed out while away.
          if (mounted) await _load();
        },
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (name.isNotEmpty) ...[
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 170),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    line(name, const Key('settings_profile_name'),
                        widget.textColor, 16),
                    if (plan != null)
                      line(plan, const Key('settings_profile_plan'),
                          widget.muted, 12),
                  ],
                ),
              ),
              const SizedBox(width: 10),
            ],
            CircleAvatar(
              radius: 24,
              backgroundColor: widget.accent,
              child: Icon(Icons.person_rounded,
                  color: widget.onAccent, size: 26),
            ),
          ],
        ),
      ),
    );
  }
}
