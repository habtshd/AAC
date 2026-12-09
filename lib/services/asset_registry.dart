import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart'
    show AssetBundle, AssetManifest, rootBundle;

import '../data/tile_repository.dart';
import 'bundled_sentences.dart';
import 'sentence_builder.dart';

/// Supported asset resource types managed by [AssetRegistry].
enum AssetType { image, audio }

/// Validation status for a discovered or referenced resource.
enum AssetValidationStatus { valid, missing, invalid, manualReview }

/// Usage status of an asset relative to active vocabulary and UI hubs.
enum AssetUsageStatus { referenced, unreferenced, alias }

/// Registry record describing a single image or audio resource.
class AssetRecord {
  const AssetRecord({
    required this.assetId,
    required this.path,
    required this.type,
    this.language,
    required this.semanticId,
    this.associatedConcepts = const <String>[],
    required this.validationStatus,
    required this.usageStatus,
    this.notes,
  });

  final String assetId;
  final String path;
  final AssetType type;
  final String? language;
  final String semanticId;
  final List<String> associatedConcepts;
  final AssetValidationStatus validationStatus;
  final AssetUsageStatus usageStatus;
  final String? notes;
}

/// Queue entry for an asset or concept association requiring manual verification.
class ManualReviewItem {
  const ManualReviewItem({
    required this.conceptId,
    required this.assetType,
    this.language,
    this.candidatePath,
    required this.reason,
  });

  final String conceptId;
  final AssetType assetType;
  final String? language;
  final String? candidatePath;
  final String reason;
}

/// Resolved visual and multilingual audio associations for a vocabulary concept.
class VocabularyResourceMapping {
  const VocabularyResourceMapping({
    required this.conceptId,
    required this.slug,
    required this.category,
    required this.translations,
    this.imagePath,
    required this.imageStatus,
    required this.audioByLang,
    required this.audioStatusByLang,
  });

  final String conceptId;
  final String slug;
  final String category;
  final Map<String, String> translations;
  final String? imagePath;
  final AssetValidationStatus imageStatus;
  final Map<String, String?> audioByLang;
  final Map<String, AssetValidationStatus> audioStatusByLang;
}

/// Complete Phase 2 asset audit snapshot produced by [AssetRegistry].
class AssetAuditReport {
  const AssetAuditReport({
    required this.images,
    required this.audio,
    required this.vocabularyMappings,
    required this.missingAssets,
    required this.invalidAssets,
    required this.duplicateImageConsumers,
    required this.manualReviewQueue,
  });

  final List<AssetRecord> images;
  final List<AssetRecord> audio;
  final List<VocabularyResourceMapping> vocabularyMappings;
  final List<AssetRecord> missingAssets;
  final List<AssetRecord> invalidAssets;
  final Map<String, List<String>> duplicateImageConsumers;
  final List<ManualReviewItem> manualReviewQueue;
}

/// Offline-first, web-compatible Asset Intelligence and Registry service.
///
/// Loads the Flutter [AssetManifest] once to avoid repeated filesystem/bundle
/// probes, validates asset paths, safely resolves image and language-scoped
/// audio resources without overwriting explicit associations, and audits the
/// vocabulary against bundled assets.
class AssetRegistry {
  AssetRegistry({
    AssetBundle? bundle,
    Set<String>? preloadedAssetPaths,
  })  : _bundle = bundle,
        _manifestPaths = preloadedAssetPaths == null
            ? <String>{}
            : preloadedAssetPaths
                .map(normalizeAssetPath)
                .where((p) => p.isNotEmpty)
                .toSet(),
        _manifestLoaded = preloadedAssetPaths != null,
        _manifestAvailable = preloadedAssetPaths != null;

  static const Map<String, String> _verifiedSymbolAliases = <String, String>{
    'resp_yes': 'yes',
    'resp_no': 'no',
    'pain_shortcut': 'pain',
    'emergency': 'emergency_help',
  };

  static const Set<String> _imageExtensions = <String>{
    '.png',
    '.jpg',
    '.jpeg',
    '.webp',
    '.svg',
  };

