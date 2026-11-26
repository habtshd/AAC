import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import '../services/auth_security.dart';
import '../services/tts_service.dart';
import 'about_developer_page.dart';
import 'dedicated_mode_dialogs.dart';
import 'dialogs.dart';
import 'pro_subscription_page.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final lang = settings.resolvedLanguage;
    final notifier = ref.read(settingsProvider.notifier);
    final editMode = ref.watch(editModeProvider);
    final currentPin = ref.watch(editPinProvider);
    final trialState = ref.watch(trialStateProvider);
    final deviceInfoAsync = ref.watch(deviceInfoProvider);
    final sub = ref.watch(subscriptionProvider);
    final repo = ref.read(repositoryProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('ቅንብሮችና መረጃ (Settings & About)'),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        children: [
          // PRO Subscription Status & Upgrade Card
          Card(
            key: const Key('settings_pro_card'),
            margin: const EdgeInsets.only(bottom: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            color: sub.isPro ? const Color(0xFFE8F5E9) : const Color(0xFFF3E5F5),
            child: ListTile(
              leading: Icon(
                Icons.workspace_premium_rounded,
                color: sub.isPro
                    ? const Color(0xFF2E7D32)
                    : const Color(0xFF7B1FA2),
                size: 30,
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
                key: const Key('settings_pro_button'),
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

          // 0. Language Switcher Section
          const _SectionHeader(title: 'ቋንቋ (Language)'),
          Card(
            margin: const EdgeInsets.symmetric(vertical: 8),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.language,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'የመተግበሪያ ቋንቋ (App Language)',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final opt in const [
                        (code: 'am', label: 'አማርኛ (Amharic)', isProOnly: false),
                        (code: 'en', label: 'English (እንግሊዝኛ)', isProOnly: false),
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
                                  color: lang == opt.code ? Colors.white : null,
                                ),
                              ),
                              if (opt.isProOnly && !sub.isPro) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 5, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF7B1FA2),
                                    borderRadius: BorderRadius.circular(6),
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
                          selected: lang == opt.code,
                          selectedColor: Theme.of(context).colorScheme.primary,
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
                  const SizedBox(height: 8),
                  Text(
                    switch (lang) {
                      'en' => 'English first: vocabulary and speech output prioritize English.',
                      'om' => 'Afaan Oromoo: jechoonni fi sagaleen Afaan Oromootiin dhiyaatu.',
                      'ti' => 'ትግርኛ፡ ቃላትን ምሉእ ሓሳባትን ብትግርኛ ይቐርቡ።',
                      _ => 'አማርኛ መጀመሪያ፡ ቃላት እና ድምፅ በአማርኛ ይቀርባሉ (Amharic first).',
                    },
                    style: TextStyle(
                      fontSize: 13,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),

          // 1. Layout Mode Section
          const _SectionHeader(title: 'የገጽ አቀማመጥ (Layout Mode)'),
          Card(
            margin: const EdgeInsets.symmetric(vertical: 8),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment<String>(
                        value: 'basic',
                        icon: Icon(Icons.grid_view),
                        label: Text('ቀላል (Basic)'),
                      ),
                      ButtonSegment<String>(
                        value: 'advanced',
                        icon: Icon(Icons.view_module),
                        label: Text('የላቀ (Advanced)'),
                      ),
                    ],
                    selected: {settings.layoutMode},
                    onSelectionChanged: (set) {
                      if (set.isNotEmpty) notifier.setLayoutMode(set.first);
                    },
                  ),
                  const SizedBox(height: 8),
                  Text(
                    settings.layoutMode == 'basic'
                        ? 'ቀላል ሁነታ፡ ትላልቅ ካርዶችና የተወሰኑ ቃላት (Fewer & larger tiles, optimal for early learners)'
                        : 'የላቀ ሁነታ፡ ሙሉ የቃላት ሰንጠረዥ (Full dense vocabulary grid, more communication options)',
                    style: TextStyle(
                      fontSize: 13,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),

          // 2. Edit Mode & Caregiver PIN
          const _SectionHeader(title: 'ማስተካከያ ሁነታ (Edit Mode)'),
          Card(
            margin: const EdgeInsets.symmetric(vertical: 8),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  SwitchListTile(
                    title: const Text('የአስተካካይ ሁነታ (Caregiver Edit Mode)',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text(editMode
                        ? 'በርቷል - ቃላትን ማከልና ማስተካከል ይችላሉ'
                        : 'ተቆልፏል - በአጋጣሚ እንዳይቀየር ተከልክሏል'),
                    value: editMode,
                    onChanged: (v) async {
                      if (v) {
                        if (currentPin != null && currentPin.isNotEmpty) {
                          final entered = await showPinDialog(
                            context,
                            title: 'Enter Caregiver PIN',
                          );
                          if (entered == currentPin) {
                            ref.read(editModeProvider.notifier).state = true;
                          } else if (entered != null && context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Wrong PIN. Locked.')),
                            );
                          }
                        } else {
                          ref.read(editModeProvider.notifier).state = true;
                        }
                      } else {
                        ref.read(editModeProvider.notifier).state = false;
                      }
                    },
                  ),
                  const Divider(),
                  ListTile(
                    leading: const Icon(Icons.password_outlined),
                    title: Text(currentPin == null || currentPin.isEmpty
                        ? 'የእንክብካቤ ሰጪ ፒን ቁጥር አዘጋጅ (Set PIN)'
                        : 'የፒን ቁጥር ቀይር (Change PIN)'),
                    trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                    onTap: () async {
                      if (currentPin == null || currentPin.isEmpty) {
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
                              const SnackBar(content: Text('PIN set successfully')),
                            );
                          }
                        }
                      } else {
                        final oldPin = await showPinDialog(
                          context,
                          title: 'Enter current PIN',
                        );
                        if (oldPin != currentPin) {
                          if (context.mounted && oldPin != null) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Incorrect current PIN')),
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
                          ref.read(editPinProvider.notifier).state = newPin;
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('PIN changed successfully')),
                            );
                          }
                        }
                      }
                    },
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),

          // 3. Accessibility & Speech Options
          const _SectionHeader(title: 'ተደራሽነትና ድምጽ (Accessibility & Voice)'),
          Card(
            margin: const EdgeInsets.symmetric(vertical: 8),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SwitchListTile(
                    title: const Text('ከፍተኛ ንፅፅር ሁነታ (High Contrast)',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: const Text('ጥቁር ዳራ ከደማቅ ድንበር ጋር (Black background, bright borders)'),
                    value: settings.highContrast,
                    onChanged: (v) => notifier.setHighContrast(v),
                  ),
                  const Divider(),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 4),
                    child: Text('የጽሁፍ መጠን (Text Size)',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                  SegmentedButton<int>(
                    segments: const [
                      ButtonSegment<int>(value: 0, label: Text('መደበኛ\n(Normal)')),
                      ButtonSegment<int>(value: 1, label: Text('ትልቅ\n(Large)')),
                      ButtonSegment<int>(value: 2, label: Text('በጣም ትልቅ\n(Extra)'))
                    ],
                    selected: {settings.textSize},
                    onSelectionChanged: (set) {
                      if (set.isNotEmpty) notifier.setTextSize(set.first);
                    },
                  ),
                  const Divider(height: 24),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 4),
                    child: Text('የማያ አቅጣጫ (Screen Orientation)',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment<String>(
                        value: 'auto',
                        icon: Icon(Icons.screen_rotation, size: 18),
                        label: Text('ራስ-ሰር\n(Auto)'),
                      ),
                      ButtonSegment<String>(
                        value: 'portrait',
                        icon: Icon(Icons.stay_current_portrait, size: 18),
                        label: Text('ቁም\n(Portrait)'),
                      ),
                      ButtonSegment<String>(
                        value: 'landscape',
                        icon: Icon(Icons.stay_current_landscape, size: 18),
                        label: Text('አግድም\n(Landscape)'),
                      ),
                    ],
                    selected: {settings.orientationPreference},
                    onSelectionChanged: (set) {
                      if (set.isNotEmpty) notifier.setOrientationPreference(set.first);
                    },
                  ),
                  const Divider(),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('ማያ እንዳይጠፋ አድርግ (Keep Screen Awake)',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: const Text('መተግበሪያውን በሚጠቀሙበት ጊዜ ማያው እንደበራ ይቆያል (Keep screen awake while using AAC)'),
                    value: settings.keepScreenAwake,
                    onChanged: (v) => notifier.setKeepScreenAwake(v),
                  ),
                  const Divider(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('የድምጽ ክፍተት (Audio Gap): ${settings.clipGapMs} ms',
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                    ],
                  ),
                  Slider(
                    min: 0,
                    max: 500,
                    divisions: 10,
                    value: settings.clipGapMs.toDouble().clamp(0, 500),
                    label: '${settings.clipGapMs} ms',
                    onChanged: (v) => notifier.setClipGap(v.round()),
                  ),
                  const Divider(),
                  Center(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.playlist_play),
                      label: const Text('የድምፅ ቅጂዎች ሁኔታ ፈትሽ (Audio Check)'),
                      onPressed: () => showAudioCheckDialog(context, ref),
                    ),
                  ),
                  const Divider(height: 24),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('የአስቸኳይ ጊዜ ማስጠንቀቂያ ድምፅ (Emergency Alert Tone)',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: const Text('ከእርዳኝ ጥሪ በፊት አጭር የማስጠንቀቂያ ድምፅ ያሰማል (Play alert tone before emergency speech)'),
                    value: settings.playEmergencyAlertTone,
                    onChanged: (v) => notifier.setPlayEmergencyAlertTone(v),
                  ),
                  const Divider(height: 24),
                  Text(
                    lang == 'en'
                        ? 'የእንግሊዝኛ ንግግር ሞተር (English Speech Engine)'
                        : 'የአማርኛ ንግግር ሞተር (Amharic Speech Engine)',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  ValueListenableBuilder<TtsVoiceStatus>(
                    valueListenable: ref.watch(ttsServiceProvider).statusFor(lang),
                    builder: (context, status, _) {
                      final isEn = lang == 'en';
                      Widget statusTile;
                      switch (status) {
                        case TtsVoiceStatus.available:
                          statusTile = ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.check_circle, color: Color(0xFF2E7D32)),
                            title: Text(isEn
                                ? 'English voice ready (Installed)'
                                : 'የአማርኛ ድምፅ ዝግጁ ነው (Ready / Installed)'),
                            subtitle: Text(isEn
                                ? 'Offline English TTS active for custom words and sentences'
                                : 'ያልተቀዱና የተጻፉ ቃላት ከመስመር ውጭ ይሰማሉ (Offline Amharic TTS active)'),
                          );
                          break;
                        case TtsVoiceStatus.missingData:
                          statusTile = ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.warning_amber_rounded, color: Colors.orange),
                            title: Text(isEn
                                ? 'English voice data missing'
                                : 'የአማርኛ ድምፅ አልተጫነም (Voice data missing)'),
                            subtitle: Text(isEn
                                ? 'Download English voice data in Android TTS Settings'
                                : 'የተጻፉ ቃላትን ለመስማት የአንድሮይድ የአማርኛ ድምፅ ያውርዱ (Install via Android TTS Settings)'),
                          );
                          break;
                        case TtsVoiceStatus.networkRequired:
                          statusTile = ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.cloud_off, color: Colors.orange),
                            title: Text(isEn
                                ? 'Offline English voice required'
                                : 'ከመስመር ውጭ ድምፅ አልተገኘም (Offline voice required)'),
                            subtitle: Text(isEn
                                ? 'Cloud TTS disabled for offline privacy'
                                : 'የደመና ድምፅ በአካባቢያዊ ኤኤሲ ተከልክሏል (Cloud TTS disabled for privacy)'),
                          );
                          break;
                        case TtsVoiceStatus.notSupported:
                          statusTile = ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.cancel_outlined, color: Colors.red),
                            title: Text(isEn
                                ? 'English TTS not supported on device'
                                : 'በመሳሪያው አይደገፍም (Amharic not supported)'),
                            subtitle: Text(isEn
                                ? 'Device speech engine lacks English support'
                                : 'የመሳሪያው ድምፅ ሞተር አማርኛን አይደግፍም (Device engine lacks Amharic)'),
                          );
                          break;
                        case TtsVoiceStatus.unsupportedPlatform:
                        case TtsVoiceStatus.notInitialized:
                          statusTile = ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.info_outline, color: Colors.grey),
                            title: Text(isEn
                                ? 'English TTS Status'
                                : 'የአማርኛ ድምፅ ሁኔታ (Amharic TTS Status)'),
                            subtitle: const Text('በአንድሮይድ መሳሪያ ላይ ብቻ ይሰራል (Active on Android devices)'),
                          );
                          break;
                      }

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          statusTile,
                          const SizedBox(height: 6),
                          OutlinedButton.icon(
                            icon: const Icon(Icons.record_voice_over, size: 18),
                            label: const Text('የአንድሮይድ ድምፅ ቅንብሮች ክፈት (Open TTS Settings)'),
                            onPressed: () => ref.read(ttsServiceProvider).openTtsSettings(),
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),

          // 4. Backup & Kiosk Mode Section
          const _SectionHeader(title: 'የውሂብ ጥበቃና መቆለፊያ (Backup & Kiosk)'),
          Card(
            margin: const EdgeInsets.symmetric(vertical: 8),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.backup_outlined, color: Color(0xFF1E88E5)),
                  title: const Text('ውሂብ አስቀምጥ/ላክ (Backup / Export)'),
                  subtitle: const Text('ብጁ ቃላትንና አቀማመጦችን ያስቀምጡ'),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                  onTap: () => showBackupExportDialog(context, ref),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.settings_backup_restore, color: Color(0xFF43A047)),
                  title: const Text('ውሂብ አስመጣ (Restore / Import)'),
                  subtitle: const Text('የተቀመጠ የመጠባበቂያ ፋይል መልሰው ይጫኑ'),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                  onTap: () => showBackupImportDialog(context, ref),
                ),
                const Divider(height: 1),
                ListTile(
                  key: const Key('open_dedicated_mode_settings'),
                  leading: const Icon(Icons.lock_person_rounded, color: Color(0xFF1565C0)),
                  title: const Text('Dedicated Speech-Assistance Mode (Kiosk)'),
                  subtitle: const Text(
                      'Lock task / screen pinning, keep awake & 5s caregiver unlock'),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                  onTap: () => showDedicatedModeSettingsDialog(context, ref),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // 5. How to Use Section
          const _SectionHeader(title: 'የአጠቃቀም መመሪያ (How to Use)'),
          Card(
            margin: const EdgeInsets.symmetric(vertical: 8),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: const Padding(
              padding: EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _HelpItem(
                    step: '1',
                    titleAm: 'ቃላትን ይምረጡ',
                    titleEn: 'Build Sentences',
                    desc: 'ማንኛውንም ካርድ ሲጫኑ ቃሉ ወደ ላይኛው የአረፍተ ነገር ሳጥን ውስጥ ይገባል።',
                  ),
                  SizedBox(height: 12),
                  _HelpItem(
                    step: '2',
                    titleAm: 'አረፍተ ነገሩን ያንብቡ',
                    titleEn: 'Speak Out Aloud',
                    desc: 'የተሰራውን አረፍተ ነገር በሙሉ ድምፅ ለማሰማት "አንብብ (Speak)" የሚለውን ቁልፍ ይጫኑ።',
                  ),
                  SizedBox(height: 12),
                  _HelpItem(
                    step: '3',
                    titleAm: 'ፈጣን ምላሾች ይጠቀሙ',
                    titleEn: 'Quick Responses',
                    desc: 'ከላይ በስተቀኝ ያሉትን አዎ፣ አይ፣ እወዳለሁ፣ አልወድም ቁልፎች ለፈጣን ምላሽ ይጠቀሙ።',
                  ),
                  SizedBox(height: 12),
                  _HelpItem(
                    step: '4',
                    titleAm: 'ምድቦችን ይቀያይሩ',
                    titleEn: 'Navigate Categories',
                    desc: 'በግራ በኩል ያሉትን ዋና፣ ስሜቶች፣ ምግብ፣ ዕቃዎች፣ ሰዎች እና ሰላምታ ምድቦች ይምረጡ።',
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),

          // 5. About Section
          const _SectionHeader(title: 'ስለ መተግበሪያው (About)'),
          Card(
            margin: const EdgeInsets.symmetric(vertical: 8),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: const Padding(
              padding: EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Ethio AAC',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'ይህ መተግበሪያ መናገር ለማይችሉ ወይም አነስተኛ የመናገር ችሎታ ላላቸው ህጻናት የተዘጋጀ ከመስመር ውጭ (Offline) የሚሰራ የአማርኛ መግባቢያ መተግበሪያ ነው።\n\n'
                    'A specialized tablet-first AAC application designed for non-speaking and minimally speaking children in Ethiopia. Operates 100% offline with zero cloud dependency.',
                    style: TextStyle(fontSize: 14, height: 1.4, color: Colors.black87),
                  ),
                  SizedBox(height: 8),
                  Text('ስሪት (Version): 1.0.0 (Offline-First)',
                      style: TextStyle(color: Colors.grey, fontSize: 12)),
                ],
              ),
            ),
          ),
          Card(
            margin: const EdgeInsets.symmetric(vertical: 6),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: ListTile(
              leading: const Icon(Icons.person_outline_rounded,
                  color: Color(0xFF0288D1)),
              title: const Text(
                'ስለ አዘጋጁ (About Developer)',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: const Text('Habtemariam Delelew • github.com/habtshd'),
              trailing: const Icon(Icons.arrow_forward_ios, size: 16),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const AboutDeveloperPage(),
                  ),
                );
              },
            ),
          ),

          const SizedBox(height: 24),

          // 5b. Account & Security Section
          const _SectionHeader(title: 'መለያና ደህንነት (Account & Security)'),
          Card(
            margin: const EdgeInsets.symmetric(vertical: 8),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.verified_user_outlined,
                      color: Color(0xFF1565C0)),
                  title: Text(
                    trialState.name.isNotEmpty
                        ? trialState.name
                        : 'Registered User',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    '${trialState.phone} • '
                    '${trialState.synced ? "Synced to Neon" : "Offline (Pending Sync)"}',
                  ),
                ),
                deviceInfoAsync.when(
                  data: (info) => ListTile(
                    dense: true,
                    leading: const Icon(Icons.devices_outlined,
                        color: Color(0xFF0288D1)),
                    title: Text(info.deviceName),
                    subtitle: Text(
                      'Platform: ${info.platform} • ID: ${info.shortId}',
                    ),
                  ),
                  loading: () => const SizedBox.shrink(),
                  error: (_, __) => const SizedBox.shrink(),
                ),
                const Divider(height: 1),
                ListTile(
                  key: const Key('settings_change_pin_button'),
                  leading: const Icon(Icons.password_rounded,
                      color: Color(0xFF0288D1)),
                  title: const Text('PIN / የይለፍ ቃል ቀይር (Change PIN)'),
                  subtitle: Text(trialState.hasPin
                      ? 'የመግቢያ PIN ተዘጋጅቷል (Login PIN active)'
                      : 'PIN አልተዘጋጀም (Set a login PIN)'),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                  onTap: () async {
                    final newPin = await _showChangePinDialog(context);
                    if (newPin == null) return;
                    await ref.read(trialStateProvider.notifier).updatePin(newPin);
                    ref.read(syncServiceProvider).syncIfNeeded();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('PIN ተቀይሯል (Login PIN updated)'),
                        ),
                      );
                    }
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  key: const Key('settings_sign_out_button'),
                  leading: Icon(Icons.logout_rounded, color: Colors.orange.shade800),
                  title: const Text('ውጣ (Sign Out)'),
                  subtitle: const Text(
                    'ከመለያዎ ይውጡ (Sign out; offline re-login stays available)',
                  ),
                  onTap: () async {
                    await ref.read(trialStateProvider.notifier).signOut();
                    if (context.mounted && Navigator.of(context).canPop()) {
                      Navigator.of(context).pop();
                    }
                  },
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),

          // 6. Reset All Settings & Data Button (Red)
          Center(
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.red.shade700,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              icon: const Icon(Icons.restart_alt),
              label: const Text(
                'ሁሉንም ዳታና ቅንብሮች ዳግም አስጀምር\n(Reset All Settings and Data)',
                textAlign: TextAlign.center,
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              onPressed: () async {
                final confirm = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('ሁሉንም ዳግም ማስጀመር ይፈልጋሉ?'),
                    content: const Text(
                      'ይህ እርምጃ የተጨመሩ ብጁ ቃላትን እና የተቀየሩ ቅንብሮችን በሙሉ ያጠፋል። ይህን እርምጃ መመለስ አይቻልም።\n\n'
                      'Are you sure you want to reset all settings and custom vocabulary? This action cannot be undone.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('ተው (Cancel)'),
                      ),
                      FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: Colors.red),
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('አዎ፣ አጥፋ (Reset)'),
                      ),
                    ],
                  ),
                );

                if (confirm == true) {
                  await notifier.resetAll();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('ሁሉም ዳታ በተሳካ ሁኔታ ዳግም ተጀምሯል (Reset Complete)'),
                      ),
                    );
                  }
                }
              },
            ),
          ),

          const SizedBox(height: 32),
        ],
      ),
    );
  }
}

