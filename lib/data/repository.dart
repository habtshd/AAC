import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show AssetBundle, rootBundle;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../services/media_store.dart' as media_store;
import 'database.dart';
import 'models.dart';

abstract class Repository {
  factory Repository(Database db) = SqliteRepository;

  Future<List<Category>> categories();
  Future<List<Subcategory>> subcategories(int categoryId);
  Future<List<Item>> items(int categoryId, {int? subcategoryId});
  Future<List<Item>> quickAccessItems();
  Future<Item?> getItem(int id);
  Future<List<Item>> allItems();
  Future<int> addCustomItem({
    required int categoryId,
    required String labelAm,
    String? labelEn,
    String? symbolPath,
    String? audioPath,
    String? wordType,
  });
  Future<void> updateCustomItem(
    int id,
    String labelAm, [
    String? labelEn,
    String? symbolPath,
    String? audioPath,
  ]);
  Future<void> deleteCustomItem(int id);
  Future<void> saveUserLayout(int tileId, int position);
  Future<void> saveUserLayouts(Map<int, int> positions);
  Future<Map<int, int>> getUserLayouts();
  Future<void> saveSentence(List<int> tileIds, String text);
  Future<List<SavedSentence>> getSavedSentences();
  Future<void> deleteSavedSentence(int id);
  Future<AppSettings> loadSettings();
  Future<void> saveSetting(String name, String value);
  Future<String?> getSetting(String name);
  Future<void> resetAllData();
  Future<Map<String, dynamic>> exportBackup();
  Future<void> importBackup(
    Map<String, dynamic> data, {
    Directory? mediaDirOverride,
  });
  Future<void> recordSentenceTransitions(List<Item> items);
  Future<Map<String, int>> getNextWordCounts(String prev2, String prev1);

  // Communicator v10 methods
  Future<int> saveCustomWord(CustomWordInput input, {int? existingId});
  Future<void> deleteCustomWord(int id, {bool deleteMediaFiles = true});
  Future<List<String>> getFavoriteKeys();
  Future<bool> toggleFavoriteKey(String tileKey);
  Future<void> setFavoriteOrder(List<String> orderedKeys);
  Future<void> recordRecentTile(String tileKey, {String? spokenText});
  Future<List<RecentTileEntry>> getRecentTileEntries({int limit = 24});
  Future<void> clearRecentTiles();
  Future<Map<String, CommunicatorTilePref>> getCommunicatorTilePrefs();
  Future<void> setTileHidden(
    String tileKey,
    bool hidden, {
    String? communicatorCategory,
  });
  Future<void> saveCommunicatorCategoryOrder(
    String communicatorCategory,
    List<String> orderedTileKeys,
  );
}

String _legacySlugForCommunicatorCategory(String commCat) {
  switch (commCat) {
    case 'responses':
      return 'greetings';
    case 'requests_food':
    case 'requests_drink':
      return 'food';
    case 'requests_pain':
      return 'body';
    case 'requests_toilet':
    case 'places':
      return 'places';
    case 'requests_play':
    case 'actions':
      return 'actions';
    case 'requests_help':
    case 'requests_break':
    case 'phrases':
    case 'favorites':
      return 'home';
    case 'feelings':
      return 'feelings';
    case 'people':
      return 'people';
    case 'requests_animals':
      return 'animals';
    case 'requests_objects':
    case 'things':
    default:
      return 'objects';
  }
}

Map<String, Object?> _customWordColumns(
  CustomWordInput input, {
  required int categoryId,
}) {
  final amLabel = (input.labelAm?.trim().isNotEmpty ?? false)
      ? input.labelAm!.trim()
      : (input.labelEn?.trim().isNotEmpty ?? false)
          ? input.labelEn!.trim()
          : (input.labelOm?.trim().isNotEmpty ?? false)
              ? input.labelOm!.trim()
              : (input.labelTi?.trim() ?? '');
  final fallbackAudio = [
    input.audioAm,
    input.audioEn,
    input.audioOm,
    input.audioTi,
  ].where((a) => a != null && a.trim().isNotEmpty).firstOrNull?.trim();

  return {
    'category_id': categoryId,
    'label_am': amLabel,
    'label_en': input.labelEn?.trim(),
    'label_om': input.labelOm?.trim(),
    'label_ti': input.labelTi?.trim(),
    'symbol_path': input.imagePath,
    'image_path': input.imagePath,
    'audio_path': input.audioAm?.trim() ?? fallbackAudio,
    'audio_en': input.audioEn?.trim(),
    'audio_am': input.audioAm?.trim(),
    'audio_om': input.audioOm?.trim(),
    'audio_ti': input.audioTi?.trim(),
    'word_type': input.templateType,
    'communicator_category': input.communicatorCategory,
    'template_type': input.templateType,
    'article_en': input.articleEn.trim(),
    'article_am': input.articleAm.trim(),
    'article_om': input.articleOm.trim(),
    'article_ti': input.articleTi.trim(),
    'is_plural_en': input.isPluralEn ? 1 : 0,
    'is_plural_am': input.isPluralAm ? 1 : 0,
    'is_plural_om': input.isPluralOm ? 1 : 0,
    'is_plural_ti': input.isPluralTi ? 1 : 0,
    'sentence_override_en': input.sentenceOverrideEn?.trim(),
    'sentence_override_am': input.sentenceOverrideAm?.trim(),
    'sentence_override_om': input.sentenceOverrideOm?.trim(),
    'sentence_override_ti': input.sentenceOverrideTi?.trim(),
    'is_hidden': input.isHidden ? 1 : 0,
  };
}

class SqliteRepository implements Repository {
  SqliteRepository(this._db);

  final Database _db;

  @override
  Future<List<Category>> categories() async {
    final rows = await _db.query('categories', orderBy: 'sort_order');
    return rows.map(Category.fromMap).toList();
  }

  @override
  Future<List<Subcategory>> subcategories(int categoryId) async {
    final rows = await _db.query(
      'subcategories',
      where: 'category_id = ?',
      whereArgs: [categoryId],
      orderBy: 'sort_order',
    );
    return rows.map(Subcategory.fromMap).toList();
  }

  @override
  Future<List<Item>> items(int categoryId, {int? subcategoryId}) async {
    String whereClause = 'category_id = ?';
    List<Object?> whereArgs = [categoryId];

    if (subcategoryId != null) {
      whereClause += ' AND subcategory_id = ?';
      whereArgs.add(subcategoryId);
    }

    // Left join user_layouts to order by custom position if available, then position, then sort_order
    final rows = await _db.rawQuery('''
      SELECT items.*, COALESCE(user_layouts.position, items.position, items.sort_order) AS effective_pos
      FROM items
      LEFT JOIN user_layouts ON items.id = user_layouts.tile_id
      WHERE $whereClause
      ORDER BY effective_pos ASC, items.sort_order ASC, items.id ASC
    ''', whereArgs);

    return rows.map((r) {
      final item = Item.fromMap(r);
      final effectivePos = r['effective_pos'] as int?;
      if (effectivePos != null && effectivePos != item.position) {
        return item.copyWith(position: effectivePos);
      }
      return item;
    }).toList();
  }

  @override
  Future<List<Item>> quickAccessItems() async {
    final rows = await _db.query(
      'items',
      where: 'is_quick_access = 1',
      orderBy: 'sort_order, id',
    );
    return rows.map(Item.fromMap).toList();
  }

