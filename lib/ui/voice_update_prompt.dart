import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import '../services/voice_pack_service.dart';
import 'communicator_widgets.dart';

/// Remembers which published sounds the user was already told about.
const String kVoiceUpdateNotifiedSetting = 'voice_update_notified';

bool _checking = false;

/// Tells the user once that downloaded voice packs have newer sounds.
///
/// Each published version is announced one time; "Later" keeps only the update
/// icon. The dialog can always be dismissed because the app is a user's voice.
Future<void> maybeShowVoiceUpdatePrompt(
  BuildContext context,
  WidgetRef ref,
  Set<String> packIds,
) async {
  if (packIds.isEmpty || _checking) return;
  _checking = true;
  try {
    final repo = ref.read(repositoryProvider);
    final downloads = ref.read(voicePackDownloadsProvider.notifier);
    final packs = (await ref.read(voicePackServiceProvider).fetchCatalog())
        .where((p) => packIds.contains(p.id))
        .toList()
      ..sort((a, b) => a.id.compareTo(b.id));
    if (packs.isEmpty) return;
    final told =
        ((await repo.getSetting(kVoiceUpdateNotifiedSetting)) ?? '').split(',');
    final current = [for (final p in packs) '${p.id}:${p.version}'];
    if (current.every(told.contains)) return;
    // Not over another page or dialog; it is offered again on the next check.
    if (!context.mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) {
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    await repo.saveSetting(kVoiceUpdateNotifiedSetting, current.join(','));
    if (!context.mounted) return;
    final update = await showDialog<bool>(
      context: context,
      builder: (ctx) => _VoiceUpdateDialog(packs: packs),
    );
    if (update != true) return;
    // Keeps downloading while the user goes on using the app.
    for (final pack in packs) {
      downloads.startDownload(pack);
    }
    messenger.showSnackBar(SnackBar(
      content: Text(_text(
        'Downloading the new voices. You can keep using the app.',
        'አዲሶቹ ድምፆች እየወረዱ ነው። መተግበሪያውን መጠቀም ይችላሉ።',
        'Sagaleewwan haaraan buufamaa jiru. Appii fayyadamuu dandeessu.',
        'እቶም ሓደስቲ ድምፅታት ይወርዱ ኣለዉ። ነቲ መተግበሪ ክትጥቀሙ ትኽእሉ።',
      )),
    ));
  } catch (_) {
    // Offline: the next check offers it again.
  } finally {
    _checking = false;
  }
}

String _text(String en, String am, String om, String ti) =>
    switch (kUiLanguage) { 'am' => am, 'om' => om, 'ti' => ti, _ => en };

class _VoiceUpdateDialog extends StatelessWidget {
  const _VoiceUpdateDialog({required this.packs});

  final List<VoicePackInfo> packs;

  @override
  Widget build(BuildContext context) {
    const buttonSize = Size(120, 56);
    return AlertDialog(
      key: const Key('voice_update_dialog'),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      icon: const Icon(Icons.record_voice_over_rounded, size: 32),
      title: Text(
        _text('New voices are ready', 'አዲስ ድምፆች አሉ',
            'Sagaleewwan haaraan jiru', 'ሓደስቲ ድምፅታት ኣለዉ'),
        textAlign: TextAlign.center,
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _text(
              'Some sounds you downloaded were improved. Only the changed sounds are downloaded.',
              'ያወረዷቸው አንዳንድ ድምፆች ተሻሽለዋል። የሚወርዱት የተቀየሩት ብቻ ናቸው።',
              'Sagaleewwan buufattan tokko tokko fooyya\'aniiru. Kan jijjiiraman qofatu buufama.',
              'ገለ ካብቶም ዘውረድክምዎም ድምፅታት ተመሓይሾም። ዝወርዱ እቶም ዝተቐየሩ ጥራይ እዮም።',
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          for (final p in packs)
            Text(p.label, style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        TextButton(
          key: const Key('voice_update_later'),
          style: TextButton.styleFrom(minimumSize: buttonSize),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(_text('Later', 'በኋላ', 'Booda', 'ድሓር')),
        ),
        FilledButton(
          key: const Key('voice_update_now'),
          style: FilledButton.styleFrom(minimumSize: buttonSize),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(_text('Update', 'አዘምን', 'Haaromsi', 'ኣሐድስ')),
        ),
      ],
    );
  }
}
