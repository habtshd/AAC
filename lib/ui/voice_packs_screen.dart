import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import '../services/voice_pack_service.dart';
import '../services/voice_pack_store.dart';
import 'communicator_widgets.dart';
import 'pro_subscription_page.dart';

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
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      icon: Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          color: const Color(0xFFEFF6FF),
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Icon(
          Icons.graphic_eq_rounded,
          color: Color(0xFF2563EB),
          size: 28,
        ),
      ),
      title: Text(
        t(
          'Download Male Voice',
          'የወንድ ድምፅ ያውርዱ',
          'Sagalee Dhiiraa Buufadhu',
          'ናይ ወዲ ድምፂ ኣውርዱ',
        ),
        style: const TextStyle(
          fontFamily: 'Menbere',
          fontWeight: FontWeight.w700,
          fontSize: 18,
        ),
        textAlign: TextAlign.center,
      ),
      content: Text(
        t(
          'The male voice pack is not downloaded yet. Download it now to use the male voice offline.',
          'የወንድ ድምፅ ጥቅል ገና አልወረደም። የወንድ ድምፅ ያለ ኢንተርኔት ለመጠቀም አሁን ያውርዱት።',
          'Kuusaan sagalee dhiiraa amma hin buufamne. Sagalee dhiiraa interneetii malee fayyadamuuf amma buufadhaa.',
          'ጥቕሊ ድምፂ ወዲ ገና ኣይወረደን። ናይ ወዲ ድምፂ ብዘይ ኢንተርኔት ንምጥቃም ሕጂ ኣውርዱዎ።',
        ),
        style: const TextStyle(fontFamily: 'Menbere', height: 1.45),
        textAlign: TextAlign.center,
      ),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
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
            style: const TextStyle(fontFamily: 'Menbere'),
          ),
        ),
        SizedBox(
          height: 44,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF2563EB),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: const Icon(Icons.download_rounded, size: 18),
            onPressed: () => Navigator.of(ctx).pop(true),
            label: Text(
              t('Download', 'አውርድ', 'Buufadhu', 'ኣውርድ'),
              style: const TextStyle(
                fontFamily: 'Menbere',
                fontWeight: FontWeight.w700,
              ),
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
  late final VoicePackService _service =
      widget.service ?? ref.read(voicePackServiceProvider);

  List<VoicePackInfo> _packs = const [];
  bool _loading = true;
  String? _error;
  final Set<String> _downloaded = {};
  final Set<String> _updates = {};
  final Set<String> _logShowOnlyUpdated = {};

  static const _autoRetryDelays = [Duration(seconds: 2), Duration(seconds: 4)];
  static const _uiInterval = Duration(milliseconds: 100);

  /// Download state on screen; trails [_latest] by at most [_uiInterval].
  late VoicePackDownloadsState _downloads;
  late VoicePackDownloadsState _latest;
  Timer? _uiTimer;

  /// Automatic resumes already used per pack, and the ones waiting to start.
  final Map<String, int> _autoRetries = {};
  final Map<String, Timer> _retryTimers = {};

  /// Progress kept on screen while a pack waits to start or resume.
  final Map<String, VoicePackProgress> _held = {};

  final Set<String> _starting = {};
  final Map<String, Future<void>> _runs = {};

  @override
  void initState() {
    super.initState();
    _downloads = _latest = ref.read(voicePackDownloadsProvider);
    ref.listenManual<VoicePackDownloadsState>(
      voicePackDownloadsProvider,
      _onDownloadsChanged,
    );
    _loadCatalog();
  }

  @override
  void dispose() {
    _uiTimer?.cancel();
    for (final timer in _retryTimers.values) {
      timer.cancel();
    }
    super.dispose();
  }

  void _onDownloadsChanged(
    VoicePackDownloadsState? prev,
    VoicePackDownloadsState next,
  ) {
    final before = prev ?? _latest;
    _latest = next;

    for (final MapEntry(key: id, value: error) in next.errors.entries) {
      if (identical(before.errors[id], error)) continue;
      debugPrint('Voice pack $id download failed: $error');
      _scheduleAutoRetry(id, error, before.progress[id]);
    }
    for (final id in before.progress.keys) {
      if (next.progress.containsKey(id) || next.errors.containsKey(id)) {
        continue;
      }
      _held.remove(id);
      _autoRetries.remove(id);
    }
    if (before.completedVersion != next.completedVersion) {
      _refreshLocalStatuses();
    }

    // Clips finish many times a second: only plain progress is throttled.
    final onlyProgress = !identical(before.progress, next.progress) &&
        identical(before.errors, next.errors) &&
        before.completedVersion == next.completedVersion &&
        before.progress.length == next.progress.length &&
        before.progress.keys.every(next.progress.containsKey);
    if (onlyProgress) {
      _uiTimer ??= Timer(_uiInterval, _showLatest);
    } else {
      _showLatest();
    }
  }

  void _showLatest() {
    _uiTimer?.cancel();
    _uiTimer = null;
    if (mounted) setState(() => _downloads = _latest);
  }

  void _scheduleAutoRetry(String id, Object error, VoicePackProgress? last) {
    final used = _autoRetries[id] ?? 0;
    final pack = _packs.where((p) => p.id == id).firstOrNull;
    if (pack == null ||
        used >= _autoRetryDelays.length ||
        !_isTransient(error)) {
      _held.remove(id);
      _autoRetries.remove(id);
      return;
    }
    _autoRetries[id] = used + 1;
    final held = _held[id];
    if (last != null &&
        (held == null || last.completedFiles >= held.completedFiles)) {
      _held[id] = last;
    }
    _retryTimers[id]?.cancel();
    _retryTimers[id] = Timer(_autoRetryDelays[used], () {
      _retryTimers.remove(id);
      if (!mounted) return;
      if (identical(_latest.errors[id], error)) {
        _start(pack);
      } else {
        setState(() => _held.remove(id));
      }
    });
  }

  /// What the pack's card shows. A resumed download first re-checks the clips
  /// it already has, so the bar stays put until it gets past them.
  VoicePackProgress? _shownProgress(String id) {
    final active = _downloads.progress[id];
    final held = _held[id];
    if (active == null || held == null) return active ?? held;
    return active.completedFiles >= held.completedFiles ? active : held;
  }

  Future<void> _refreshLocalStatuses() async {
    if (_packs.isEmpty) return;
    final saved = <String>[];
    final outdated = <String>[];
    for (final pack in _packs) {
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
    });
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
      _updates.clear();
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
      debugPrint('Voice pack catalog failed: $e');
      if (!mounted) return;
      final status = e is DioException ? e.response?.statusCode : null;
      setState(() {
        _error = status == 404 || status == 503
            ? null
            : _text(
                'Could not load voice packs. Check your internet and try again.',
                'የድምፅ ጥቅሎችን መጫን አልተቻለም። ኢንተርኔትዎን ያረጋግጡና እንደገና ይሞክሩ።',
                'Kuusaa sagalee fe\'uun hin danda\'amne. Interneetii keessan ilaalaa irra deebi\'aa yaalaa.',
                'ጥቕልታት ድምፂ ምጽዓን ኣይተኻእለን። ኢንተርኔትኩም ኣረጋግጹ እሞ እንደገና ፈትኑ።',
              );
        _loading = false;
      });
    }
  }

  Future<void> _download(VoicePackInfo pack) async {
    final id = pack.id;
    if (_starting.contains(id) ||
        _held.containsKey(id) ||
        _latest.isDownloading(id)) {
      return;
    }
    setState(() => _error = null);
    _autoRetries.remove(id);

    // A cancelled run still winding down would clear the new run's state.
    final previous = _runs[id];
    if (previous != null) {
      _starting.add(id);
      setState(() {
        _held[id] = VoicePackProgress(
          completedFiles: 0,
          totalFiles: pack.fileCount,
          downloadedBytes: 0,
          totalBytes: pack.totalBytes,
        );
      });
      await previous;
      if (!mounted || !_starting.remove(id)) return;
    }
    _start(pack);
  }

  void _start(VoicePackInfo pack) {
    late final Future<void> run;
    run = ref
        .read(voicePackDownloadsProvider.notifier)
        .startDownload(pack, serviceOverride: widget.service)
        .whenComplete(() {
      if (identical(_runs[pack.id], run)) _runs.remove(pack.id);
    });
    _runs[pack.id] = run;
  }

  Future<void> _retryFailed() async {
    if (_error != null || _packs.isEmpty) {
      await _loadCatalog();
      if (!mounted || _error != null || _packs.isEmpty) return;
    }
    final failed =
        _packs.where((p) => _latest.errors.containsKey(p.id)).toList();
    if (failed.isEmpty) {
      ref.read(voicePackDownloadsProvider.notifier).clearErrors();
      return;
    }
    for (final pack in failed) {
      _download(pack);
    }
  }

  static bool _isSaveFailure(Object e) {
    if (e is StateError) return e.message.startsWith('Could not save');
    // dart:io file errors, matched by name because this page also runs on web.
    return RegExp(r'^(FileSystem|Path\w+|MissingPlatformDirectory)Exception')
        .hasMatch(e.toString());
  }

  static bool _isConnectionProblem(Object e) =>
      e is TimeoutException ||
      (e is DioException &&
          (e.response?.statusCode == null || e.response?.statusCode == 408));

  /// Failures worth resuming without asking the user.
  static bool _isTransient(Object e) {
    if (_isSaveFailure(e)) return false;
    if (e is DioException) {
      if (e.type == DioExceptionType.cancel ||
          e.type == DioExceptionType.badCertificate) {
        return false;
      }
      final status = e.response?.statusCode;
      return _isConnectionProblem(e) ||
          status == 429 ||
          (status != null && status >= 500);
    }
    return e is TimeoutException || e is StateError;
  }

  /// A plain message for the user; the real error goes to the debug log.
  String _describeDownloadError(Object e) {
    final status = e is DioException ? e.response?.statusCode : null;
    if (status == 401) {
      return _text(
        'Your session expired. Please sign in again and retry.',
        'መግቢያዎ ጊዜው አልፏል። እባክዎ እንደገና ይግቡና ይሞክሩ።',
        'Yeroon seenaa keessanii dhumeera. Irra deebi\'aa seenaa yaalaa.',
        'እቲ መእተዊ ግዚኡ ሓሊፉ። በጃኹም እንደገና እተዉ እሞ ፈትኑ።',
      );
    }
    if (status == 403) {
      return _text(
        'This voice pack needs PRO.',
        'ይህ የድምፅ ጥቅል PRO ያስፈልገዋል።',
        'Kuusaan sagalee kun PRO barbaada.',
        'እዚ ጥቕል ድምፂ PRO የድልዮ።',
      );
    }
    if (_isSaveFailure(e)) {
      return _text(
        'Could not save the sounds. Your storage may be full. Free some space and retry.',
        'ድምፆቹን ማስቀመጥ አልተቻለም። ማከማቻዎ ሞልቶ ሊሆን ይችላል። ቦታ ያስለቅቁና እንደገና ይሞክሩ።',
        'Sagaleewwan olkaa\'uun hin danda\'amne. Kuusaan keessan guutee ta\'uu danda\'a. Bakka banaatii irra deebi\'aa yaalaa.',
        'ነቶም ድምፅታት ምዕቃብ ኣይተኻእለን። መኽዘንኩም መሊኡ ክኸውን ይኽእል። ቦታ ኣልቅቑ እሞ እንደገና ፈትኑ።',
      );
    }
    if (_isConnectionProblem(e)) {
      return _text(
        'Connection problem. Downloaded sounds are kept. Check your internet and retry to continue.',
        'የግንኙነት ችግር አለ። የወረዱት ድምፆች ተቀምጠዋል። ኢንተርኔትዎን ያረጋግጡና ለመቀጠል እንደገና ይሞክሩ።',
        'Rakkoon quunnamtii jira. Sagaleewwan buufaman olkaa\'amaniiru. Interneetii keessan ilaalaatii itti fufuuf irra deebi\'aa yaalaa.',
        'ናይ ርክብ ፀገም ኣሎ። ዝወረዱ ድምፅታት ተዓቂቦም ኣለዉ። ኢንተርኔትኩም ኣረጋግጹ እሞ ንምቕፃል እንደገና ፈትኑ።',
      );
    }
    return _text(
      'The server has a problem right now. Please retry in a little while.',
      'ሰርቨሩ አሁን ችግር አጋጥሞታል። እባክዎ ከጥቂት ጊዜ በኋላ እንደገና ይሞክሩ።',
      'Sarvarri amma rakkoo qaba. Maaloo yeroo muraasa booda irra deebi\'aa yaalaa.',
      'ሰርቨር ሕጂ ፀገም ኣጋጢምዎ ኣሎ። በጃኹም ድሕሪ ቁሩብ ግዜ እንደገና ፈትኑ።',
    );
  }

  void _cancel(String packId) {
    _retryTimers.remove(packId)?.cancel();
    _autoRetries.remove(packId);
    _starting.remove(packId);
    setState(() => _held.remove(packId));
    ref.read(voicePackDownloadsProvider.notifier).cancelDownload(packId);
  }

  ({Color fg, Color bg, String shortCode}) _langStyle(String langCode, bool hc) {
    if (hc) {
      return (
        fg: Colors.white,
        bg: const Color(0xFF262626),
        shortCode: langCode.toUpperCase(),
      );
    }
    return switch (langCode) {
      'am' => (
          fg: const Color(0xFF047857),
          bg: const Color(0xFFECFDF5),
          shortCode: 'አማ',
        ),
      'om' => (
          fg: const Color(0xFF1D4ED8),
          bg: const Color(0xFFEFF6FF),
          shortCode: 'OM',
        ),
      'ti' => (
          fg: const Color(0xFF6D28D9),
          bg: const Color(0xFFF5F3FF),
          shortCode: 'ትግ',
        ),
      _ => (
          fg: const Color(0xFF4338CA),
          bg: const Color(0xFFEEF2FF),
          shortCode: 'EN',
        ),
    };
  }

  String _formatMb(int bytes) => (bytes / (1024 * 1024)).toStringAsFixed(1);

  @override
  Widget build(BuildContext context) {
    const lang = kUiLanguage;
    final hc = ref.watch(settingsProvider).highContrast;
    final isPro = ref.watch(subscriptionProvider).hasAllVoices;
    final downloads = _downloads;
    // A pack waiting to resume by itself is not a failure yet.
    final failure = downloads.errors.entries
        .where((e) => !_held.containsKey(e.key))
        .firstOrNull;
    final activeError = _error ??
        (failure == null ? null : _describeDownloadError(failure.value));

    final bg = hc ? Colors.black : const Color(0xFFF3F6FB);
    final surface = hc ? const Color(0xFF121212) : Colors.white;
    final textColor = hc ? Colors.white : const Color(0xFF0F172A);
    final muted = hc ? Colors.white70 : const Color(0xFF64748B);
    final borderColor = hc ? Colors.white38 : const Color(0xFFE2E8F0);
    final accent = hc ? Colors.white : const Color(0xFF2563EB);
    final onAccent = hc ? Colors.black : Colors.white;

    String t(String en, String am, String om, String ti) => switch (lang) {
          'am' => am,
          'om' => om,
          'ti' => ti,
          _ => en,
        };

    final downloadedCount = _downloaded.length + 1; // +1 for bundled Amharic Female
    final totalCount = _packs.length + 1;

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: borderColor),
        ),
        title: Text(
          t('Voice Packs', 'የድምፅ ጥቅሎች', 'Kuusaa Sagalee', 'ጥቕልታት ድምፂ'),
          style: TextStyle(
            fontFamily: 'Menbere',
            fontWeight: FontWeight.w700,
            color: textColor,
          ),
        ),
        actions: [
          IconButton(
            tooltip: t('Refresh', 'አድስ', 'Haaromsi', 'ኣሐድስ'),
            onPressed: _loading ? null : _loadCatalog,
            icon: Icon(Icons.refresh_rounded, color: textColor),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadCatalog,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
          children: [
            // Summary header card for bundled free pack
            _buildIncludedCard(
              hc: hc,
              surface: surface,
              textColor: textColor,
              muted: muted,
              borderColor: borderColor,
              downloadedCount: downloadedCount,
              totalCount: totalCount,
              t: t,
            ),

            if (!isPro) ...[
              const SizedBox(height: 14),
              _buildProBanner(hc: hc, t: t),
            ],

            if (activeError != null) ...[
              const SizedBox(height: 14),
              _buildErrorBanner(
                message: activeError,
                hc: hc,
                t: t,
                onRetry: _retryFailed,
              ),
            ],

            if (!_loading && _packs.isNotEmpty) ...[
              const SizedBox(height: 20),
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 10),
                child: Row(
                  children: [
                    Text(
                      t(
                        'AVAILABLE VOICE PACKS',
                        'የሚገኙ የድምፅ ጥቅሎች',
                        'KUUSAA SAGALEE JIRAN',
                        'ዝርከቡ ጥቕልታት ድምፂ',
                      ),
                      style: TextStyle(
                        fontFamily: 'Menbere',
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                        color: muted,
                      ),
                    ),
                    const Spacer(),
                    if (_updates.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: hc
                              ? Colors.white24
                              : const Color(0xFFFEF3C7),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          t(
                            '${_updates.length} update${_updates.length == 1 ? '' : 's'}',
                            '${_updates.length} ማሻሻያ',
                            'Haaromsa ${_updates.length}',
                            '${_updates.length} ምሕዳስ',
                          ),
                          style: TextStyle(
                            fontFamily: 'Menbere',
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: hc
                                ? Colors.white
                                : const Color(0xFFB45309),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],

            if (_loading)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 48),
                child: Column(
                  children: [
                    SizedBox(
                      width: 32,
                      height: 32,
                      child: CircularProgressIndicator(
                        strokeWidth: 3,
                        color: accent,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      t(
                        'Loading voice packs…',
                        'የድምፅ ጥቅሎች በመጫን ላይ…',
                        'Kuusaa sagalee fe\'aa jira…',
                        'ጥቕልታት ድምፂ ይጽዓን ኣሎ…',
                      ),
                      style: TextStyle(
                        fontFamily: 'Menbere',
                        fontSize: 14,
                        color: muted,
                      ),
                    ),
                  ],
                ),
              )
            else if (_packs.isEmpty)
              Container(
                margin: const EdgeInsets.only(top: 20),
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: borderColor),
                ),
                child: Column(
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: hc ? Colors.white12 : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Icon(
                        Icons.cloud_off_rounded,
                        size: 28,
                        color: muted,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      t(
                        'No downloadable packs available right now.',
                        'በአሁኑ ጊዜ የሚወርዱ ጥቅሎች የሉም።',
                        'Amma kuusaan buufamu hin jiru.',
                        'ሕጂ ዝወርዱ ጥቕልታት የለዉን።',
                      ),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Menbere',
                        fontSize: 14,
                        color: muted,
                      ),
                    ),
                  ],
                ),
              )
            else
              ..._packs.map(
                (pack) => _buildPackCard(
                  pack: pack,
                  active: _shownProgress(pack.id),
                  logs: downloads.logs[pack.id] ?? const [],
                  updatedCount: downloads.updatedCounts[pack.id] ?? 0,
                  isPro: isPro,
                  hc: hc,
                  surface: surface,
                  textColor: textColor,
                  muted: muted,
                  borderColor: borderColor,
                  accent: accent,
                  onAccent: onAccent,
                  t: t,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildIncludedCard({
    required bool hc,
    required Color surface,
    required Color textColor,
    required Color muted,
    required Color borderColor,
    required int downloadedCount,
    required int totalCount,
    required String Function(String, String, String, String) t,
  }) {
    final badgeBg = hc ? Colors.white12 : const Color(0xFFECFDF5);
    final badgeFg = hc ? Colors.white : const Color(0xFF059669);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: hc ? Colors.white54 : const Color(0xFFA7F3D0),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: badgeBg,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(Icons.verified_rounded, color: badgeFg, size: 26),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      t(
                        'Amharic Female',
                        'አማርኛ ሴት',
                        'Amaariffa Dubartii',
                        'ኣምሓርኛ ሴት',
                      ),
                      style: TextStyle(
                        fontFamily: 'Menbere',
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: textColor,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: badgeBg,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        t('Included', 'ተካትቷል', 'Dabalameera', 'ዝተካተተ'),
                        style: TextStyle(
                          fontFamily: 'Menbere',
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: badgeFg,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  t(
                    'Always available offline on the free plan.',
                    'በነፃ እቅድ ላይ ሁልጊዜ ያለ ኢንተርኔት ይሰራል።',
                    'Karoora bilisaa irratti yeroo hunda interneetii malee hojjeta.',
                    'ኣብ ነፃ መደብ ኩሉ ግዜ ብዘይ ኢንተርኔት ይሰርሕ።',
                  ),
                  style: TextStyle(
                    fontFamily: 'Menbere',
                    fontSize: 13,
                    color: muted,
                    height: 1.35,
                  ),
                ),
                if (!_loading && totalCount > 1) ...[
                  const SizedBox(height: 8),
                  Text(
                    t(
                      '$downloadedCount of $totalCount voices ready offline',
                      '$downloadedCount ከ $totalCount ድምፆች ያለ ኢንተርኔት ዝግጁ ናቸው',
                      'Sagaleewwan $downloadedCount / $totalCount interneetii malee qophiidha',
                      '$downloadedCount ካብ $totalCount ድምፅታት ብዘይ ኢንተርኔት ድሉዋት እዮም',
                    ),
                    style: TextStyle(
                      fontFamily: 'Menbere',
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: badgeFg,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProBanner({
    required bool hc,
    required String Function(String, String, String, String) t,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: hc
            ? null
            : const LinearGradient(
                colors: [Color(0xFF1E3A8A), Color(0xFF2563EB)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
        color: hc ? const Color(0xFF1E1E1E) : null,
        borderRadius: BorderRadius.circular(18),
        border: hc ? Border.all(color: Colors.white54) : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.workspace_premium_rounded,
                  color: Color(0xFFFDE68A),
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  t(
                    'Unlock all languages & voices',
                    'ሁሉንም ቋንቋዎች እና ድምፆች ይክፈቱ',
                    'Afaanotaa fi sagaleewwan hunda banaa',
                    'ኩሎም ቋንቋታትን ድምፅታትን ክፈቱ',
                  ),
                  style: const TextStyle(
                    fontFamily: 'Menbere',
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            t(
              'Upgrade to PRO to download male & female voices for Amharic, Afaan Oromo, Tigrinya, and English.',
              'የአማርኛ፣ ኦሮምኛ፣ ትግርኛ እና እንግሊዝኛ የወንድና የሴት ድምፆችን ለማውረድ ወደ PRO ያሻሽሉ።',
              'Sagalee dhiiraa fi dubartii Amaariffa, Afaan Oromoo, Tigrinyaa fi Ingiliffaa buusuuf gara PRO ol-guddisaa.',
              'ናይ ኣምሓርኛ፣ ኦሮምኛ፣ ትግርኛን እንግሊዝኛን ናይ ወድን ሴትን ድምፅታት ንምውራድ ናብ PRO ኣመሓይሽ።',
            ),
            style: TextStyle(
              fontFamily: 'Menbere',
              fontSize: 13,
              color: Colors.white.withValues(alpha: 0.88),
              height: 1.4,
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFF1E3A8A),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: const Icon(Icons.auto_awesome_rounded, size: 18),
              label: Text(
                t(
                  'Upgrade to PRO',
                  'ወደ PRO ያሻሽሉ',
                  'Gara PRO ol-guddisi',
                  'ናብ PRO ኣመሓይሽ',
                ),
                style: const TextStyle(
                  fontFamily: 'Menbere',
                  fontWeight: FontWeight.w700,
                ),
              ),
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const ProSubscriptionPage(),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorBanner({
    required String message,
    required bool hc,
    required String Function(String, String, String, String) t,
    required VoidCallback onRetry,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: hc ? const Color(0xFF3F1D1D) : const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: hc ? Colors.redAccent : const Color(0xFFFECACA),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.error_outline_rounded,
            color: hc ? Colors.red.shade200 : const Color(0xFFDC2626),
            size: 22,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontFamily: 'Menbere',
                fontSize: 13,
                color: hc ? Colors.white : const Color(0xFF991B1B),
              ),
            ),
          ),
          TextButton(
            onPressed: onRetry,
            child: Text(
              t('Retry', 'እንደገና', 'Irra deebi\'i', 'እንደገና'),
              style: TextStyle(
                fontFamily: 'Menbere',
                fontWeight: FontWeight.w700,
                color: hc ? Colors.white : const Color(0xFFDC2626),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPackCard({
    required VoicePackInfo pack,
    required VoicePackProgress? active,
    required List<VoicePackLogEntry> logs,
    required int updatedCount,
    required bool isPro,
    required bool hc,
    required Color surface,
    required Color textColor,
    required Color muted,
    required Color borderColor,
    required Color accent,
    required Color onAccent,
    required String Function(String, String, String, String) t,
  }) {
    final isDownloading = active != null;
    final isDone = _downloaded.contains(pack.id);
    final hasUpdate =
        isPro && isDone && !isDownloading && _updates.contains(pack.id);
    final ls = _langStyle(pack.lang, hc);
    final genderLabel = pack.gender == 'male'
        ? t('Male', 'ወንድ', 'Dhiira', 'ወዲ')
        : t('Female', 'ሴት', 'Dubartii', 'ሴት');
    final genderIcon = pack.gender == 'male'
        ? Icons.record_voice_over_rounded
        : Icons.graphic_eq_rounded;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: hasUpdate
              ? (hc ? Colors.amber : const Color(0xFFFCD34D))
              : isDone && isPro
                  ? (hc ? Colors.white54 : const Color(0xFFBBF7D0))
                  : borderColor,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header row: language badge + title + metadata pills
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: ls.bg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(genderIcon, color: ls.fg, size: 20),
                    const SizedBox(height: 1),
                    Text(
                      ls.shortCode,
                      style: TextStyle(
                        fontFamily: 'Menbere',
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: ls.fg,
                        height: 1.0,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            pack.label,
                            style: TextStyle(
                              fontFamily: 'Menbere',
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                              color: textColor,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (isDone && isPro && !isDownloading && !hasUpdate) ...[
                          const SizedBox(width: 6),
                          Icon(
                            Icons.check_circle_rounded,
                            size: 18,
                            color: hc
                                ? Colors.white
                                : const Color(0xFF16A34A),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 5),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        _pill(
                          label: genderLabel,
                          bg: ls.bg,
                          fg: ls.fg,
                        ),
                        _pill(
                          label: '${pack.sizeMb.toStringAsFixed(1)} MB',
                          bg: hc ? Colors.white12 : const Color(0xFFF1F5F9),
                          fg: muted,
                        ),
                        _pill(
                          label: t(
                            '${pack.fileCount} clips',
                            '${pack.fileCount} ድምፆች',
                            '${pack.fileCount} sagalee',
                            '${pack.fileCount} ድምፅታት',
                          ),
                          bg: hc ? Colors.white12 : const Color(0xFFF1F5F9),
                          fg: muted,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),

          // Update banner if outdated
          if (hasUpdate) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: hc ? Colors.white12 : const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: hc ? Colors.amber : const Color(0xFFFDE68A),
                ),
              ),
              child: Row(
                children: [
                  const SoundUpdateMark(),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      t(
                        'New sounds available',
                        'አዲስ ድምፆች አሉ',
                        'Sagaleewwan haaraan jiru',
                        'ሓደስቲ ድምፅታት ኣለዉ',
                      ),
                      style: TextStyle(
                        fontFamily: 'Menbere',
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: hc ? Colors.white : const Color(0xFF92400E),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    height: 38,
                    child: FilledButton.icon(
                      key: Key('voice_pack_update_${pack.id}'),
                      style: FilledButton.styleFrom(
                        backgroundColor: hc
                            ? Colors.white
                            : const Color(0xFFD97706),
                        foregroundColor: hc ? Colors.black : Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      icon: const Icon(Icons.sync_rounded, size: 16),
                      label: Text(
                        t('Update', 'አዘምን', 'Haaromsi', 'ኣሐድስ'),
                        style: const TextStyle(
                          fontFamily: 'Menbere',
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      onPressed: () => _download(pack),
                    ),
                  ),
                ],
              ),
            ),
          ],

          // Download progress bar
          if (isDownloading) ...[
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: active.fraction,
                minHeight: 8,
                backgroundColor:
                    hc ? Colors.white12 : const Color(0xFFE2E8F0),
                color: accent,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Text(
                  '${(active.fraction * 100).round()}%',
                  style: TextStyle(
                    fontFamily: 'Menbere',
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${active.completedFiles} / ${active.totalFiles}',
                  style: TextStyle(
                    fontFamily: 'Menbere',
                    fontSize: 12,
                    color: muted,
                  ),
                ),
                const Spacer(),
                Text(
                  '${_formatMb(active.downloadedBytes)} / ${_formatMb(active.totalBytes)} MB',
                  style: TextStyle(
                    fontFamily: 'Menbere',
                    fontSize: 12,
                    color: muted,
                  ),
                ),
              ],
            ),
          ],

          if (logs.isNotEmpty) ...[
            const SizedBox(height: 10),
            _buildActivityLog(
              packId: pack.id,
              logs: logs,
              updatedCount: updatedCount,
              isDownloading: isDownloading,
              hc: hc,
              textColor: textColor,
              muted: muted,
              borderColor: borderColor,
              t: t,
            ),
          ],

          // Action row
          const SizedBox(height: 12),
          if (!isPro)
            SizedBox(
              width: double.infinity,
              height: 44,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: hc ? Colors.white : const Color(0xFFB45309),
                  side: BorderSide(
                    color: hc ? Colors.white54 : const Color(0xFFFCD34D),
                  ),
                  backgroundColor:
                      hc ? Colors.transparent : const Color(0xFFFFFBEB),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          ProSubscriptionPage(requestedFeature: pack.label),
                    ),
                  );
                },
                icon: Icon(
                  Icons.lock_rounded,
                  color: hc ? Colors.white : const Color(0xFFD97706),
                  size: 18,
                ),
                label: Text(
                  isDone
                      ? t(
                          'Unlock with PRO',
                          'በ PRO ይክፈቱ',
                          'PRO tiin bani',
                          'ብ PRO ክፈት',
                        )
                      : t(
                          'PRO Required',
                          'PRO ያስፈልጋል',
                          'PRO Barbaada',
                          'PRO የድልዮ',
                        ),
                  style: const TextStyle(
                    fontFamily: 'Menbere',
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            )
          else
            Row(
              children: [
                // Test voice preview button
                SizedBox(
                  height: 42,
                  child: OutlinedButton.icon(
                    key: Key('voice_pack_test_${pack.id}'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: textColor,
                      side: BorderSide(color: borderColor),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.volume_up_rounded, size: 18),
                    label: Text(
                      t('Preview', 'ሞክር', 'Yaali', 'ፈትን'),
                      style: const TextStyle(
                        fontFamily: 'Menbere',
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    onPressed: () => ref
                        .read(audioServiceProvider)
                        .playVoiceSample(
                          languageOverride: pack.lang,
                          genderOverride: pack.gender,
                        ),
                  ),
                ),
                const Spacer(),
                if (isDownloading)
                  SizedBox(
                    height: 42,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor:
                            hc ? Colors.white : const Color(0xFFDC2626),
                        side: BorderSide(
                          color: hc
                              ? Colors.redAccent
                              : const Color(0xFFFECACA),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(Icons.close_rounded, size: 18),
                      label: Text(
                        t('Cancel', 'ሰርዝ', 'Haqi', 'ሰርዝ'),
                        style: const TextStyle(
                          fontFamily: 'Menbere',
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      onPressed: () => _cancel(pack.id),
                    ),
                  )
                else if (isDone)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: hc
                          ? Colors.white12
                          : const Color(0xFFECFDF5),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.offline_pin_rounded,
                          size: 16,
                          color: hc
                              ? Colors.white
                              : const Color(0xFF059669),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          t('Ready', 'ዝግጁ', 'Qophiidha', 'ድሉው'),
                          style: TextStyle(
                            fontFamily: 'Menbere',
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: hc
                                ? Colors.white
                                : const Color(0xFF059669),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  SizedBox(
                    height: 42,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: accent,
                        foregroundColor: onAccent,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(Icons.download_rounded, size: 18),
                      label: Text(
                        t('Download', 'አውርድ', 'Buusi', 'ኣውርድ'),
                        style: const TextStyle(
                          fontFamily: 'Menbere',
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      onPressed: () => _download(pack),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildActivityLog({
    required String packId,
    required List<VoicePackLogEntry> logs,
    required int updatedCount,
    required bool isDownloading,
    required bool hc,
    required Color textColor,
    required Color muted,
    required Color borderColor,
    required String Function(String, String, String, String) t,
  }) {
    final logBg = hc ? const Color(0xFF0A0A0A) : const Color(0xFFF8FAFC);
    final headerBg = hc ? const Color(0xFF181818) : const Color(0xFFF1F5F9);
    final savedBg = hc ? Colors.white12 : const Color(0xFFECFDF5);
    final savedFg = hc ? Colors.greenAccent : const Color(0xFF047857);
    final cachedBg = hc ? Colors.white12 : const Color(0xFFEFF6FF);
    final cachedFg = hc ? Colors.lightBlueAccent : const Color(0xFF1D4ED8);
    final onlyUpdated = _logShowOnlyUpdated.contains(packId);
    final visibleLogs = onlyUpdated
        ? logs.where((e) => !e.skipped).toList()
        : logs;

    return Container(
      key: Key('voice_pack_log_$packId'),
      decoration: BoxDecoration(
        color: logBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
            decoration: BoxDecoration(
              color: headerBg,
              border: Border(bottom: BorderSide(color: borderColor)),
            ),
            child: Row(
              children: [
                Icon(
                  isDownloading
                      ? Icons.sync_rounded
                      : Icons.receipt_long_rounded,
                  size: 14,
                  color: isDownloading
                      ? (hc ? Colors.white : const Color(0xFF2563EB))
                      : muted,
                ),
                const SizedBox(width: 6),
                Text(
                  t(
                    'Audio Log',
                    'የድምፅ ዝርዝር',
                    'Galmee Sagalee',
                    'ዝርዝር ድምፂ',
                  ),
                  style: TextStyle(
                    fontFamily: 'Menbere',
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: textColor,
                  ),
                ),
                const SizedBox(width: 6),
                if (updatedCount > 0)
                  InkWell(
                    key: Key('voice_pack_log_filter_$packId'),
                    borderRadius: BorderRadius.circular(999),
                    onTap: () => setState(() {
                      if (onlyUpdated) {
                        _logShowOnlyUpdated.remove(packId);
                      } else {
                        _logShowOnlyUpdated.add(packId);
                      }
                    }),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: onlyUpdated
                            ? savedFg
                            : savedBg,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: savedFg.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Text(
                        onlyUpdated
                            ? t(
                                '$updatedCount updated · Show all',
                                '$updatedCount ተዘምኗል · ሁሉም',
                                '$updatedCount haaromfame · Hunda',
                                '$updatedCount ተሓዲሱ · ኩሉ',
                              )
                            : t(
                                '$updatedCount updated',
                                '$updatedCount ተዘምኗል',
                                '$updatedCount haaromfame',
                                '$updatedCount ተሓዲሱ',
                              ),
                        style: TextStyle(
                          fontFamily: 'Menbere',
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: onlyUpdated
                              ? (hc ? Colors.black : Colors.white)
                              : savedFg,
                        ),
                      ),
                    ),
                  )
                else
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                    decoration: BoxDecoration(
                      color: hc ? Colors.white12 : Colors.white,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: borderColor),
                    ),
                    child: Text(
                      '${logs.length}',
                      style: TextStyle(
                        fontFamily: 'Menbere',
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: muted,
                      ),
                    ),
                  ),
                const Spacer(),
                if (isDownloading)
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: hc ? Colors.greenAccent : const Color(0xFF10B981),
                      shape: BoxShape.circle,
                    ),
                  )
                else
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () {
                      _logShowOnlyUpdated.remove(packId);
                      ref
                          .read(voicePackDownloadsProvider.notifier)
                          .clearLog(packId);
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: Icon(
                        Icons.close_rounded,
                        size: 15,
                        color: muted,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 160),
            child: ListView.separated(
              shrinkWrap: true,
              padding: const EdgeInsets.symmetric(vertical: 4),
              itemCount: visibleLogs.length,
              separatorBuilder: (_, __) => Divider(
                height: 1,
                thickness: 0.5,
                indent: 30,
                endIndent: 10,
                color: borderColor.withValues(alpha: 0.6),
              ),
              itemBuilder: (context, index) {
                final entry = visibleLogs[index];
                final isLatest = index == 0;
                final badgeBg = entry.skipped ? cachedBg : savedBg;
                final badgeFg = entry.skipped ? cachedFg : savedFg;
                final statusLabel = entry.skipped
                    ? t('Cached', 'ያለ', 'Kuufame', 'ዝነበረ')
                    : t('Updated', 'ተዘምኗል', 'Haaromfame', 'ተሓዲሱ');
                return Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  color: isLatest && isDownloading
                      ? (hc
                          ? Colors.white10
                          : const Color(0xFFEFF6FF).withValues(alpha: 0.7))
                      : Colors.transparent,
                  child: Row(
                    children: [
                      Icon(
                        entry.skipped
                            ? Icons.verified_rounded
                            : Icons.download_done_rounded,
                        size: 14,
                        color: badgeFg,
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          entry.fileName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Menbere',
                            fontSize: 11.5,
                            fontWeight:
                                isLatest ? FontWeight.w700 : FontWeight.w500,
                            color: isLatest ? textColor : muted,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: badgeBg,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          statusLabel,
                          style: TextStyle(
                            fontFamily: 'Menbere',
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: badgeFg,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _pill({
    required String label,
    required Color bg,
    required Color fg,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: 'Menbere',
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: fg,
        ),
      ),
    );
  }
}