  @override
  Future<Item?> getItem(int id) async {
    final rows = await _db.query('items', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    return Item.fromMap(rows.first);
  }

  @override
  Future<List<Item>> allItems() async {
    final rows =
        await _db.query('items', orderBy: 'category_id, sort_order, id');
    return rows.map(Item.fromMap).toList();
  }

  @override
  Future<int> addCustomItem({
    required int categoryId,
    required String labelAm,
    String? labelEn,
    String? symbolPath,
    String? audioPath,
    String? wordType,
  }) async {
    final res = await _db.rawQuery(
      'SELECT COALESCE(MAX(sort_order), -1) + 1 AS n FROM items WHERE category_id = ?',
      [categoryId],
    );
    final catRows = await _db.query(
      'categories',
      columns: ['slug'],
      where: 'id = ?',
      whereArgs: [categoryId],
    );
    final catSlug =
        catRows.isEmpty ? null : catRows.first['slug'] as String?;
    final (commCat, tplType) =
        inferCommunicatorMapping(catSlug, wordType: wordType);
    final order = res.first['n'] as int;
    return _db.insert('items', {
      'category_id': categoryId,
      'label_am': labelAm,
      'label_en': labelEn,
      'symbol_path': symbolPath,
      'image_path': symbolPath,
      'audio_path': audioPath,
      'audio_am': audioPath,
      'word_type': wordType,
      'communicator_category': commCat,
      'template_type': tplType,
      'is_custom': 1,
      'sort_order': order,
      'position': order,
    });
  }

  @override
  Future<void> updateCustomItem(
    int id,
    String labelAm, [
    String? labelEn,
    String? symbolPath,
    String? audioPath,
  ]) async {
    await _db.update(
      'items',
      {
        'label_am': labelAm,
        'label_en': labelEn,
        'symbol_path': symbolPath,
        'image_path': symbolPath,
        'audio_path': audioPath,
        'audio_am': audioPath,
      },
      where: 'id = ? AND is_custom = 1',
      whereArgs: [id],
    );
  }

  @override
  Future<void> deleteCustomItem(int id) async {
    await deleteCustomWord(id, deleteMediaFiles: false);
  }

  @override
  Future<int> saveCustomWord(CustomWordInput input, {int? existingId}) async {
    input.validate();
    final targetLegacySlug =
        _legacySlugForCommunicatorCategory(input.communicatorCategory);
    final catRows = await _db.query(
      'categories',
      columns: ['id'],
      where: 'slug = ?',
      whereArgs: [targetLegacySlug],
    );
    final int categoryId;
    if (catRows.isNotEmpty) {
      categoryId = catRows.first['id'] as int;
    } else {
      final anyCat = await _db.query('categories', columns: ['id'], limit: 1);
      if (anyCat.isEmpty) {
        categoryId = await _db.insert('categories', {
          'slug': targetLegacySlug,
          'name_am': targetLegacySlug,
          'name_en': targetLegacySlug,
          'color': 0xFF00838F,
          'sort_order': 0,
        });
      } else {
        categoryId = anyCat.first['id'] as int;
      }
    }

    final cols = _customWordColumns(input, categoryId: categoryId);
    if (existingId != null) {
      await _db.update(
        'items',
        cols,
        where: 'id = ? AND is_custom = 1',
        whereArgs: [existingId],
      );
      return existingId;
    }

    final res = await _db.rawQuery(
      'SELECT COALESCE(MAX(position), -1) + 1 AS n FROM items WHERE communicator_category = ? OR category_id = ?',
      [input.communicatorCategory, categoryId],
    );
    final order = res.first['n'] as int;
    return _db.insert('items', {
      ...cols,
      'is_custom': 1,
      'sort_order': order,
      'position': order,
    });
  }

  @override
  Future<void> deleteCustomWord(int id, {bool deleteMediaFiles = true}) async {
    final existing = await getItem(id);
    if (existing != null && existing.isCustom && deleteMediaFiles) {
      final paths = <String?>{
        existing.imagePath,
        existing.symbolPath,
        existing.audioPath,
        existing.audioEn,
        existing.audioAm,
        existing.audioOm,
        existing.audioTi,
      };
      for (final p in paths) {
        await media_store.deleteFile(p);
      }
    }
    await _db.delete('items', where: 'id = ? AND is_custom = 1', whereArgs: [id]);
    await _db.delete('user_layouts', where: 'tile_id = ?', whereArgs: [id]);
    final key = 'custom:$id';
    await _db.delete('favorites', where: 'tile_key = ?', whereArgs: [key]);
    await _db.delete('recent_tiles', where: 'tile_key = ?', whereArgs: [key]);
    await _db
        .delete('communicator_tile_prefs', where: 'tile_key = ?', whereArgs: [key]);
  }

  @override
  Future<List<String>> getFavoriteKeys() async {
    final rows = await _db.query(
      'favorites',
      columns: ['tile_key'],
      orderBy: 'sort_order ASC, created_at ASC',
    );
    return rows.map((r) => r['tile_key'] as String).toList();
  }

  @override
  Future<bool> toggleFavoriteKey(String tileKey) async {
    final existing = await _db.query(
      'favorites',
      columns: ['tile_key'],
      where: 'tile_key = ?',
      whereArgs: [tileKey],
    );
    if (existing.isNotEmpty) {
      await _db.delete('favorites', where: 'tile_key = ?', whereArgs: [tileKey]);
      return false;
    }
    final maxRow = await _db.rawQuery(
      'SELECT COALESCE(MAX(sort_order), -1) + 1 AS n FROM favorites',
    );
    final nextOrder = maxRow.first['n'] as int;
    await _db.insert('favorites', {
      'tile_key': tileKey,
      'sort_order': nextOrder,
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
    return true;
  }

  @override
  Future<void> setFavoriteOrder(List<String> orderedKeys) async {
    await _db.transaction((txn) async {
      for (int i = 0; i < orderedKeys.length; i++) {
        await txn.update(
          'favorites',
          {'sort_order': i},
          where: 'tile_key = ?',
          whereArgs: [orderedKeys[i]],
        );
      }
    });
  }

  @override
  Future<void> recordRecentTile(String tileKey, {String? spokenText}) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await _db.rawInsert('''
      INSERT INTO recent_tiles(tile_key, spoken_text, use_count, used_at)
      VALUES (?, ?, 1, ?)
      ON CONFLICT(tile_key) DO UPDATE SET
        spoken_text = COALESCE(excluded.spoken_text, recent_tiles.spoken_text),
        use_count = recent_tiles.use_count + 1,
        used_at = excluded.used_at
    ''', [tileKey, spokenText, now]);
    await _db.rawDelete('''
      DELETE FROM recent_tiles
      WHERE tile_key NOT IN (
        SELECT tile_key FROM recent_tiles ORDER BY used_at DESC LIMIT 50
      )
    ''');
  }

  @override
  Future<List<RecentTileEntry>> getRecentTileEntries({int limit = 24}) async {
    final rows = await _db.query(
      'recent_tiles',
      orderBy: 'used_at DESC',
      limit: limit,
    );
    return rows.map(RecentTileEntry.fromMap).toList();
  }

  @override
  Future<void> clearRecentTiles() => _db.delete('recent_tiles');

  @override
  Future<Map<String, CommunicatorTilePref>> getCommunicatorTilePrefs() async {
    final rows = await _db.query('communicator_tile_prefs');
    return {
      for (final r in rows)
        r['tile_key'] as String: CommunicatorTilePref.fromMap(r),
    };
  }

  @override
  Future<void> setTileHidden(
    String tileKey,
    bool hidden, {
    String? communicatorCategory,
  }) async {
    final existing = await _db.query(
      'communicator_tile_prefs',
      where: 'tile_key = ?',
      whereArgs: [tileKey],
    );
    if (existing.isEmpty) {
      await _db.insert('communicator_tile_prefs', {
        'tile_key': tileKey,
        'communicator_category': communicatorCategory,
        'is_hidden': hidden ? 1 : 0,
      });
    } else {
      await _db.update(
        'communicator_tile_prefs',
        {
          'is_hidden': hidden ? 1 : 0,
          if (communicatorCategory != null)
            'communicator_category': communicatorCategory,
        },
        where: 'tile_key = ?',
        whereArgs: [tileKey],
      );
    }
    if (tileKey.startsWith('custom:')) {
      final id = int.tryParse(tileKey.substring(7));
      if (id != null) {
        await _db.update(
          'items',
          {'is_hidden': hidden ? 1 : 0},
          where: 'id = ? AND is_custom = 1',
          whereArgs: [id],
        );
      }
    }
  }

  @override
  Future<void> saveCommunicatorCategoryOrder(
    String communicatorCategory,
    List<String> orderedTileKeys,
  ) async {
    await _db.transaction((txn) async {
      for (int i = 0; i < orderedTileKeys.length; i++) {
        final key = orderedTileKeys[i];
        await txn.rawInsert('''
          INSERT INTO communicator_tile_prefs(tile_key, communicator_category, custom_position, is_hidden)
          VALUES (?, ?, ?, 0)
          ON CONFLICT(tile_key) DO UPDATE SET
            communicator_category = excluded.communicator_category,
            custom_position = excluded.custom_position
        ''', [key, communicatorCategory, i]);
        if (key.startsWith('custom:')) {
          final id = int.tryParse(key.substring(7));
          if (id != null) {
            await txn.update(
              'items',
              {'position': i},
              where: 'id = ? AND is_custom = 1',
              whereArgs: [id],
            );
          }
        }
      }
    });
  }

  @override
  Future<void> saveUserLayout(int tileId, int position) async {
    await _db.insert(
      'user_layouts',
      {'tile_id': tileId, 'position': position},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> saveUserLayouts(Map<int, int> positions) async {
    await _db.transaction((txn) async {
      for (final entry in positions.entries) {
        await txn.insert(
          'user_layouts',
          {'tile_id': entry.key, 'position': entry.value},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  @override
  Future<Map<int, int>> getUserLayouts() async {
    final rows = await _db.query('user_layouts');
    return {
      for (final r in rows) r['tile_id'] as int: r['position'] as int,
    };
  }

  @override
  Future<void> saveSentence(List<int> tileIds, String text) async {
    await _db.insert('saved_sentences', {
      'tile_ids': jsonEncode(tileIds),
      'sentence_text': text,
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
  }

  @override
  Future<List<SavedSentence>> getSavedSentences() async {
    final rows = await _db.query('saved_sentences', orderBy: 'created_at DESC');
    return rows.map(SavedSentence.fromMap).toList();
  }

  @override
  Future<void> deleteSavedSentence(int id) =>
      _db.delete('saved_sentences', where: 'id = ?', whereArgs: [id]);

  @override
  Future<AppSettings> loadSettings() async {
    final rows = await _db.query('settings');
    final m = {for (final r in rows) r['name'] as String: r['value'] as String};
    final bool hasOnboarding = m.containsKey('onboarding_completed');
    return AppSettings(
      gridColumns: int.tryParse(m['grid_columns'] ?? '') ?? 5,
      touchDelayMs: int.tryParse(m['touch_delay_ms'] ?? '') ?? 0,
      clipGapMs: int.tryParse(m['clip_gap_ms'] ?? '') ?? 80,
      highContrast: (m['high_contrast'] ?? 'false') == 'true',
      textSize: int.tryParse(m['text_size'] ?? '') ?? 0,
      editMode: (m['edit_mode'] ?? 'false') == 'true',
      layoutMode: m['layout_mode'] ?? 'advanced',
      activeProfile: m['active_profile'] ?? 'general',
      hasCompletedOnboarding:
          hasOnboarding ? m['onboarding_completed'] == 'true' : false,
      playEmergencyAlertTone: (m['play_emergency_alert_tone'] ?? 'true') == 'true',
      orientationPreference: m['orientation_preference'] ?? 'auto',
      keepScreenAwake: (m['keep_screen_awake'] ?? 'false') == 'true',
      animateSymbols: (m['animate_symbols'] ?? 'true') == 'true',
      language: AppSettings.supportedLanguages.contains(m['app_language'])
          ? m['app_language']!
          : 'am',
      showPredictionStrip: (m['show_prediction_strip'] ?? 'false') == 'true',
      showAmharicKeyboard: (m['show_amharic_keyboard'] ?? 'false') == 'true',
    );
  }

  @override
  Future<void> saveSetting(String name, String value) => _db.insert(
        'settings',
        {'name': name, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

  @override
  Future<String?> getSetting(String name) async {
    final rows =
        await _db.query('settings', where: 'name = ?', whereArgs: [name]);
    if (rows.isEmpty) return null;
    return rows.first['value'] as String;
  }

  @override
  Future<void> resetAllData() async {
    await _db.transaction((txn) async {
      await txn.delete('user_layouts');
      await txn.delete('saved_sentences');
      await txn.delete('favorites');
      await txn.delete('recent_tiles');
      await txn.delete('communicator_tile_prefs');
      await txn.delete('items', where: 'is_custom = 1');
      await txn.delete(
        'settings',
        where:
            "name NOT IN ('seed_version', 'edit_pin', 'dedicated_mode_pin_hash', 'dedicated_mode_enabled', 'dedicated_mode_keep_awake', 'reg_name', 'reg_phone', 'reg_agreed_at', 'trial_start_date', 'trial_end_date', 'trial_last_opened_date', 'reg_synced', 'auth_pin_hash', 'auth_signed_in', 'auth_device_id', 'sub_status', 'sub_plan', 'sub_token', 'sub_tx_id', 'sub_purchased_at', 'sub_expires_at', 'sub_last_verified_at', 'sub_trial_used')",
      );
    });
  }

  @override
  Future<Map<String, dynamic>> exportBackup() async {
    final customRows = await _db.query('items', where: 'is_custom = 1');
    final customItems = customRows.map((r) => {
      'category_id': r['category_id'],
      'label_am': r['label_am'],
      'label_en': r['label_en'],
      'label_om': r['label_om'],
      'label_ti': r['label_ti'],
      'symbol_path': r['symbol_path'],
      'image_path': r['image_path'] ?? r['symbol_path'],
      'audio_path': r['audio_path'],
      'audio_en': r['audio_en'],
      'audio_am': r['audio_am'],
      'audio_om': r['audio_om'],
      'audio_ti': r['audio_ti'],
      'word_type': r['word_type'],
      'communicator_category': r['communicator_category'],
      'template_type': r['template_type'],
      'article_en': r['article_en'],
      'article_am': r['article_am'],
      'article_om': r['article_om'],
      'article_ti': r['article_ti'],
      'is_plural_en': r['is_plural_en'],
      'is_plural_am': r['is_plural_am'],
      'is_plural_om': r['is_plural_om'],
      'is_plural_ti': r['is_plural_ti'],
      'sentence_override_en': r['sentence_override_en'],
      'sentence_override_am': r['sentence_override_am'],
      'sentence_override_om': r['sentence_override_om'],
      'sentence_override_ti': r['sentence_override_ti'],
      'is_hidden': r['is_hidden'],
      'sort_order': r['sort_order'],
      'position': r['position'],
    }).toList();

    final layouts = await getUserLayouts();
    final sentences = await getSavedSentences();
    final settingsRows = await _db.query('settings');
    final settings = {for (final r in settingsRows) r['name'] as String: r['value'] as String};
    final favRows = await _db.query('favorites', orderBy: 'sort_order ASC, created_at ASC');
    final recentRows = await _db.query('recent_tiles', orderBy: 'used_at DESC');
    final prefRows = await _db.query('communicator_tile_prefs');
    final mediaFiles = _collectCustomMediaFiles(
      customItems,
      tileOverridesJson: settings[kCommunicatorTileOverridesSettingKey],
    );

    return {
      'version': 1,
      'exported_at': DateTime.now().toIso8601String(),
      'custom_items': customItems,
      'custom_media_files': mediaFiles,
      'user_layouts': layouts.map((k, v) => MapEntry(k.toString(), v)),
      'saved_sentences': sentences.map((s) => s.toMap()).toList(),
      'settings': settings,
      'favorites': favRows,
      'recent_tiles': recentRows,
      'communicator_tile_prefs': prefRows,
    };
  }

  @override
  Future<void> importBackup(
    Map<String, dynamic> data, {
    Directory? mediaDirOverride,
  }) async {
    final restoredPaths = await _restoreCustomMediaFiles(
      data['custom_media_files'],
      mediaDirOverride: mediaDirOverride,
    );
    await _db.transaction((txn) async {
      if (data['custom_items'] is List) {
        for (final item in data['custom_items'] as List) {
          if (item is Map) {
            final rawSym = (item['image_path'] ?? item['symbol_path']) as String?;
            final symPath = _remapPath(rawSym, restoredPaths);
            final audioEn = _remapPath(item['audio_en'] as String?, restoredPaths);
            final audioAm = _remapPath(
              (item['audio_am'] ?? item['audio_path']) as String?,
              restoredPaths,
            );
            final audioOm = _remapPath(item['audio_om'] as String?, restoredPaths);
            final audioTi = _remapPath(item['audio_ti'] as String?, restoredPaths);
            final audioPath = _remapPath(item['audio_path'] as String?, restoredPaths) ?? audioAm;
            await txn.insert('items', {
              'category_id': item['category_id'] ?? 1,
              'label_am': item['label_am'] ?? '',
              'label_en': item['label_en'],
              'label_om': item['label_om'],
              'label_ti': item['label_ti'],
              'symbol_path': symPath,
              'image_path': symPath,
              'audio_path': audioPath,
              'audio_en': audioEn,
              'audio_am': audioAm,
              'audio_om': audioOm,
              'audio_ti': audioTi,
              'word_type': item['word_type'],
              'communicator_category': item['communicator_category'],
              'template_type': item['template_type'],
              'article_en': item['article_en'] ?? '',
              'article_am': item['article_am'] ?? '',
              'article_om': item['article_om'] ?? '',
              'article_ti': item['article_ti'] ?? '',
              'is_plural_en': (item['is_plural_en'] == 1 || item['is_plural_en'] == true) ? 1 : 0,
              'is_plural_am': (item['is_plural_am'] == 1 || item['is_plural_am'] == true) ? 1 : 0,
              'is_plural_om': (item['is_plural_om'] == 1 || item['is_plural_om'] == true) ? 1 : 0,
              'is_plural_ti': (item['is_plural_ti'] == 1 || item['is_plural_ti'] == true) ? 1 : 0,
              'sentence_override_en': item['sentence_override_en'],
              'sentence_override_am': item['sentence_override_am'],
              'sentence_override_om': item['sentence_override_om'],
              'sentence_override_ti': item['sentence_override_ti'],
              'is_hidden': (item['is_hidden'] == 1 || item['is_hidden'] == true) ? 1 : 0,
              'is_custom': 1,
              'sort_order': item['sort_order'] ?? 0,
              'position': item['position'] ?? 0,
            });
          }
        }
      }

      if (data['user_layouts'] is Map) {
        final layouts = data['user_layouts'] as Map;
        for (final entry in layouts.entries) {
          final tileId = int.tryParse(entry.key.toString());
          final pos = int.tryParse(entry.value.toString());
          if (tileId != null && pos != null) {
            await txn.insert(
              'user_layouts',
              {'tile_id': tileId, 'position': pos},
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
          }
        }
      }

      if (data['saved_sentences'] is List) {
        for (final s in data['saved_sentences'] as List) {
          if (s is Map) {
            await txn.insert('saved_sentences', {
              'tile_ids': s['tile_ids'] is String ? s['tile_ids'] : jsonEncode(s['tile_ids'] ?? []),
              'sentence_text': s['sentence_text'] ?? '',
              'created_at': s['created_at'] ?? DateTime.now().millisecondsSinceEpoch,
            });
          }
        }
      }

      if (data['settings'] is Map) {
        final settings = data['settings'] as Map;
        for (final entry in settings.entries) {
          final key = entry.key.toString();
          var val = entry.value.toString();
          if (key == kCommunicatorTileOverridesSettingKey) {
            val = _remapTileOverridesJson(val, restoredPaths);
          }
          await txn.insert(
            'settings',
            {'name': key, 'value': val},
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }

      if (data['favorites'] is List) {
        for (int idx = 0; idx < (data['favorites'] as List).length; idx++) {
          final f = (data['favorites'] as List)[idx];
          if (f is String) {
            await txn.insert(
              'favorites',
              {
                'tile_key': f,
                'sort_order': idx,
                'created_at': DateTime.now().millisecondsSinceEpoch,
              },
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
          } else if (f is Map && f['tile_key'] != null) {
            await txn.insert(
              'favorites',
              {
                'tile_key': f['tile_key'].toString(),
                'sort_order': (f['sort_order'] as num?)?.toInt() ?? idx,
                'created_at': (f['created_at'] as num?)?.toInt() ??
                    DateTime.now().millisecondsSinceEpoch,
              },
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
          }
        }
      }

      if (data['recent_tiles'] is List) {
        for (final r in data['recent_tiles'] as List) {
          if (r is Map && r['tile_key'] != null) {
            await txn.insert(
              'recent_tiles',
              {
                'tile_key': r['tile_key'].toString(),
                'spoken_text': r['spoken_text']?.toString(),
                'use_count': (r['use_count'] as num?)?.toInt() ?? 1,
                'used_at': (r['used_at'] as num?)?.toInt() ??
                    DateTime.now().millisecondsSinceEpoch,
              },
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
          }
        }
      }

      if (data['communicator_tile_prefs'] is List) {
        for (final p in data['communicator_tile_prefs'] as List) {
          if (p is Map && p['tile_key'] != null) {
            await txn.insert(
              'communicator_tile_prefs',
              {
                'tile_key': p['tile_key'].toString(),
                'communicator_category': p['communicator_category']?.toString(),
                'custom_position': (p['custom_position'] as num?)?.toInt(),
                'is_hidden':
                    (p['is_hidden'] == 1 || p['is_hidden'] == true) ? 1 : 0,
              },
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
          }
        }
      }
    });
  }

  @override
  Future<void> recordSentenceTransitions(List<Item> items) async {
    if (items.isEmpty) return;
    await _db.transaction((txn) async {
      for (int i = 0; i < items.length; i++) {
        final next = items[i].labelAm.trim();
        if (next.isEmpty) continue;
        final prev1 = i >= 1 ? items[i - 1].labelAm.trim() : '';
        final prev2 = i >= 2 ? items[i - 2].labelAm.trim() : '';
        await txn.rawInsert('''
          INSERT INTO word_transitions(prev2, prev1, next_label, count)
          VALUES (?, ?, ?, 1)
          ON CONFLICT(prev2, prev1, next_label)
          DO UPDATE SET count = count + 1
        ''', [prev2, prev1, next]);
        if (prev2.isNotEmpty) {
          // Also record the bigram fallback ('', prev1 -> next)
          await txn.rawInsert('''
            INSERT INTO word_transitions(prev2, prev1, next_label, count)
            VALUES ('', ?, ?, 1)
            ON CONFLICT(prev2, prev1, next_label)
            DO UPDATE SET count = count + 1
          ''', [prev1, next]);
        }
      }
    });
  }

  @override
  Future<Map<String, int>> getNextWordCounts(String prev2, String prev1) async {
    final counts = <String, int>{};
    if (prev2.isNotEmpty) {
      final triRows = await _db.query(
        'word_transitions',
        columns: ['next_label', 'count'],
        where: 'prev2 = ? AND prev1 = ?',
        whereArgs: [prev2, prev1],
      );
      for (final row in triRows) {
        final label = row['next_label'] as String;
        final c = (row['count'] as int?) ?? 0;
        counts[label] = (counts[label] ?? 0) + c * 2;
      }
    }
    final biRows = await _db.query(
      'word_transitions',
      columns: ['next_label', 'count'],
      where: 'prev2 = ? AND prev1 = ?',
      whereArgs: ['', prev1],
    );
    for (final row in biRows) {
      final label = row['next_label'] as String;
      final c = (row['count'] as int?) ?? 0;
      counts[label] = (counts[label] ?? 0) + c;
    }
    return counts;
  }
}

/// Fallback offline repository when running on desktop or test environments where sqflite is unavailable.
class InMemoryRepository implements Repository {
  InMemoryRepository(this._categories, this._subcategories, this._items);

  final List<Category> _categories;
  final List<Subcategory> _subcategories;
  final List<Item> _items;
  final Map<int, int> _userLayouts = {};
  final List<SavedSentence> _savedSentences = [];
  final Map<String, String> _settings = {};
  final Map<String, Map<String, int>> _transitions = {};
  final List<String> _favoriteKeys = [];
  final Map<String, RecentTileEntry> _recentTiles = {};
  final Map<String, CommunicatorTilePref> _tilePrefs = {};

  static Future<InMemoryRepository> loadFromSeed({AssetBundle? bundle}) async {
    final source = bundle ?? rootBundle;
    final str = await source.loadString(
      'assets/seed/vocabulary.json',
      cache: false,
    );
    final data = jsonDecode(str) as Map<String, dynamic>;
    final categories = <Category>[];
    final subcategories = <Subcategory>[];
    final items = <Item>[];

    var catId = 1;
    var subcatId = 1;
    var itemId = 1;

    for (final c in data['categories'] as List) {
      final cat = c as Map<String, dynamic>;
      final slug = cat['slug'] as String;
      final currentCatId = catId++;
      categories.add(Category(
        id: currentCatId,
        slug: slug,
        nameAm: cat['name_am'] as String,
        nameEn: (cat['name_en'] as String?) ?? '',
        nameOm: cat['name_om'] as String?,
        nameTi: cat['name_ti'] as String?,
        color: int.parse((cat['color'] as String).replaceFirst('#', ''),
                radix: 16) |
            0xFF000000,
        sortOrder: categories.length,
        icon: cat['icon'] as String?,
      ));

      final subcatMap = <String, int>{};
      if (cat['subcategories'] != null) {
        for (final s in cat['subcategories'] as List) {
          final sub = s as Map<String, dynamic>;
          final subSlug = sub['slug'] as String;
          final currentSubId = subcatId++;
          subcategories.add(Subcategory(
            id: currentSubId,
            categoryId: currentCatId,
            slug: subSlug,
            nameAm: sub['name_am'] as String,
            nameEn: sub['name_en'] as String?,
            nameOm: sub['name_om'] as String?,
            nameTi: sub['name_ti'] as String?,
            icon: sub['icon'] as String?,
            sortOrder: subcategories.length,
          ));
          subcatMap[subSlug] = currentSubId;
        }
      }

      var itemOrder = 0;
      for (final i in cat['items'] as List) {
        final item = i as Map<String, dynamic>;
        final rawSlug = item['slug'] as String;
        final itemSlug = '$slug.$rawSlug';
        final subSlug = item['subcategory'] as String?;
        final currentSubcatId = subSlug != null ? subcatMap[subSlug] : null;

        final ov = item['sentence_override'] as Map<String, dynamic>?;
        final symPath = item['symbol'] as String? ?? 'symbols/$rawSlug.png';
        final audPath = item['audio'] as String? ?? 'audio/am/$rawSlug.mp3';

        items.add(Item(
          id: itemId++,
          categoryId: currentCatId,
          subcategoryId: currentSubcatId,
          slug: itemSlug,
          labelAm: item['am'] as String,
          labelEn: item['en'] as String?,
          labelOm: item['om'] as String?,
          labelTi: item['ti'] as String?,
          symbolPath: symPath,
          audioPath: audPath,
          ttsText: (item['tts_text'] ?? item['am']) as String?,
          wordType: item['word_type'] as String?,
          grammarRole: item['grammar_role'] as String?,
          personGender: item['person_gender'] as String?,
          semanticTags: (item['semantic_tags'] as List?)
                  ?.map((e) => e.toString())
                  .toList() ??
              const [],
          acceptsTags: (item['accepts_tags'] as List?)
                  ?.map((e) => e.toString())
                  .toList() ??
              const [],
          hasRelated: item['has_related'] == true,
          relatedJson: item['related'] != null ? jsonEncode(item['related']) : null,
          isQuickAccess: item['quick_access'] == true,
          position: itemOrder,
          isCustom: false,
          articleEn: (item['article'] as String?) ?? '',
          articleAm: (item['article_am'] as String?) ?? '',
          articleOm: (item['article_om'] as String?) ?? '',
          articleTi: (item['article_ti'] as String?) ?? '',
          isPluralEn: item['is_plural'] == true,
          isPluralAm: item['is_plural_am'] == true,
          isPluralOm: item['is_plural_om'] == true,
          isPluralTi: item['is_plural_ti'] == true,
          sentenceOverrideEn: ov?['en'] as String?,
          sentenceOverrideAm: ov?['am'] as String?,
          sentenceOverrideOm: ov?['om'] as String?,
          sentenceOverrideTi: ov?['ti'] as String?,
          audioEn: 'audio/en/$rawSlug.mp3',
          audioAm: audPath,
          audioOm: 'audio/om/$rawSlug.mp3',
          audioTi: 'audio/ti/$rawSlug.mp3',
          imagePath: symPath,
          communicatorCategory: item['communicator_category'] as String?,
          alsoInCategories: (item['also_in_categories'] as List?)
                  ?.map((e) => e.toString())
                  .toList() ??
              const [],
          templateType: item['template_type'] as String?,
          isHidden: false,
          placeholderSymbol: item['placeholder_symbol'] == true,
          needsNativeReview: ov?['needs_native_review'] == true,
        ));
        itemOrder++;
      }
    }
    return InMemoryRepository(categories, subcategories, items);
  }

  @override
  Future<List<Category>> categories() async => List.unmodifiable(_categories);

  @override
  Future<List<Subcategory>> subcategories(int categoryId) async =>
      _subcategories.where((s) => s.categoryId == categoryId).toList();

  @override
  Future<List<Item>> items(int categoryId, {int? subcategoryId}) async {
    final filtered = _items.where((it) {
      if (it.categoryId != categoryId) return false;
      if (subcategoryId != null && it.subcategoryId != subcategoryId) return false;
      return true;
    }).map((it) {
      final overridePos = _userLayouts[it.id];
      if (overridePos != null) {
        return it.copyWith(position: overridePos);
      }
      return it;
    }).toList();

    filtered.sort((a, b) {
      final cmp = a.position.compareTo(b.position);
      if (cmp != 0) return cmp;
      return a.id.compareTo(b.id);
    });
    return filtered;
  }

  @override
  Future<List<Item>> quickAccessItems() async =>
      _items.where((it) => it.isQuickAccess).toList();

  @override
  Future<Item?> getItem(int id) async {
    for (final it in _items) {
      if (it.id == id) return it;
    }
    return null;
  }

  @override
  Future<List<Item>> allItems() async => List.unmodifiable(_items);

  @override
  Future<int> addCustomItem({
    required int categoryId,
    required String labelAm,
    String? labelEn,
    String? symbolPath,
    String? audioPath,
    String? wordType,
  }) async {
    final id = _items.isEmpty ? 1 : (_items.map((e) => e.id).reduce((a, b) => a > b ? a : b) + 1);
    final catSlug = _categories.where((c) => c.id == categoryId).firstOrNull?.slug;
    final (commCat, tplType) = inferCommunicatorMapping(catSlug, wordType: wordType);
    _items.add(Item(
      id: id,
      categoryId: categoryId,
      labelAm: labelAm,
      labelEn: labelEn,
      symbolPath: symbolPath,
      imagePath: symbolPath,
      audioPath: audioPath,
      audioAm: audioPath,
      wordType: wordType,
      communicatorCategory: commCat,
      templateType: tplType,
      position: _items.length,
      isCustom: true,
    ));
    return id;
  }

  @override
  Future<void> updateCustomItem(
    int id,
    String labelAm, [
    String? labelEn,
    String? symbolPath,
    String? audioPath,
  ]) async {
    final index = _items.indexWhere((it) => it.id == id && it.isCustom);
    if (index != -1) {
      final old = _items[index];
      _items[index] = old.copyWith(
        labelAm: labelAm,
        labelEn: labelEn,
        symbolPath: symbolPath,
        imagePath: symbolPath,
        audioPath: audioPath,
        audioAm: audioPath,
      );
    }
  }

  @override
  Future<void> deleteCustomItem(int id) async {
    await deleteCustomWord(id, deleteMediaFiles: false);
  }

  @override
  Future<int> saveCustomWord(CustomWordInput input, {int? existingId}) async {
    input.validate();
    final targetLegacySlug =
        _legacySlugForCommunicatorCategory(input.communicatorCategory);
    final cat = _categories
            .where((c) => c.slug == targetLegacySlug)
            .firstOrNull ??
        _categories.firstOrNull;
    final catId = cat?.id ?? 1;
    final cols = _customWordColumns(input, categoryId: catId);

    if (existingId != null) {
      final index = _items.indexWhere((it) => it.id == existingId && it.isCustom);
      if (index != -1) {
        final old = _items[index];
        _items[index] = Item.fromMap({
          ...old.toMap(),
          ...cols,
          'id': existingId,
          'is_custom': 1,
        });
      }
      return existingId;
    }

    final id = _items.isEmpty
        ? 1
        : (_items.map((e) => e.id).reduce((a, b) => a > b ? a : b) + 1);
    final pos = _items
        .where((it) => it.communicatorCategory == input.communicatorCategory)
        .length;
    _items.add(Item.fromMap({
      ...cols,
      'id': id,
      'is_custom': 1,
      'sort_order': pos,
      'position': pos,
    }));
    return id;
  }

  @override
  Future<void> deleteCustomWord(int id, {bool deleteMediaFiles = true}) async {
    final idx = _items.indexWhere((it) => it.id == id && it.isCustom);
    if (idx != -1) {
      final existing = _items[idx];
      if (deleteMediaFiles) {
        final paths = <String?>{
          existing.imagePath,
          existing.symbolPath,
          existing.audioPath,
          existing.audioEn,
          existing.audioAm,
          existing.audioOm,
          existing.audioTi,
        };
        for (final p in paths) {
          await media_store.deleteFile(p);
        }
      }
      _items.removeAt(idx);
    }
    _userLayouts.remove(id);
    final key = 'custom:$id';
    _favoriteKeys.remove(key);
    _recentTiles.remove(key);
    _tilePrefs.remove(key);
  }

  @override
  Future<List<String>> getFavoriteKeys() async => List.unmodifiable(_favoriteKeys);

  @override
  Future<bool> toggleFavoriteKey(String tileKey) async {
    if (_favoriteKeys.contains(tileKey)) {
      _favoriteKeys.remove(tileKey);
      return false;
    }
    _favoriteKeys.add(tileKey);
    return true;
  }

  @override
  Future<void> setFavoriteOrder(List<String> orderedKeys) async {
    final existingSet = _favoriteKeys.toSet();
    final next = <String>[
      for (final k in orderedKeys)
        if (existingSet.contains(k)) k,
      for (final k in _favoriteKeys)
        if (!orderedKeys.contains(k)) k,
    ];
    _favoriteKeys
      ..clear()
      ..addAll(next);
  }

  @override
  Future<void> recordRecentTile(String tileKey, {String? spokenText}) async {
    final prev = _recentTiles[tileKey];
    _recentTiles[tileKey] = RecentTileEntry(
      tileKey: tileKey,
      spokenText: spokenText ?? prev?.spokenText,
      useCount: (prev?.useCount ?? 0) + 1,
      usedAt: DateTime.now().millisecondsSinceEpoch,
    );
    if (_recentTiles.length > 50) {
      final sorted = _recentTiles.values.toList()
        ..sort((a, b) => b.usedAt.compareTo(a.usedAt));
      _recentTiles
        ..clear()
        ..addEntries(sorted.take(50).map((e) => MapEntry(e.tileKey, e)));
    }
  }

  @override
  Future<List<RecentTileEntry>> getRecentTileEntries({int limit = 24}) async {
    final entries = _recentTiles.values.toList()
      ..sort((a, b) => b.usedAt.compareTo(a.usedAt));
    return entries.take(limit).toList();
  }

  @override
  Future<void> clearRecentTiles() async => _recentTiles.clear();

  @override
  Future<Map<String, CommunicatorTilePref>> getCommunicatorTilePrefs() async =>
      Map.unmodifiable(_tilePrefs);

  @override
  Future<void> setTileHidden(
    String tileKey,
    bool hidden, {
    String? communicatorCategory,
  }) async {
    final prev = _tilePrefs[tileKey];
    _tilePrefs[tileKey] = CommunicatorTilePref(
      tileKey: tileKey,
      communicatorCategory: communicatorCategory ?? prev?.communicatorCategory,
      customPosition: prev?.customPosition,
      isHidden: hidden,
    );
    if (tileKey.startsWith('custom:')) {
      final id = int.tryParse(tileKey.substring(7));
      if (id != null) {
        final index = _items.indexWhere((it) => it.id == id && it.isCustom);
        if (index != -1) {
          _items[index] = _items[index].copyWith(isHidden: hidden);
        }
      }
    }
  }

  @override
  Future<void> saveCommunicatorCategoryOrder(
    String communicatorCategory,
    List<String> orderedTileKeys,
  ) async {
    for (int i = 0; i < orderedTileKeys.length; i++) {
      final key = orderedTileKeys[i];
      final prev = _tilePrefs[key];
      _tilePrefs[key] = CommunicatorTilePref(
        tileKey: key,
        communicatorCategory: communicatorCategory,
        customPosition: i,
        isHidden: prev?.isHidden ?? false,
      );
      if (key.startsWith('custom:')) {
        final id = int.tryParse(key.substring(7));
        if (id != null) {
          final idx = _items.indexWhere((it) => it.id == id && it.isCustom);
          if (idx != -1) {
            _items[idx] = _items[idx].copyWith(position: i);
          }
        }
      }
    }
  }

  @override
  Future<void> saveUserLayout(int tileId, int position) async {
    _userLayouts[tileId] = position;
  }

  @override
  Future<void> saveUserLayouts(Map<int, int> positions) async {
    _userLayouts.addAll(positions);
  }

  @override
  Future<Map<int, int>> getUserLayouts() async => Map.unmodifiable(_userLayouts);

  @override
  Future<void> saveSentence(List<int> tileIds, String text) async {
    _savedSentences.insert(
      0,
      SavedSentence(
        id: _savedSentences.length + 1,
        tileIds: tileIds,
        sentenceText: text,
        createdAt: DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  @override
  Future<List<SavedSentence>> getSavedSentences() async =>
      List.unmodifiable(_savedSentences);

  @override
  Future<void> deleteSavedSentence(int id) async {
    _savedSentences.removeWhere((s) => s.id == id);
  }

  @override
  Future<AppSettings> loadSettings() async {
    final bool hasOnboarding = _settings.containsKey('onboarding_completed');
    return AppSettings(
      gridColumns: int.tryParse(_settings['grid_columns'] ?? '') ?? 5,
      touchDelayMs: int.tryParse(_settings['touch_delay_ms'] ?? '') ?? 0,
      clipGapMs: int.tryParse(_settings['clip_gap_ms'] ?? '') ?? 80,
      highContrast: (_settings['high_contrast'] ?? 'false') == 'true',
      textSize: int.tryParse(_settings['text_size'] ?? '') ?? 0,
      editMode: (_settings['edit_mode'] ?? 'false') == 'true',
      layoutMode: _settings['layout_mode'] ?? 'advanced',
      activeProfile: _settings['active_profile'] ?? 'general',
      hasCompletedOnboarding:
          hasOnboarding ? _settings['onboarding_completed'] == 'true' : false,
      playEmergencyAlertTone: (_settings['play_emergency_alert_tone'] ?? 'true') == 'true',
      orientationPreference: _settings['orientation_preference'] ?? 'auto',
      keepScreenAwake: (_settings['keep_screen_awake'] ?? 'false') == 'true',
      animateSymbols: (_settings['animate_symbols'] ?? 'true') == 'true',
      language: AppSettings.supportedLanguages.contains(_settings['app_language'])
          ? _settings['app_language']!
          : 'am',
      showPredictionStrip:
          (_settings['show_prediction_strip'] ?? 'false') == 'true',
      showAmharicKeyboard:
          (_settings['show_amharic_keyboard'] ?? 'false') == 'true',
    );
  }

  @override
  Future<void> saveSetting(String name, String value) async {
    _settings[name] = value;
  }

  @override
  Future<String?> getSetting(String name) async => _settings[name];

  @override
  Future<void> resetAllData() async {
    const preservedKeys = {
      'seed_version',
      'reg_name',
      'reg_phone',
      'reg_agreed_at',
      'trial_start_date',
      'trial_end_date',
      'trial_last_opened_date',
      'reg_synced',
    };
    final preserved = <String, String>{
      for (final k in preservedKeys)
        if (_settings.containsKey(k)) k: _settings[k]!,
    };
    _userLayouts.clear();
    _savedSentences.clear();
    _favoriteKeys.clear();
    _recentTiles.clear();
    _tilePrefs.clear();
    _items.removeWhere((it) => it.isCustom);
    _settings
      ..clear()
      ..addAll(preserved);
    await reloadFromSeed();
  }

  Future<void> reloadFromSeed() async {
    try {
      final fresh = await InMemoryRepository.loadFromSeed();
      final customItems = _items.where((it) => it.isCustom).toList();
      _categories
        ..clear()
        ..addAll(fresh._categories);
      _subcategories
        ..clear()
        ..addAll(fresh._subcategories);
      _items
        ..clear()
        ..addAll(fresh._items)
        ..addAll(customItems);
    } catch (_) {}
  }

  @override
  Future<Map<String, dynamic>> exportBackup() async {
    final customItems = _items.where((it) => it.isCustom).map((it) => {
      'category_id': it.categoryId,
      'label_am': it.labelAm,
      'label_en': it.labelEn,
      'label_om': it.labelOm,
      'label_ti': it.labelTi,
      'symbol_path': it.symbolPath,
      'image_path': it.effectiveImagePath,
      'audio_path': it.audioPath,
      'audio_en': it.audioEn,
      'audio_am': it.audioAm,
      'audio_om': it.audioOm,
      'audio_ti': it.audioTi,
      'word_type': it.wordType,
      'communicator_category': it.communicatorCategory,
      'template_type': it.templateType,
      'article_en': it.articleEn,
      'article_am': it.articleAm,
      'article_om': it.articleOm,
      'article_ti': it.articleTi,
      'is_plural_en': it.isPluralEn ? 1 : 0,
      'is_plural_am': it.isPluralAm ? 1 : 0,
      'is_plural_om': it.isPluralOm ? 1 : 0,
      'is_plural_ti': it.isPluralTi ? 1 : 0,
      'sentence_override_en': it.sentenceOverrideEn,
      'sentence_override_am': it.sentenceOverrideAm,
      'sentence_override_om': it.sentenceOverrideOm,
      'sentence_override_ti': it.sentenceOverrideTi,
      'is_hidden': it.isHidden ? 1 : 0,
      'sort_order': it.position,
      'position': it.position,
    }).toList();

    final mediaFiles = _collectCustomMediaFiles(
      customItems,
      tileOverridesJson: _settings[kCommunicatorTileOverridesSettingKey],
    );
    return {
      'version': 1,
      'exported_at': DateTime.now().toIso8601String(),
      'custom_items': customItems,
      'custom_media_files': mediaFiles,
      'user_layouts': _userLayouts.map((k, v) => MapEntry(k.toString(), v)),
      'saved_sentences': _savedSentences.map((s) => s.toMap()).toList(),
      'settings': Map<String, String>.from(_settings),
      'favorites': [
        for (int i = 0; i < _favoriteKeys.length; i++)
          {'tile_key': _favoriteKeys[i], 'sort_order': i},
      ],
      'recent_tiles': _recentTiles.values.map((e) => e.toMap()).toList(),
      'communicator_tile_prefs':
          _tilePrefs.values.map((e) => e.toMap()).toList(),
    };
  }

  @override
  Future<void> importBackup(
    Map<String, dynamic> data, {
    Directory? mediaDirOverride,
  }) async {
    final restoredPaths = await _restoreCustomMediaFiles(
      data['custom_media_files'],
      mediaDirOverride: mediaDirOverride,
    );
    if (data['custom_items'] is List) {
      for (final item in data['custom_items'] as List) {
        if (item is Map) {
          final id = _items.isEmpty
              ? 1
              : (_items.map((e) => e.id).reduce((a, b) => a > b ? a : b) + 1);
          final rawSym = (item['image_path'] ?? item['symbol_path']) as String?;
          final symPath = _remapPath(rawSym, restoredPaths);
          final audioEn = _remapPath(item['audio_en'] as String?, restoredPaths);
          final audioAm = _remapPath(
            (item['audio_am'] ?? item['audio_path']) as String?,
            restoredPaths,
          );
          final audioOm = _remapPath(item['audio_om'] as String?, restoredPaths);
          final audioTi = _remapPath(item['audio_ti'] as String?, restoredPaths);
          final audioPath = _remapPath(item['audio_path'] as String?, restoredPaths) ?? audioAm;
          _items.add(Item(
            id: id,
            categoryId: (item['category_id'] as num?)?.toInt() ?? 1,
            labelAm: item['label_am'] as String? ?? '',
            labelEn: item['label_en'] as String?,
            labelOm: item['label_om'] as String?,
            labelTi: item['label_ti'] as String?,
            symbolPath: symPath,
            imagePath: symPath,
            audioPath: audioPath,
            audioEn: audioEn,
            audioAm: audioAm,
            audioOm: audioOm,
            audioTi: audioTi,
            wordType: item['word_type'] as String?,
            communicatorCategory: item['communicator_category'] as String?,
            templateType: item['template_type'] as String?,
            articleEn: (item['article_en'] as String?) ?? '',
            articleAm: (item['article_am'] as String?) ?? '',
            articleOm: (item['article_om'] as String?) ?? '',
            articleTi: (item['article_ti'] as String?) ?? '',
            isPluralEn: item['is_plural_en'] == 1 || item['is_plural_en'] == true,
            isPluralAm: item['is_plural_am'] == 1 || item['is_plural_am'] == true,
            isPluralOm: item['is_plural_om'] == 1 || item['is_plural_om'] == true,
            isPluralTi: item['is_plural_ti'] == 1 || item['is_plural_ti'] == true,
            sentenceOverrideEn: item['sentence_override_en'] as String?,
            sentenceOverrideAm: item['sentence_override_am'] as String?,
            sentenceOverrideOm: item['sentence_override_om'] as String?,
            sentenceOverrideTi: item['sentence_override_ti'] as String?,
            isHidden: item['is_hidden'] == 1 || item['is_hidden'] == true,
            position: (item['position'] as num?)?.toInt() ?? _items.length,
            isCustom: true,
          ));
        }
      }
    }

    if (data['user_layouts'] is Map) {
      final layouts = data['user_layouts'] as Map;
      for (final entry in layouts.entries) {
        final tileId = int.tryParse(entry.key.toString());
        final pos = int.tryParse(entry.value.toString());
        if (tileId != null && pos != null) {
          _userLayouts[tileId] = pos;
        }
      }
    }

    if (data['saved_sentences'] is List) {
      for (final s in data['saved_sentences'] as List) {
        if (s is Map) {
          List<int> tileIds = [];
          if (s['tile_ids'] is String) {
            try {
              tileIds = (jsonDecode(s['tile_ids'] as String) as List).map((e) => (e as num).toInt()).toList();
            } catch (_) {}
          } else if (s['tile_ids'] is List) {
            tileIds = (s['tile_ids'] as List).map((e) => (e as num).toInt()).toList();
          }
          _savedSentences.add(SavedSentence(
            id: _savedSentences.length + 1,
            tileIds: tileIds,
            sentenceText: s['sentence_text'] as String? ?? '',
            createdAt: (s['created_at'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
          ));
        }
      }
    }

    if (data['settings'] is Map) {
      final settings = data['settings'] as Map;
      for (final entry in settings.entries) {
        final key = entry.key.toString();
        var val = entry.value.toString();
        if (key == kCommunicatorTileOverridesSettingKey) {
          val = _remapTileOverridesJson(val, restoredPaths);
        }
        _settings[key] = val;
      }
    }

    if (data['favorites'] is List) {
      for (final f in data['favorites'] as List) {
        final key = f is String ? f : (f is Map ? f['tile_key']?.toString() : null);
        if (key != null && !_favoriteKeys.contains(key)) {
          _favoriteKeys.add(key);
        }
      }
    }

    if (data['recent_tiles'] is List) {
      for (final r in data['recent_tiles'] as List) {
        if (r is Map && r['tile_key'] != null) {
          final entry = RecentTileEntry.fromMap(Map<String, Object?>.from(r));
          _recentTiles[entry.tileKey] = entry;
        }
      }
    }

    if (data['communicator_tile_prefs'] is List) {
      for (final p in data['communicator_tile_prefs'] as List) {
        if (p is Map && p['tile_key'] != null) {
          final pref = CommunicatorTilePref.fromMap(Map<String, Object?>.from(p));
          _tilePrefs[pref.tileKey] = pref;
        }
      }
    }
  }

  @override
  Future<void> recordSentenceTransitions(List<Item> items) async {
    for (int i = 0; i < items.length; i++) {
      final next = items[i].labelAm.trim();
      if (next.isEmpty) continue;
      final prev1 = i >= 1 ? items[i - 1].labelAm.trim() : '';
      final prev2 = i >= 2 ? items[i - 2].labelAm.trim() : '';
      final key = '$prev2\u0000$prev1';
      final bucket = _transitions.putIfAbsent(key, () => {});
      bucket[next] = (bucket[next] ?? 0) + 1;
      if (prev2.isNotEmpty) {
        final biKey = '\u0000$prev1';
        final biBucket = _transitions.putIfAbsent(biKey, () => {});
        biBucket[next] = (biBucket[next] ?? 0) + 1;
      }
    }
  }

  @override
  Future<Map<String, int>> getNextWordCounts(String prev2, String prev1) async {
    final counts = <String, int>{};
    if (prev2.isNotEmpty) {
      final tri = _transitions['$prev2\u0000$prev1'];
      if (tri != null) {
        tri.forEach((k, v) => counts[k] = (counts[k] ?? 0) + v * 2);
      }
    }
    final bi = _transitions['\u0000$prev1'];
    if (bi != null) {
      bi.forEach((k, v) => counts[k] = (counts[k] ?? 0) + v);
    }
    return counts;
  }
}

Map<String, Object?> _collectCustomMediaFiles(
  List<Map<String, Object?>> customItems, {
  String? tileOverridesJson,
}) {
  final out = <String, Object?>{};
  void tryCollectPath(String? raw) {
    if (raw == null || raw.isEmpty || out.containsKey(raw)) return;
    final bool isAbs =
        raw.startsWith('/') || (raw.length > 2 && raw[1] == ':');
    if (!isAbs) return;
    try {
      final file = File(raw);
      if (file.existsSync() && file.lengthSync() > 0) {
        out[raw] = <String, String>{
          'ext': p.extension(raw),
          'base64': base64Encode(file.readAsBytesSync()),
        };
      }
    } catch (_) {}
  }

  const mediaColumns = <String>[
    'image_path',
    'symbol_path',
    'audio_en',
    'audio_am',
    'audio_om',
    'audio_ti',
    'audio_path',
  ];
  for (final row in customItems) {
    for (final col in mediaColumns) {
      tryCollectPath(row[col] as String?);
    }
  }
  if (tileOverridesJson != null && tileOverridesJson.trim().isNotEmpty) {
    final overrides = TileOverride.decodeMap(tileOverridesJson);
    for (final ov in overrides.values) {
      for (final path in ov.mediaPaths) {
        tryCollectPath(path);
      }
    }
  }
  return out;
}

String _remapTileOverridesJson(
  String rawJson,
  Map<String, String> restoredPaths,
) {
  if (restoredPaths.isEmpty) return rawJson;
  final decoded = TileOverride.decodeMap(rawJson);
  if (decoded.isEmpty) return rawJson;
  final remapped = <String, TileOverride>{
    for (final entry in decoded.entries)
      entry.key: entry.value.copyWithRemappedPaths(
        (path) => _remapPath(path, restoredPaths),
      ),
  };
  return TileOverride.encodeMap(remapped);
}

Future<Map<String, String>> _restoreCustomMediaFiles(
  Object? rawMedia, {
  Directory? mediaDirOverride,
}) async {
  if (rawMedia is! Map || rawMedia.isEmpty) return const <String, String>{};
  final mediaDir =
      mediaDirOverride ?? await media_store.getCustomMediaDirectory();
  if (!mediaDir.existsSync()) {
    mediaDir.createSync(recursive: true);
  }
  final restored = <String, String>{};
  int seq = 0;
  for (final entry in rawMedia.entries) {
    final oldPath = entry.key.toString();
    final value = entry.value;
    if (value is! Map) continue;
    final b64 = value['base64'] as String?;
    if (b64 == null || b64.isEmpty) continue;
    final extRaw = (value['ext'] as String?) ?? p.extension(oldPath);
    final ext = extRaw.isNotEmpty ? extRaw : '.bin';
    try {
      final bytes = base64Decode(b64);
      final dest = File(
        p.join(
          mediaDir.path,
          'restored_${DateTime.now().microsecondsSinceEpoch}_${seq++}$ext',
        ),
      );
      dest.writeAsBytesSync(bytes, flush: true);
      restored[oldPath] = dest.path;
    } catch (_) {}
  }
  return restored;
}

String? _remapPath(String? path, Map<String, String> restoredPaths) {
  if (path == null) return null;
  return restoredPaths[path] ?? path;
}
