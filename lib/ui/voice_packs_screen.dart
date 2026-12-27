import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/voice_pack_service.dart';
import '../services/voice_pack_store.dart';
import '../providers.dart';
import 'pro_subscription_page.dart';
import 'communicator_widgets.dart';

/// Returns `true` if the male voice pack for [lang] is ready (or on web).
/// Otherwise prompts the user to download it from [VoicePacksScreen] or
/// switch back to female, and returns whether the pack is now downloaded.
Future<bool> ensureMaleVoicePackOrPrompt(
  BuildContext context,
  WidgetRef ref,
  String lang,
) async {
  if (kIsWeb) return true;
  final packId = '${lang}_male';
  if (await isVoicePackDownloaded(packId)) return true;
  if (!context.mounted) return false;

  String t(String en, String am, String om, String ti) => switch (lang) {
        'am' => am,
        'om' => om,
        'ti' => ti,
        _ => en,
      };

  final downloadNow = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(
        t(
          'Download Male Voice',
          'የወንድ ድምፅ ያውርዱ',
          'Sagalee Dhiiraa Buufadhu',
          'ናይ ወዲ ድምፂ ኣውርዱ',
        ),
      ),
      content: Text(
        t(
          'The male voice pack is not downloaded yet. Download it now to use the male voice.',
          'የወንድ ድምፅ ጥቅል ገና አልወረደም። የወንድ ድምፅ ለመጠቀም አሁን ያውርዱት።',
          'Kuusaan sagalee dhiiraa amma hin buufamne. Sagalee dhiiraa fayyadamuuf amma buufadhaa.',
          'ጥቕሊ ድምፂ ወዲ ገና ኣይወረደን። ናይ ወዲ ድምፂ ንምጥቃም ሕጂ ኣውርዱዎ።',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(
            t(
              'Use Female',
              'የሴት ድምፅ ተጠቀም',
              'Dubartii fayyadami',
              'ናይ ሰበይቲ ተጠቐም',
            ),
          ),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(
            t(
              'Download',
              'አውርድ',
              'Buufadhu',
              'ኣውርድ',
            ),
          ),
        ),
      ],
    ),
  );

  if (downloadNow == true && context.mounted) {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const VoicePacksScreen(),
      ),
    );
    if (await isVoicePackDownloaded(packId)) return true;
  }

  await ref.read(settingsProvider.notifier).setVoiceGender('female');
  return false;
}

/// Manage downloadable PRO voice packs for both APK and Web.
///
/// Amharic female clips stay bundled inside the app (free tier, offline).
/// All other languages and male voices can be downloaded once by PRO
/// subscribers and then played offline.
class VoicePacksScreen extends ConsumerStatefulWidget {
  const VoicePacksScreen({super.key, this.service});

  final VoicePackService? service;

  @override
  ConsumerState<VoicePacksScreen> createState() => _VoicePacksScreenState();
}

class _VoicePacksScreenState extends ConsumerState<VoicePacksScreen> {
  late final VoicePackService _service = widget.service ?? ref.read(voicePackServiceProvider);

  List<VoicePackInfo> _packs = const [];
  bool _loading = true;
  String? _error;
  final Map<String, VoicePackProgress> _progress = {};
  final Map<String, CancelToken> _cancels = {};
  final Set<String> _downloaded = {};
  final Set<String> _updates = {};

  @override
  void initState() {
    super.initState();
    _loadCatalog();
  }

  @override
  void dispose() {
    for (final c in _cancels.values) {
      c.cancel();
    }
    super.dispose();
  }

  String _text(String en, String am, String om, String ti) =>
      switch (kUiLanguage) {
        'am' => am,
        'om' => om,
        'ti' => ti,
        _ => en,
      };

  Future<void> _loadCatalog() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final packs = await _service.fetchCatalog();
      final saved = <String>[];
      final outdated = <String>[];
      for (final pack in packs) {
        final version = await downloadedVoicePackVersion(pack.id);
        if (version == null) continue;
        saved.add(pack.id);
        if (version != pack.version) outdated.add(pack.id);
      }
      if (!mounted) return;
      setState(() {
        _downloaded
          ..clear()
          ..addAll(saved);
        _updates
          ..clear()
          ..addAll(outdated);
        _packs = packs;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      // 404 / 503: no packs are published yet, which is not an error to show.
      final status = e is DioException ? e.response?.statusCode : null;
      setState(() {
        _error = status == 404 || status == 503
            ? null
            : _text(
                'Could not load voice packs. Check your internet and pull down to try again.',
                'የድምፅ ጥቅሎችን መጫን አልተቻለም። ኢንተርኔትዎን ያረጋግጡና ወደ ታች በመሳብ እንደገና ይሞክሩ።',
                'Kuusaa sagalee fe\'uun hin danda\'amne. Interneetii keessan ilaalaa irra deebi\'aa yaalaa.',
                'ጥቕልታት ድምፂ ምጽዓን ኣይተኻእለን። ኢንተርኔትኩም ኣረጋግጹ እሞ እንደገና ፈትኑ።');
        _loading = false;
      });
    }
  }