Future<String?> _showChangePinDialog(BuildContext context) async {
  final controller = TextEditingController();
  String? errorText;
  return showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocalState) => AlertDialog(
        title: const Text('PIN / የይለፍ ቃል ቀይር (Change PIN)'),
        content: TextField(
          controller: controller,
          obscureText: true,
          autofocus: true,
          decoration: InputDecoration(
            labelText: 'አዲስ PIN / የይለፍ ቃል',
            hintText: 'ቢያንስ 4 ቁምፊ',
            errorText: errorText,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('ተው (Cancel)'),
          ),
          FilledButton(
            onPressed: () {
              final val = controller.text.trim();
              if (!AuthSecurity.isValidPinOrPassword(val)) {
                setLocalState(() {
                  errorText =
                      'ቢያንስ ${AuthSecurity.minPinLength} ቁምፊ ያስገቡ (Min ${AuthSecurity.minPinLength} chars)';
                });
                return;
              }
              Navigator.pop(ctx, val);
            },
            child: const Text('አስቀምጥ (Save)'),
          ),
        ],
      ),
    ),
  );
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 2),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.bold,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }
}

class _HelpItem extends StatelessWidget {
  const _HelpItem({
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
          radius: 14,
          backgroundColor: Theme.of(context).colorScheme.primary,
          child: Text(step,
              style: const TextStyle(
                  color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('$titleAm ($titleEn)',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
              const SizedBox(height: 2),
              Text(desc, style: const TextStyle(fontSize: 13, color: Colors.black87)),
            ],
          ),
        ),
      ],
    );
  }
}