  static const Set<String> _audioExtensions = <String>{
    '.mp3',
    '.wav',
    '.ogg',
    '.m4a',
  };

  final AssetBundle? _bundle;
  final Set<String> _manifestPaths;
  final Map<String, bool> _existenceCache = <String, bool>{};
  bool _manifestLoaded;
  bool _manifestAvailable;
  Future<void>? _loadFuture;

  AssetBundle get _effectiveBundle => _bundle ?? rootBundle;

  /// Whether the registry has finished its initial manifest discovery pass.
  bool get isLoaded => _manifestLoaded;

  /// Normalizes a relative asset path under `assets/` (e.g. `assets/symbols/x.png`
  /// -> `symbols/x.png`).
  static String normalizeAssetPath(String raw) {
    var clean = raw.trim().replaceAll('\\', '/');
    while (clean.startsWith('./')) {
      clean = clean.substring(2);
    }
    if (clean.startsWith('assets/')) {
      clean = clean.substring('assets/'.length);
    }
    return clean;
  }

  /// Validates that [raw] is a safe relative asset path without traversal,
  /// control characters, or unsupported URI schemes.
  static bool isValidRelativeAssetPath(String? raw) {
    if (raw == null) return false;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return false;
    for (int i = 0; i < trimmed.length; i++) {
      if (trimmed.codeUnitAt(i) < 32) return false;
    }
    final norm = normalizeAssetPath(trimmed);
    if (norm.isEmpty || norm.startsWith('/') || norm.contains('://')) {
      return false;
    }
    if (norm.length > 2 && norm[1] == ':') return false;
    final segments = norm.split('/');
    for (final seg in segments) {
      if (seg.isEmpty || seg == '.' || seg == '..') return false;
    }
    return true;
  }

  /// Whether [raw] is a valid inline data URI or web blob URI.
  static bool isInlineOrBlobUri(String? raw) {
    if (raw == null) return false;
    final s = raw.trim();
    return s.startsWith('data:image/') ||
        s.startsWith('data:audio/') ||
        (kIsWeb && s.startsWith('blob:'));
  }

  /// Whether [raw] points to an absolute local device file path (non-web).
  static bool isDeviceFilePath(String? raw) {
    if (kIsWeb || raw == null || raw.isEmpty) return false;
    final s = raw.trim();
    return s.startsWith('/') ||
        s.startsWith(r'\') ||
        (s.length > 2 && s[1] == ':');
  }

  /// Extracts bare slug (without category prefix like `food.water` -> `water`).
  static String bareSlug(String slug) {
    final clean = slug.trim();
    return clean.contains('.') ? clean.split('.').last : clean;
  }

  /// Loads the Flutter [AssetManifest] once (idempotent).
  Future<void> ensureLoaded() {
    if (_manifestLoaded) return Future<void>.value();
    return _loadFuture ??= _performLoad();
  }

  Future<void> _performLoad() async {
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(_effectiveBundle);
      for (final key in manifest.listAssets()) {
        final norm = normalizeAssetPath(key);
        if (norm.startsWith('symbols/') ||
            norm.startsWith('audio/') ||
            norm.startsWith('logo/') ||
            norm.startsWith('seed/')) {
          _manifestPaths.add(norm);
        }
      }
      _manifestAvailable = _manifestPaths.isNotEmpty;
    } catch (_) {
      _manifestAvailable = false;
    } finally {
      _manifestLoaded = true;
    }
  }

  /// Synchronous O(1) existence check when the manifest or negative/positive
  /// probe cache already knows the answer; returns `null` if unknown yet.
  bool? hasBundledAssetSync(String rawPath) {
    if (!isValidRelativeAssetPath(rawPath)) return false;
    final norm = normalizeAssetPath(rawPath);
    final cached = _existenceCache[norm];
    if (cached != null) return cached;
    if (_manifestAvailable) {
      return _manifestPaths.contains(norm);
    }
    return null;
  }