  Future<void> _download(VoicePackInfo pack) async {
    final cancel = CancelToken();
    setState(() {
      _cancels[pack.id] = cancel;
      _progress[pack.id] = VoicePackProgress(
        completedFiles: 0,
        totalFiles: pack.fileCount,
        downloadedBytes: 0,
        totalBytes: pack.totalBytes,
      );
      _error = null;
    });
    try {
      await _service.downloadPack(
        pack.id,
        cancelToken: cancel,
        onProgress: (p) {
          if (!mounted) return;
          setState(() => _progress[pack.id] = p);
        },
      );
      if (!mounted) return;
      if (!cancel.isCancelled) {
        setState(() {
          _downloaded.add(pack.id);
          _updates.remove(pack.id);
          _cancels.remove(pack.id);
          _progress.remove(pack.id);
        });
        ref.invalidate(voicePackUpdatesProvider);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _cancels.remove(pack.id);
        _progress.remove(pack.id);
        if (!cancel.isCancelled) {
          _error = e is DioException && e.response?.statusCode == 403
              ? _text(
                  'This voice pack needs PRO.',
                  'ይህ የድምፅ ጥቅል PRO ያስፈልገዋል።',
                  'Kuusaan sagalee kun PRO barbaada.',
                  'እዚ ጥቕል ድምፂ PRO የድልዮ።')
              : _text(
                  'Download failed. Check your internet and try again.',
                  'ማውረድ አልተሳካም። ኢንተርኔትዎን ያረጋግጡና እንደገና ይሞክሩ።',
                  'Buusuun hin milkoofne. Interneetii keessan ilaalaa irra deebi\'aa yaalaa.',
                  'ምውራድ ኣይተዓወተን። ኢንተርኔትኩም ኣረጋግጹ እሞ እንደገና ፈትኑ።');
        }
      });
    }
  }

  void _cancel(String packId) {
    _cancels[packId]?.cancel();
    setState(() {
      _cancels.remove(packId);
      _progress.remove(packId);
    });
  }

  Future<void> _remove(VoicePackInfo pack) async {
    await _service.removePack(pack.id);
    if (!mounted) return;
    setState(() {
      _downloaded.remove(pack.id);
      _updates.remove(pack.id);
    });
    ref.invalidate(voicePackUpdatesProvider);
  }

  @override
  Widget build(BuildContext context) {
    const lang = kUiLanguage;
    final isPro = ref.watch(subscriptionProvider).hasAllVoices;

    String t(String en, String am, String om, String ti) => switch (lang) {
          'am' => am,
          'om' => om,
          'ti' => ti,
          _ => en,
        };

    return Scaffold(
      appBar: AppBar(
        title: Text(
          t('Voice Packs', 'የድምፅ ጥቅሎች', 'Kuusaa Sagalee', 'ጥቕልታት ድምፂ'),
          style: const TextStyle(fontFamily: 'Menbere', fontWeight: FontWeight.w700),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _loadCatalog,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: ListTile(
                leading: const Icon(Icons.offline_pin_rounded, color: Colors.green),
                title: Text(
                  t(
                    'Amharic Female (Included)',
                    'አማርኛ ሴት (ተካትቷል)',
                    'Amaariffa Dubartii (Dabalameera)',
                    'ኣምሓርኛ ሴት (ዝተካተተ)',
                  ),
                  style: const TextStyle(fontFamily: 'Menbere', fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  t(
                    'Always available offline on the free plan.',
                    'በነፃ እቅድ ላይ ሁልጊዜ ያለ ኢንተርኔት ይሰራል።',
                    'Karoora bilisaa irratti yeroo hunda interneetii malee hojjeta.',
                    'ኣብ ነፃ መደብ ኩሉ ግዜ ብዘይ ኢንተርኔት ይሰርሕ።',
                  ),
                  style: const TextStyle(fontFamily: 'Menbere'),
                ),
              ),
            ),
            if (!isPro) ...[
              const SizedBox(height: 12),
              Card(
                color: Colors.amber.shade50,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t(
                          'Upgrade to PRO to download more voices & languages',
                          'ተጨማሪ ድምፆችን እና ቋንቋዎችን ለማውረድ ወደ PRO ያሻሽሉ',
                          'Sagalee fi afaan dabalataa buusuuf gara PRO ol-guddisaa',
                          'ተወሳኺ ድምፅታትን ቋንቋታትን ንምውራድ ናብ PRO ኣመሓይሽ',
                        ),
                        style: const TextStyle(
                          fontFamily: 'Menbere',
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 48,
                        child: FilledButton.icon(
                          icon: const Icon(Icons.workspace_premium_rounded),
                          label: Text(
                            t('Upgrade to PRO', 'ወደ PRO ያሻሽሉ', 'Gara PRO ol-guddisi', 'ናብ PRO ኣመሓይሽ'),
                            style: const TextStyle(fontFamily: 'Menbere'),
                          ),
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => const ProSubscriptionPage()),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Card(
                color: Colors.red.shade50,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    _error!,
                    style: TextStyle(fontFamily: 'Menbere', color: Colors.red.shade900),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_packs.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: Text(
                    t(
                      'No downloadable packs available right now.',
                      'በአሁኑ ጊዜ የሚወርዱ ጥቅሎች የሉም።',
                      'Amma kuusaan buufamu hin jiru.',
                      'ሕጂ ዝወርዱ ጥቕልታት የለዉን።',
                    ),
                    style: const TextStyle(fontFamily: 'Menbere'),
                  ),
                ),
              )
            else
              ..._packs.map((pack) => _buildPackTile(pack, isPro, t)),
          ],
        ),
      ),
    );
  }

  Widget _buildPackTile(
    VoicePackInfo pack,
    bool isPro,
    String Function(String, String, String, String) t,
  ) {
    final active = _progress[pack.id];
    final isDownloading = active != null;
    final isDone = _downloaded.contains(pack.id);
    final sizeLabel = '${pack.sizeMb.toStringAsFixed(1)} MB • ${pack.fileCount} clips';

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  pack.gender == 'male' ? Icons.record_voice_over : Icons.voice_chat,
                  size: 28,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        pack.label,
                        style: const TextStyle(
                          fontFamily: 'Menbere',
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        sizeLabel,
                        style: const TextStyle(fontFamily: 'Menbere', fontSize: 13),
                      ),
                    ],
                  ),
                ),
                if (!isPro)
                  TextButton.icon(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              ProSubscriptionPage(requestedFeature: pack.label),
                        ),
                      );
                    },
                    icon: const Icon(Icons.lock_rounded, color: Colors.amber, size: 18),
                    label: Text(
                      isDone
                          ? t('PRO Required', 'PRO ያስፈልጋል', 'PRO Barbaada', 'PRO የድልዮ')
                          : 'PRO',
                      style: const TextStyle(
                        fontFamily: 'Menbere',
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  )
                else ...[
                  IconButton(
                    key: Key('voice_pack_test_${pack.id}'),
                    icon: const Icon(Icons.volume_up_rounded),
                    tooltip: t('Test Voice', 'ድምፅ ሞክር', 'Sagalee Yaali', 'ድምፂ ፈትን'),
                    onPressed: () => ref
                        .read(audioServiceProvider)
                        .playVoiceSample(
                          languageOverride: pack.lang,
                          genderOverride: pack.gender,
                        ),
                  ),
                  if (isDownloading)
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      tooltip: t('Cancel', 'ሰርዝ', 'Haqi', 'ሰርዝ'),
                      onPressed: () => _cancel(pack.id),
                    )
                  else if (isDone)
                    IconButton(
                      icon: const Icon(Icons.delete_outline_rounded),
                      tooltip: t('Delete', 'አጥፋ', 'Haqi', 'ሰርዝ'),
                      onPressed: () => _remove(pack),
                    )
                  else
                    SizedBox(
                      height: 44,
                      child: FilledButton.icon(
                        icon: const Icon(Icons.download_rounded, size: 18),
                        label: Text(
                          t('Download', 'አውርድ', 'Buusi', 'ኣውርድ'),
                          style: const TextStyle(fontFamily: 'Menbere'),
                        ),
                        onPressed: () => _download(pack),
                      ),
                    ),
                ],
              ],
            ),
            if (isPro && !isDownloading && _updates.contains(pack.id)) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  const SoundUpdateMark(),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      t('New sounds available', 'አዲስ ድምፆች አሉ',
                          'Sagaleewwan haaraan jiru', 'ሓደስቲ ድምፅታት ኣለዉ'),
                      style: const TextStyle(
                        fontFamily: 'Menbere',
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    height: 48,
                    child: FilledButton.icon(
                      key: Key('voice_pack_update_${pack.id}'),
                      icon: const Icon(Icons.sync_rounded, size: 18),
                      label: Text(
                        t('Update', 'አዘምን', 'Haaromsi', 'ኣሐድስ'),
                        style: const TextStyle(fontFamily: 'Menbere'),
                      ),
                      onPressed: () => _download(pack),
                    ),
                  ),
                ],
              ),
            ],
            if (isDownloading) ...[
              const SizedBox(height: 10),
              LinearProgressIndicator(value: active.fraction),
              const SizedBox(height: 4),
              Text(
                '${active.completedFiles} / ${active.totalFiles}',
                style: const TextStyle(fontFamily: 'Menbere', fontSize: 12),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