  /// Checks whether [rawPath] points to a valid non-empty bundled asset,
  /// caching both positive and negative results to avoid repeated I/O.
  Future<bool> hasBundledAsset(String rawPath) async {
    if (!isValidRelativeAssetPath(rawPath)) return false;
    final norm = normalizeAssetPath(rawPath);
    final cached = _existenceCache[norm];
    if (cached != null) return cached;

    await ensureLoaded();
    if (_manifestAvailable) {
      final exists = _manifestPaths.contains(norm);
      _existenceCache[norm] = exists;
      return exists;
    }

    try {
      final data = await _effectiveBundle.load('assets/$norm');
      final ok = data.lengthInBytes > 0;
      _existenceCache[norm] = ok;
      return ok;
    } catch (_) {
      _existenceCache[norm] = false;
      return false;
    }
  }

  /// Returns all discovered bundled image paths (`symbols/*`, `logo/*`) from
  /// the loaded [AssetManifest].
  Future<List<String>> listBundledImages() async {
    await ensureLoaded();
    final list = _manifestPaths.where((p) {
      final lower = p.toLowerCase();
      return _imageExtensions.any(lower.endsWith);
    }).toList();
    list.sort();
    return list;
  }

  /// Returns all discovered bundled audio paths (`audio/*`) from the loaded
  /// [AssetManifest].
  Future<List<String>> listBundledAudio() async {
    await ensureLoaded();
    final list = _manifestPaths.where((p) {
      final lower = p.toLowerCase();
      return _audioExtensions.any(lower.endsWith);
    }).toList();
    list.sort();
    return list;
  }

  /// Resolves the best valid image path for [tile] following safe priority:
  /// 1. Valid inline/blob URI or existing local device file.
  /// 2. Explicit `tile.imagePath` if present in bundled assets.
  /// 3. Verified symbol alias map (`resp_yes`, `resp_no`, `pain_shortcut`, `emergency`).
  /// 4. Stable bare slug (`symbols/<bare>.png`).
  Future<String?> resolveImagePath(CommunicationTile tile) async {
    final explicit = tile.imagePath?.trim();
    if (explicit != null && explicit.isNotEmpty) {
      if (isInlineOrBlobUri(explicit)) return explicit;
      if (isDeviceFilePath(explicit)) {
        if (_deviceFileValid(explicit)) return explicit;
      } else if (isValidRelativeAssetPath(explicit)) {
        final norm = normalizeAssetPath(explicit);
        if (await hasBundledAsset(norm)) return norm;
      }
    }

    final bare = bareSlug(tile.slug);
    if (bare.isEmpty) return null;
    final mapped = _verifiedSymbolAliases[bare] ?? bare;
    for (final candidate in <String>{
      'symbols/$mapped.png',
      'symbols/$bare.png',
    }) {
      if (await hasBundledAsset(candidate)) return candidate;
    }
    return null;
  }

  /// Resolves a valid audio path strictly inside [language] (`am`, `en`, `om`,
  /// `ti`), never borrowing a clip from another language.
  Future<String?> resolveAudioPath(
    CommunicationTile tile, {
    required String language,
  }) async {
    final lang = _normalizeLang(language);

    final explicit = tile.audioFor(lang)?.trim();
    if (explicit != null && explicit.isNotEmpty) {
      if (isInlineOrBlobUri(explicit)) return explicit;
      if (isDeviceFilePath(explicit)) {
        if (_deviceFileValid(explicit)) return explicit;
      } else if (isValidRelativeAssetPath(explicit)) {
        final norm = normalizeAssetPath(explicit);
        if (norm.startsWith('audio/$lang/') && await hasBundledAsset(norm)) {
          return norm;
        }
      }
    }

    final bare = bareSlug(tile.slug);
    if (bare.isEmpty) return null;
    final slugBases = <String>{
      bare,
      if (bare.startsWith('resp_')) bare.substring(5),
      if (!bare.startsWith('resp_') &&
          (bare == 'yes' ||
              bare == 'no' ||
              bare == 'ok' ||
              bare == 'is' ||
              bare == 'is_not' ||
              bare == 'why'))
        'resp_$bare',
      if (bare == 'pain_shortcut' || bare == 'general_pain') 'pain_shortcut',
      if (bare == 'pain_shortcut' || bare == 'general_pain') 'sick',
      if (bare == 'resp_ok') 'good',
      if (bare == 'emergency_help' ||
          bare == 'help' ||
          bare == 'requests_help')
        'help_me',
    };

    for (final base in slugBases) {
      for (final ext in const <String>['mp3', 'wav']) {
        final candidate = 'audio/$lang/$base.$ext';
        if (await hasBundledAsset(candidate)) return candidate;
      }
    }
    return null;
  }

  /// Performs a full offline audit of images, audio recordings, vocabulary
  /// mappings, duplicates, invalid paths, and manual-review items.
  Future<AssetAuditReport> auditVocabulary(TileRepository tileRepo) async {
    await ensureLoaded();

    final searchable = await tileRepo.getSearchableTiles(includeHidden: true);
    final nonPhraseTiles = searchable
        .where((t) => !t.tileKey.startsWith('phrase_'))
        .toList(growable: false);
    final homeCats = await tileRepo.getHomeCategories();
    final wordsCats = await tileRepo.getWordsCategories();
    final reqSubs = await tileRepo.getRequestsSubtiles();
    final barTiles = await tileRepo.getFixedBottomBarTiles();

    final imageConsumers = <String, List<String>>{};
    final audioConsumers = <String, List<String>>{};
    final missingAssets = <AssetRecord>[];
    final invalidAssets = <AssetRecord>[];
    final manualReview = <ManualReviewItem>[];
    final vocabMappings = <VocabularyResourceMapping>[];

    void recordImageConsumer(String path, String consumer) {
      imageConsumers.putIfAbsent(path, () => <String>[]).add(consumer);
    }

    void recordAudioConsumer(String path, String consumer) {
      audioConsumers.putIfAbsent(path, () => <String>[]).add(consumer);
    }

    for (final cat in <CommunicatorCategoryTile>[
      ...homeCats,
      ...wordsCats,
      ...reqSubs,
    ]) {
      final sym = cat.imagePath?.trim();
      if (sym != null && sym.isNotEmpty) {
        if (!isValidRelativeAssetPath(sym)) {
          invalidAssets.add(
            AssetRecord(
              assetId: 'img:invalid:${cat.slug}',
              path: sym,
              type: AssetType.image,
              semanticId: cat.slug,
              associatedConcepts: <String>[cat.slug],
              validationStatus: AssetValidationStatus.invalid,
              usageStatus: AssetUsageStatus.referenced,
              notes: 'Invalid category symbol path',
            ),
          );
        } else {
          final norm = normalizeAssetPath(sym);
          recordImageConsumer(norm, 'hub:${cat.slug}');
        }
      }
    }

    final auditedKeys = <String>{};
    for (final tile in <CommunicationTile>[...barTiles, ...nonPhraseTiles]) {
      if (!auditedKeys.add(tile.tileKey)) continue;

      final resolvedImage = await resolveImagePath(tile);
      final AssetValidationStatus imgStatus;
      final rawImage = tile.imagePath?.trim();
      if (rawImage != null &&
          rawImage.isNotEmpty &&
          !isInlineOrBlobUri(rawImage) &&
          !isDeviceFilePath(rawImage) &&
          !isValidRelativeAssetPath(rawImage)) {
        imgStatus = AssetValidationStatus.invalid;
        invalidAssets.add(
          AssetRecord(
            assetId: 'img:invalid:${tile.tileKey}',
            path: rawImage,
            type: AssetType.image,
            semanticId: tile.slug,
            associatedConcepts: <String>[tile.tileKey],
            validationStatus: AssetValidationStatus.invalid,
            usageStatus: AssetUsageStatus.referenced,
            notes: 'Invalid image path on tile ${tile.tileKey}',
          ),
        );
      } else if (resolvedImage != null) {
        imgStatus = AssetValidationStatus.valid;
        if (!isInlineOrBlobUri(resolvedImage) &&
            !isDeviceFilePath(resolvedImage)) {
          recordImageConsumer(resolvedImage, tile.tileKey);
        }
      } else {
        imgStatus = AssetValidationStatus.missing;
        final expectedPath = 'symbols/${bareSlug(tile.slug)}.png';
        missingAssets.add(
          AssetRecord(
            assetId: 'img:missing:${tile.tileKey}',
            path: expectedPath,
            type: AssetType.image,
            semanticId: tile.slug,
            associatedConcepts: <String>[tile.tileKey],
            validationStatus: AssetValidationStatus.missing,
            usageStatus: AssetUsageStatus.referenced,
            notes: 'No symbol image found for ${tile.tileKey}',
          ),
        );
        manualReview.add(
          ManualReviewItem(
            conceptId: tile.tileKey,
            assetType: AssetType.image,
            candidatePath: expectedPath,
            reason: 'Missing symbol image for vocabulary concept',
          ),
        );
      }

      final audioByLang = <String, String?>{};
      final audioStatusByLang = <String, AssetValidationStatus>{};
      for (final lang in kCommunicatorLanguages) {
        final rawAudio = tile.audioFor(lang)?.trim();
        if (rawAudio != null &&
            rawAudio.isNotEmpty &&
            !isInlineOrBlobUri(rawAudio) &&
            !isDeviceFilePath(rawAudio) &&
            !isValidRelativeAssetPath(rawAudio)) {
          audioByLang[lang] = null;
          audioStatusByLang[lang] = AssetValidationStatus.invalid;
          invalidAssets.add(
            AssetRecord(
              assetId: 'aud:invalid:${tile.tileKey}:$lang',
              path: rawAudio,
              type: AssetType.audio,
              language: lang,
              semanticId: tile.slug,
              associatedConcepts: <String>[tile.tileKey],
              validationStatus: AssetValidationStatus.invalid,
              usageStatus: AssetUsageStatus.referenced,
              notes: 'Invalid audio path on ${tile.tileKey} ($lang)',
            ),
          );
          continue;
        }

        final resolvedAud = await resolveAudioPath(tile, language: lang);
        audioByLang[lang] = resolvedAud;
        if (resolvedAud != null) {
          audioStatusByLang[lang] = AssetValidationStatus.valid;
          if (!isInlineOrBlobUri(resolvedAud) &&
              !isDeviceFilePath(resolvedAud)) {
            recordAudioConsumer(resolvedAud, tile.tileKey);
          }
        } else {
          audioStatusByLang[lang] = AssetValidationStatus.missing;
          final expectedAud = 'audio/$lang/${bareSlug(tile.slug)}.mp3';
          missingAssets.add(
            AssetRecord(
              assetId: 'aud:missing:${tile.tileKey}:$lang',
              path: expectedAud,
              type: AssetType.audio,
              language: lang,
              semanticId: tile.slug,
              associatedConcepts: <String>[tile.tileKey],
              validationStatus: AssetValidationStatus.missing,
              usageStatus: AssetUsageStatus.referenced,
              notes: 'Missing $lang recording; TTS fallback active',
            ),
          );
          manualReview.add(
            ManualReviewItem(
              conceptId: tile.tileKey,
              assetType: AssetType.audio,
              language: lang,
              candidatePath: expectedAud,
              reason:
                  'Missing $lang audio clip for ${tile.tileKey}; using TTS fallback',
            ),
          );
        }
      }

      vocabMappings.add(
        VocabularyResourceMapping(
          conceptId: tile.tileKey,
          slug: tile.slug,
          category: tile.communicatorCategory,
          translations: <String, String>{
            if (tile.labelEn != null) 'en': tile.labelEn!,
            if (tile.labelAm != null) 'am': tile.labelAm!,
            if (tile.labelOm != null) 'om': tile.labelOm!,
            if (tile.labelTi != null) 'ti': tile.labelTi!,
          },
          imagePath: resolvedImage,
          imageStatus: imgStatus,
          audioByLang: audioByLang,
          audioStatusByLang: audioStatusByLang,
        ),
      );
    }

    // Audit all bundled sentences across the 4 languages.
    for (final entry in kBundledSentenceAudio.entries) {
      final relAm = normalizeAssetPath(entry.value);
      final fileName = relAm.split('/').last;
      for (final lang in kCommunicatorLanguages) {
        final langPath = 'audio/$lang/$fileName';
        if (await hasBundledAsset(langPath)) {
          recordAudioConsumer(langPath, 'sent:${entry.key}');
        } else {
          missingAssets.add(
            AssetRecord(
              assetId: 'aud:missing_sent:$lang:$fileName',
              path: langPath,
              type: AssetType.audio,
              language: lang,
              semanticId: fileName,
              associatedConcepts: <String>[entry.key],
              validationStatus: AssetValidationStatus.missing,
              usageStatus: AssetUsageStatus.referenced,
              notes: 'Missing bundled sentence audio for "$lang"',
            ),
          );
          manualReview.add(
            ManualReviewItem(
              conceptId: 'sent:${entry.key}',
              assetType: AssetType.audio,
              language: lang,
              candidatePath: langPath,
              reason: 'Missing $lang sentence clip; device TTS fallback active',
            ),
          );
        }
      }
    }

    final bundledImages = await listBundledImages();
    final imageRecords = <AssetRecord>[];
    for (final path in bundledImages) {
      final consumers = imageConsumers[path] ?? const <String>[];
      final isUnref = consumers.isEmpty;
      if (isUnref) {
        manualReview.add(
          ManualReviewItem(
            conceptId: 'unreferenced:$path',
            assetType: AssetType.image,
            candidatePath: path,
            reason: 'Bundled image is not currently linked to any active tile',
          ),
        );
      }
      imageRecords.add(
        AssetRecord(
          assetId: 'img:$path',
          path: path,
          type: AssetType.image,
          semanticId: path.split('/').last.split('.').first,
          associatedConcepts: consumers,
          validationStatus: AssetValidationStatus.valid,
          usageStatus: isUnref
              ? AssetUsageStatus.unreferenced
              : AssetUsageStatus.referenced,
        ),
      );
    }

    final bundledAudio = await listBundledAudio();
    final audioRecords = <AssetRecord>[];
    for (final path in bundledAudio) {
      final consumers = audioConsumers[path] ?? const <String>[];
      final parts = path.split('/');
      final lang = parts.length >= 3 ? parts[1] : null;
      audioRecords.add(
        AssetRecord(
          assetId: 'aud:$path',
          path: path,
          type: AssetType.audio,
          language: lang,
          semanticId: parts.last.split('.').first,
          associatedConcepts: consumers,
          validationStatus: AssetValidationStatus.valid,
          usageStatus: consumers.isEmpty
              ? AssetUsageStatus.unreferenced
              : AssetUsageStatus.referenced,
        ),
      );
    }

    final duplicateImageConsumers = <String, List<String>>{
      for (final e in imageConsumers.entries)
        if (e.value.length > 1) e.key: List<String>.unmodifiable(e.value),
    };

    return AssetAuditReport(
      images: imageRecords,
      audio: audioRecords,
      vocabularyMappings: vocabMappings,
      missingAssets: missingAssets,
      invalidAssets: invalidAssets,
      duplicateImageConsumers: duplicateImageConsumers,
      manualReviewQueue: manualReview,
    );
  }

  static String _normalizeLang(String raw) {
    final clean = raw.trim().toLowerCase();
    return kCommunicatorLanguages.contains(clean) ? clean : 'am';
  }

  static bool _deviceFileValid(String path) {
    if (kIsWeb) return false;
    try {
      final f = File(path);
      return f.existsSync() && f.lengthSync() > 0;
    } catch (_) {
      return false;
    }
  }
}
