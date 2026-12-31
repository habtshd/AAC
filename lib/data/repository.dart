import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show AssetBundle, rootBundle;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../services/media_store.dart' as media_store;
import 'database.dart';
import 'free_tier_limits.dart';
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
  Future<bool> toggleFavoriteKey(String tileKey, {String? defaultIntention});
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

  // Communicator v11 methods (5-intention categories, reusable items, context expressions, folders)
  Future<List<Category>> getCategoriesForIntention(
    String intention, {
    bool includeHidden = false,
  });
  Future<void> updateIntentionCategoryOrder(
    String intention,
    List<int> categoryIds,
  );
  Future<void> setIntentionCategoryVisible(
    String intention,
    int categoryId,
    bool visible,
  );
  Future<int> saveCategory(Category category, {String? intention});
  Future<void> removeCategoryFromIntention(String intention, int categoryId);
  Future<List<int>> getItemCategoryIds(String tileKey);
  Future<void> setItemCategories(String tileKey, List<int> categoryIds);
  Future<List<String>> getTileKeysForCategory(int categoryId);
  Future<ContextExpression?> getContextExpression(
    String tileKey,
    String intention,
  );
  Future<List<ContextExpression>> getContextExpressions(String tileKey);
  Future<List<ContextExpression>> searchContextExpressions(String query);
  Future<void> saveContextExpression(ContextExpression expression);
  Future<void> deleteContextExpression(String tileKey, String intention);
  Future<List<FavoriteRecord>> getFavoriteRecords();
  Future<List<CommunicationFolder>> getFolders({bool includeHidden = false});
  Future<int> saveFolder(CommunicationFolder folder);
  Future<void> deleteFolder(int folderId);
  Future<List<FolderItem>> getFolderItems(int folderId);
  Future<void> addTileToFolder(int folderId, String tileKey);
  Future<void> removeTileFromFolder(int folderId, String tileKey);
  Future<void> reorderFolderTiles(int folderId, List<String> orderedTileKeys);
  Future<void> close();
}

/// Settings that belong to this installation and its account, not to the
/// person's tiles. "Reset all data" keeps them, and they are never written to
/// or read from a backup: an old or edited backup must not change the plan,
/// the sign-in or the PINs of the device it is restored on.
const Set<String> kInstallationSettingKeys = {
  'seed_version',
  'edit_pin',
  'dedicated_mode_pin_hash',
  'dedicated_mode_enabled',
  'dedicated_mode_keep_awake',
  'reg_name',
  'reg_phone',
  'reg_agreed_at',
  'reg_synced',
  'trial_start_date',
  'trial_end_date',
  'trial_last_opened_date',
  'auth_pin_hash',
  'auth_signed_in',
  'auth_device_id',
  'sub_status',
  'sub_plan',
  'sub_token',
  'sub_tx_id',
  'sub_purchased_at',
  'sub_expires_at',
  'sub_last_verified_at',
  'sub_trial_used',
  'plan_free_ends_at',
  'account_ready',
  'update_last_check_at',
  'update_pending_apk_path',
  'update_installed_version_code',
  'update_installed_version_name',
};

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
    if (existingId == null) {
      final n = Sqflite.firstIntValue(
              await _db.rawQuery('SELECT COUNT(*) FROM items WHERE is_custom = 1')) ??
          0;
      FreeTierLimits.check('tile', n, FreeTierLimits.maxCustomTiles);
    }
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
      await _db.rawInsert('''
        INSERT OR IGNORE INTO item_categories(tile_key, category_id, sort_order)
        VALUES (?, ?, 0)
      ''', ['custom:$existingId', categoryId]);
      return existingId;
    }

    final res = await _db.rawQuery(
      'SELECT COALESCE(MAX(position), -1) + 1 AS n FROM items WHERE communicator_category = ? OR category_id = ?',
      [input.communicatorCategory, categoryId],
    );
    final order = res.first['n'] as int;
    final newId = await _db.insert('items', {
      ...cols,
      'is_custom': 1,
      'sort_order': order,
      'position': order,
    });
    await _db.rawInsert('''
      INSERT OR IGNORE INTO item_categories(tile_key, category_id, sort_order)
      VALUES (?, ?, ?)
    ''', ['custom:$newId', categoryId, order]);
    return newId;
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
    await _db.delete('item_categories', where: 'tile_key = ?', whereArgs: [key]);
    await _db.delete('folder_items', where: 'tile_key = ?', whereArgs: [key]);
    await _db
        .delete('item_context_expressions', where: 'tile_key = ?', whereArgs: [key]);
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
  Future<bool> toggleFavoriteKey(
    String tileKey, {
    String? defaultIntention,
  }) async {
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
    final validIntention =
        (defaultIntention != null &&
                CommunicationIntention.tryParse(defaultIntention) != null)
            ? CommunicationIntention.tryParse(defaultIntention)!.key
            : null;
    final maxRow = await _db.rawQuery(
      'SELECT COALESCE(MAX(sort_order), -1) + 1 AS n FROM favorites',
    );
    final nextOrder = maxRow.first['n'] as int;
    await _db.insert('favorites', {
      'tile_key': tileKey,
      'sort_order': nextOrder,
      'created_at': DateTime.now().millisecondsSinceEpoch,
      'default_intention': validIntention,
    });
    return true;
  }

  @override
  Future<List<FavoriteRecord>> getFavoriteRecords() async {
    final rows = await _db.query(
      'favorites',
      orderBy: 'sort_order ASC, created_at ASC',
    );
    return rows.map(FavoriteRecord.fromMap).toList();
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
      clipGapMs: int.tryParse(m['clip_gap_ms'] ?? '') ?? 80,
      touchDelayMs: int.tryParse(m['touch_delay_ms'] ?? '') ?? 0,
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
      showFavoritesOnHome: m['show_favorites_on_home'] != 'false',
      showAmharicKeyboard: (m['show_amharic_keyboard'] ?? 'false') == 'true',
      voiceGender: m['voice_gender'] == 'male' ? 'male' : 'female',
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
      await txn.delete('folder_items');
      await txn.delete('folders');
      await txn.delete('item_context_expressions');
      await txn.delete('items', where: 'is_custom = 1');
      await txn.delete('item_categories', where: "tile_key LIKE 'custom:%'");
      await txn.delete('categories', where: "slug LIKE 'custom_cat%'");
      await txn.update('intention_categories', {'is_visible': 1});
      await txn.delete(
        'settings',
        where:
            "name NOT IN (${List.filled(kInstallationSettingKeys.length, '?').join(', ')})",
        whereArgs: kInstallationSettingKeys.toList(),
      );
    });
  }

  @override
  Future<List<Category>> getCategoriesForIntention(
    String intention, {
    bool includeHidden = false,
  }) async {
    final parsed = CommunicationIntention.tryParse(intention);
    if (parsed == null) return const [];
    final visClause = includeHidden ? '' : 'AND ic.is_visible = 1';
    final rows = await _db.rawQuery('''
      SELECT c.*
      FROM intention_categories ic
      INNER JOIN categories c ON c.id = ic.category_id
      WHERE ic.intention = ? $visClause
      ORDER BY ic.sort_order ASC, c.id ASC
    ''', [parsed.key]);
    return rows.map(Category.fromMap).toList();
  }

  @override
  Future<void> updateIntentionCategoryOrder(
    String intention,
    List<int> categoryIds,
  ) async {
    final parsed = CommunicationIntention.tryParse(intention);
    if (parsed == null) {
      throw ArgumentError('Invalid communication intention: $intention');
    }
    await _db.transaction((txn) async {
      for (int i = 0; i < categoryIds.length; i++) {
        await txn.rawInsert('''
          INSERT INTO intention_categories(intention, category_id, sort_order, is_visible)
          VALUES (?, ?, ?, 1)
          ON CONFLICT(intention, category_id) DO UPDATE SET sort_order = excluded.sort_order
        ''', [parsed.key, categoryIds[i], i]);
      }
    });
  }

  @override
  Future<void> setIntentionCategoryVisible(
    String intention,
    int categoryId,
    bool visible,
  ) async {
    final parsed = CommunicationIntention.tryParse(intention);
    if (parsed == null) {
      throw ArgumentError('Invalid communication intention: $intention');
    }
    await _db.rawInsert('''
      INSERT INTO intention_categories(intention, category_id, sort_order, is_visible)
      VALUES (?, ?, 0, ?)
      ON CONFLICT(intention, category_id) DO UPDATE SET is_visible = excluded.is_visible
    ''', [parsed.key, categoryId, visible ? 1 : 0]);
  }

  @override
  Future<int> saveCategory(Category category, {String? intention}) async {
    final amName = category.nameAm.trim();
    if (amName.isEmpty) {
      throw ArgumentError('Category Amharic name (nameAm) must not be empty.');
    }
    final parsedIntention =
        intention != null ? CommunicationIntention.tryParse(intention) : null;
    if (intention != null && parsedIntention == null) {
      throw ArgumentError('Invalid communication intention: $intention');
    }

    // Prevent duplicate category Amharic names within the same intention.
    if (parsedIntention != null) {
      final existingInIntention =
          await getCategoriesForIntention(parsedIntention.key, includeHidden: true);
      final duplicate = existingInIntention.any(
        (c) =>
            c.id != category.id &&
            c.nameAm.trim().toLowerCase() == amName.toLowerCase(),
      );
      if (duplicate) {
        throw StateError('A category named "$amName" already exists in ${parsedIntention.key}.');
      }
    }

    late final int categoryId;
    if (category.id <= 0) {
      final n = Sqflite.firstIntValue(await _db.rawQuery(
              "SELECT COUNT(*) FROM categories WHERE slug LIKE 'custom_cat%'")) ??
          0;
      FreeTierLimits.check('category', n, FreeTierLimits.maxCategories);
      final slug = category.slug.trim().isNotEmpty
          ? category.slug.trim()
          : 'custom_cat_${DateTime.now().microsecondsSinceEpoch}';
      final maxOrderRow = await _db.rawQuery(
        'SELECT COALESCE(MAX(sort_order), -1) + 1 AS n FROM categories',
      );
      final nextOrder = category.sortOrder > 0
          ? category.sortOrder
          : ((maxOrderRow.first['n'] as int?) ?? 0);
      categoryId = await _db.insert('categories', {
        'slug': slug,
        'name_am': amName,
        'name_en': category.nameEn.trim(),
        'name_om': category.nameOm?.trim(),
        'name_ti': category.nameTi?.trim(),
        'color': category.color,
        'icon': category.icon,
        'sort_order': nextOrder,
      });
    } else {
      await _db.update(
        'categories',
        {
          'name_am': amName,
          'name_en': category.nameEn.trim(),
          'name_om': category.nameOm?.trim(),
          'name_ti': category.nameTi?.trim(),
          'color': category.color,
          'icon': category.icon,
          'sort_order': category.sortOrder,
        },
        where: 'id = ?',
        whereArgs: [category.id],
      );
      categoryId = category.id;
    }

    if (parsedIntention != null) {
      final maxIntOrderRow = await _db.rawQuery(
        'SELECT COALESCE(MAX(sort_order), -1) + 1 AS n FROM intention_categories WHERE intention = ?',
        [parsedIntention.key],
      );
      final intOrder = (maxIntOrderRow.first['n'] as int?) ?? 0;
      await _db.rawInsert('''
        INSERT OR IGNORE INTO intention_categories(intention, category_id, sort_order, is_visible)
        VALUES (?, ?, ?, 1)
      ''', [parsedIntention.key, categoryId, intOrder]);
    }

    return categoryId;
  }

  @override
  Future<void> removeCategoryFromIntention(
    String intention,
    int categoryId,
  ) async {
    final parsed = CommunicationIntention.tryParse(intention);
    if (parsed == null) return;
    await _db.delete(
      'intention_categories',
      where: 'intention = ? AND category_id = ?',
      whereArgs: [parsed.key, categoryId],
    );
  }

  @override
  Future<List<int>> getItemCategoryIds(String tileKey) async {
    final rows = await _db.query(
      'item_categories',
      columns: ['category_id'],
      where: 'tile_key = ?',
      whereArgs: [tileKey],
      orderBy: 'sort_order ASC, category_id ASC',
    );
    return rows.map((r) => (r['category_id'] as num).toInt()).toList();
  }

  @override
  Future<void> setItemCategories(String tileKey, List<int> categoryIds) async {
    if (tileKey.trim().isEmpty) {
      throw ArgumentError('tileKey must not be empty.');
    }
    await _db.transaction((txn) async {
      await txn.delete(
        'item_categories',
        where: 'tile_key = ?',
        whereArgs: [tileKey],
      );
      final seen = <int>{};
      int order = 0;
      for (final catId in categoryIds) {
        if (!seen.add(catId)) continue;
        await txn.insert('item_categories', {
          'tile_key': tileKey,
          'category_id': catId,
          'sort_order': order++,
        });
      }
    });
  }

  @override
  Future<List<String>> getTileKeysForCategory(int categoryId) async {
    final rows = await _db.query(
      'item_categories',
      columns: ['tile_key'],
      where: 'category_id = ?',
      whereArgs: [categoryId],
      orderBy: 'sort_order ASC, tile_key ASC',
    );
    return rows.map((r) => r['tile_key'] as String).toList();
  }

  @override
  Future<ContextExpression?> getContextExpression(
    String tileKey,
    String intention,
  ) async {
    final parsed = CommunicationIntention.tryParse(intention);
    if (parsed == null) return null;
    final rows = await _db.query(
      'item_context_expressions',
      where: 'tile_key = ? AND intention = ?',
      whereArgs: [tileKey, parsed.key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return ContextExpression.fromMap(rows.first);
  }

  @override
  Future<List<ContextExpression>> getContextExpressions(String tileKey) async {
    final rows = await _db.query(
      'item_context_expressions',
      where: 'tile_key = ?',
      whereArgs: [tileKey],
    );
    return rows.map(ContextExpression.fromMap).toList();
  }

  @override
  Future<List<ContextExpression>> searchContextExpressions(String query) async {
    final clean = query.trim().toLowerCase();
    if (clean.isEmpty) return const [];
    final escaped = clean
        .replaceAll(r'\', r'\\')
        .replaceAll('%', r'\%')
        .replaceAll('_', r'\_');
    final pattern = '%$escaped%';
    final rows = await _db.rawQuery('''
      SELECT * FROM item_context_expressions
      WHERE LOWER(text_am) LIKE ? ESCAPE '\\'
         OR LOWER(COALESCE(text_en, '')) LIKE ? ESCAPE '\\'
         OR LOWER(COALESCE(text_om, '')) LIKE ? ESCAPE '\\'
         OR LOWER(COALESCE(text_ti, '')) LIKE ? ESCAPE '\\'
    ''', [pattern, pattern, pattern, pattern]);
    return rows.map(ContextExpression.fromMap).toList();
  }

  @override
  Future<void> saveContextExpression(ContextExpression expression) async {
    expression.validate();
    final map = expression.toMap();
    map['intention'] = CommunicationIntention.tryParse(expression.intention)!.key;
    await _db.insert(
      'item_context_expressions',
      map,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> deleteContextExpression(String tileKey, String intention) async {
    final parsed = CommunicationIntention.tryParse(intention);
    if (parsed == null) return;
    await _db.delete(
      'item_context_expressions',
      where: 'tile_key = ? AND intention = ?',
      whereArgs: [tileKey, parsed.key],
    );
  }

  @override
  Future<List<CommunicationFolder>> getFolders({bool includeHidden = false}) async {
    final rows = await _db.query(
      'folders',
      where: includeHidden ? null : 'is_visible = 1',
      orderBy: 'sort_order ASC, id ASC',
    );
    return rows.map(CommunicationFolder.fromMap).toList();
  }

  @override
  Future<int> saveFolder(CommunicationFolder folder) async {
    folder.validate();
    final map = folder.toMap();
    map.remove('id');
    if (folder.id == null || folder.id! <= 0) {
      final n = Sqflite.firstIntValue(
              await _db.rawQuery('SELECT COUNT(*) FROM folders')) ??
          0;
      FreeTierLimits.check('hub', n, FreeTierLimits.maxFolders);
      if ((map['sort_order'] as int?) == 0) {
        final maxRow = await _db.rawQuery(
          'SELECT COALESCE(MAX(sort_order), -1) + 1 AS n FROM folders',
        );
        map['sort_order'] = (maxRow.first['n'] as int?) ?? 0;
      }
      return _db.insert('folders', map);
    }
    await _db.update(
      'folders',
      map,
      where: 'id = ?',
      whereArgs: [folder.id],
    );
    return folder.id!;
  }

  @override
  Future<void> deleteFolder(int folderId) async {
    await _db.delete('folders', where: 'id = ?', whereArgs: [folderId]);
  }

  @override
  Future<List<FolderItem>> getFolderItems(int folderId) async {
    final rows = await _db.query(
      'folder_items',
      where: 'folder_id = ?',
      whereArgs: [folderId],
      orderBy: 'sort_order ASC, added_at ASC',
    );
    return rows.map(FolderItem.fromMap).toList();
  }

  @override
  Future<void> addTileToFolder(int folderId, String tileKey) async {
    if (tileKey.trim().isEmpty) {
      throw ArgumentError('tileKey must not be empty.');
    }
    final maxRow = await _db.rawQuery(
      'SELECT COALESCE(MAX(sort_order), -1) + 1 AS n FROM folder_items WHERE folder_id = ?',
      [folderId],
    );
    final nextOrder = (maxRow.first['n'] as int?) ?? 0;
    await _db.rawInsert('''
      INSERT OR IGNORE INTO folder_items(folder_id, tile_key, sort_order, added_at)
      VALUES (?, ?, ?, ?)
    ''', [folderId, tileKey, nextOrder, DateTime.now().millisecondsSinceEpoch]);
  }

  @override
  Future<void> removeTileFromFolder(int folderId, String tileKey) async {
    await _db.delete(
      'folder_items',
      where: 'folder_id = ? AND tile_key = ?',
      whereArgs: [folderId, tileKey],
    );
  }

  @override
  Future<void> reorderFolderTiles(
    int folderId,
    List<String> orderedTileKeys,
  ) async {
    await _db.transaction((txn) async {
      for (int i = 0; i < orderedTileKeys.length; i++) {
        await txn.update(
          'folder_items',
          {'sort_order': i},
          where: 'folder_id = ? AND tile_key = ?',
          whereArgs: [folderId, orderedTileKeys[i]],
        );
      }
    });
  }

  @override
  Future<Map<String, dynamic>> exportBackup() async {
    final customRows = await _db.query('items', where: 'is_custom = 1');
    final customItems = customRows.map((r) => {
      'id': r['id'],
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
    final settings = {
      for (final r in settingsRows)
        if (!kInstallationSettingKeys.contains(r['name']))
          r['name'] as String: r['value'] as String,
    };
    final categoryRows = await _db.query('categories', orderBy: 'id ASC');
    final favRows = await _db.query('favorites', orderBy: 'sort_order ASC, created_at ASC');
    final recentRows = await _db.query('recent_tiles', orderBy: 'used_at DESC');
    final prefRows = await _db.query('communicator_tile_prefs');
    final folderRows = await _db.query('folders', orderBy: 'sort_order ASC, id ASC');
    final folderItemRows = await _db.query('folder_items', orderBy: 'folder_id ASC, sort_order ASC');
    final intentionCatRows = await _db.query('intention_categories', orderBy: 'intention ASC, sort_order ASC');
    final itemCatRows = await _db.query('item_categories', orderBy: 'category_id ASC, sort_order ASC');
    final contextExprRows = await _db.query('item_context_expressions');
    final mediaFiles = _collectCustomMediaFiles(
      customItems,
      tileOverridesJson: settings[kCommunicatorTileOverridesSettingKey],
    );

    return {
      'version': 1,
      'exported_at': DateTime.now().toIso8601String(),
      'categories': categoryRows,
      'custom_items': customItems,
      'custom_media_files': mediaFiles,
      'user_layouts': layouts.map((k, v) => MapEntry(k.toString(), v)),
      'saved_sentences': sentences.map((s) => s.toMap()).toList(),
      'settings': settings,
      'favorites': favRows,
      'recent_tiles': recentRows,
      'communicator_tile_prefs': prefRows,
      'folders': folderRows,
      'folder_items': folderItemRows,
      'intention_categories': intentionCatRows,
      'item_categories': itemCatRows,
      'item_context_expressions': contextExprRows,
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
      final categoryIds = <int, int>{};
      for (final c in _mapsIn(data['categories'])) {
        final oldId = (c['id'] as num?)?.toInt();
        final nameAm = c['name_am']?.toString().trim() ?? '';
        if (oldId == null || oldId <= 0 || nameAm.isEmpty) continue;
        final slug = c['slug']?.toString() ?? '';
        final columns = <String, Object?>{
          'name_am': nameAm,
          'name_en': c['name_en']?.toString() ?? '',
          'name_om': c['name_om']?.toString(),
          'name_ti': c['name_ti']?.toString(),
          'color': (c['color'] as num?)?.toInt() ?? 0xFF0288D1,
          'icon': c['icon']?.toString(),
          'sort_order': (c['sort_order'] as num?)?.toInt() ?? 0,
        };
        final existing = slug.isEmpty
            ? const <Map<String, Object?>>[]
            : await txn.query('categories',
                columns: ['id'], where: 'slug = ?', whereArgs: [slug]);
        if (existing.isNotEmpty) {
          final id = existing.first['id'] as int;
          await txn
              .update('categories', columns, where: 'id = ?', whereArgs: [id]);
          categoryIds[oldId] = id;
          continue;
        }
        final idTaken = (await txn.query('categories',
                columns: ['id'], where: 'id = ?', whereArgs: [oldId]))
            .isNotEmpty;
        categoryIds[oldId] = await txn.insert('categories', {
          if (!idTaken) 'id': oldId,
          'slug': slug.isEmpty
              ? 'custom_cat_${DateTime.now().microsecondsSinceEpoch}_$oldId'
              : slug,
          ...columns,
        });
      }
      final validCategories = {
        for (final r in await txn.query('categories', columns: ['id']))
          r['id'] as int,
      };
      int? categoryIdFor(Object? raw) {
        final old = (raw as num?)?.toInt();
        final id = categoryIds[old] ?? old;
        return validCategories.contains(id) ? id : null;
      }

      final itemRows = await txn.query('items',
          columns: ['id', 'is_custom', 'label_am', 'label_en']);
      final itemIds = _planItemIds(
        _mapsIn(data['custom_items']),
        usedIds: {for (final r in itemRows) r['id'] as int},
        existingCustom: {
          for (final r in itemRows)
            if (r['is_custom'] == 1) r['id'] as int: _itemIdentity(r),
        },
      );
      for (final plan in itemIds.plans) {
        final row = _importedItemRow(
          plan.source,
          restoredPaths,
          categoryId:
              categoryIdFor(plan.source['category_id']) ?? validCategories.first,
        );
        if (plan.targetId != null && plan.exists) {
          await txn.update('items', row,
              where: 'id = ?', whereArgs: [plan.targetId]);
        } else {
          final newId = await txn.insert('items', {
            if (plan.targetId != null) 'id': plan.targetId,
            ...row,
          });
          if (plan.oldId != null) itemIds.map[plan.oldId!] = newId;
        }
      }
      String tileKey(Object raw) => _remapTileKey(raw.toString(), itemIds.map);

      if (data['user_layouts'] is Map) {
        final layouts = data['user_layouts'] as Map;
        for (final entry in layouts.entries) {
          final tileId = int.tryParse(entry.key.toString());
          final pos = int.tryParse(entry.value.toString());
          if (tileId != null && pos != null) {
            await txn.insert(
              'user_layouts',
              {'tile_id': itemIds.map[tileId] ?? tileId, 'position': pos},
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
          }
        }
      }

      for (final s in _mapsIn(data['saved_sentences'])) {
        final text = s['sentence_text']?.toString() ?? '';
        final createdAt = (s['created_at'] as num?)?.toInt() ??
            DateTime.now().millisecondsSinceEpoch;
        final already = await txn.query(
          'saved_sentences',
          columns: ['id'],
          where: 'sentence_text = ? AND created_at = ?',
          whereArgs: [text, createdAt],
        );
        if (already.isNotEmpty) continue;
        await txn.insert('saved_sentences', {
          'tile_ids': jsonEncode(_importedTileIds(s['tile_ids'], itemIds.map)),
          'sentence_text': text,
          'created_at': createdAt,
        });
      }

      if (data['settings'] is Map) {
        final settings = data['settings'] as Map;
        for (final entry in settings.entries) {
          final key = entry.key.toString();
          if (kInstallationSettingKeys.contains(key)) continue;
          var val = entry.value.toString();
          if (key == kCommunicatorTileOverridesSettingKey) {
            val = _remapTileOverridesJson(val, restoredPaths, itemIds.map);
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
                'tile_key': tileKey(f),
                'sort_order': idx,
                'created_at': DateTime.now().millisecondsSinceEpoch,
              },
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
          } else if (f is Map && f['tile_key'] != null) {
            await txn.insert(
              'favorites',
              {
                'tile_key': tileKey(f['tile_key'] as Object),
                'sort_order': (f['sort_order'] as num?)?.toInt() ?? idx,
                'created_at': (f['created_at'] as num?)?.toInt() ??
                    DateTime.now().millisecondsSinceEpoch,
                if (f['default_intention'] != null)
                  'default_intention': f['default_intention'].toString(),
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
                'tile_key': tileKey(r['tile_key'] as Object),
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
                'tile_key': tileKey(p['tile_key'] as Object),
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

      if (data['intention_categories'] is List) {
        for (final ic in data['intention_categories'] as List) {
          if (ic is Map && ic['intention'] != null && ic['category_id'] != null) {
            final categoryId = categoryIdFor(ic['category_id']);
            if (categoryId == null) continue;
            await txn.insert(
              'intention_categories',
              {
                'intention': ic['intention'].toString(),
                'category_id': categoryId,
                'sort_order': (ic['sort_order'] as num?)?.toInt() ?? 0,
                'is_visible': (ic['is_visible'] == 0 || ic['is_visible'] == false) ? 0 : 1,
              },
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
          }
        }
      }

      if (data['item_categories'] is List) {
        for (final row in data['item_categories'] as List) {
          if (row is Map && row['tile_key'] != null && row['category_id'] != null) {
            final categoryId = categoryIdFor(row['category_id']);
            if (categoryId == null) continue;
            await txn.insert(
              'item_categories',
              {
                'tile_key': tileKey(row['tile_key'] as Object),
                'category_id': categoryId,
                'sort_order': (row['sort_order'] as num?)?.toInt() ?? 0,
              },
              conflictAlgorithm: ConflictAlgorithm.ignore,
            );
          }
        }
      }

      if (data['item_context_expressions'] is List) {
        for (final row in data['item_context_expressions'] as List) {
          if (row is Map && row['tile_key'] != null && row['intention'] != null) {
            final ce = ContextExpression.fromMap(Map<String, Object?>.from(row));
            await txn.insert(
              'item_context_expressions',
              {...ce.toMap(), 'tile_key': tileKey(ce.tileKey)},
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
          }
        }
      }

      final restoredFolderIds = <int, int>{};
      if (data['folders'] is List) {
        for (final f in data['folders'] as List) {
          if (f is Map && f['name_am'] != null) {
            final folder = CommunicationFolder.fromMap(Map<String, Object?>.from(f));
            final oldId = folder.id;
            final map = folder.toMap()..remove('id');
            final same = await txn.query(
              'folders',
              columns: ['id'],
              where: 'name_am = ? AND created_at = ?',
              whereArgs: [map['name_am'], map['created_at']],
            );
            final newId = same.isNotEmpty
                ? same.first['id'] as int
                : await txn.insert('folders', map);
            if (oldId != null) {
              restoredFolderIds[oldId] = newId;
            }
          }
        }
      }

      if (data['folder_items'] is List) {
        for (final fi in data['folder_items'] as List) {
          if (fi is Map && fi['folder_id'] != null && fi['tile_key'] != null) {
            final targetFolderId =
                restoredFolderIds[(fi['folder_id'] as num).toInt()];
            if (targetFolderId == null) continue;
            await txn.insert(
              'folder_items',
              {
                'folder_id': targetFolderId,
                'tile_key': tileKey(fi['tile_key'] as Object),
                'sort_order': (fi['sort_order'] as num?)?.toInt() ?? 0,
                'added_at': (fi['added_at'] as num?)?.toInt() ??
                    DateTime.now().millisecondsSinceEpoch,
              },
              conflictAlgorithm: ConflictAlgorithm.ignore,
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

  @override
  Future<void> close() => _db.close();
}

/// Fallback offline repository when running on desktop or test environments where sqflite is unavailable.
class InMemoryRepository implements Repository {
  InMemoryRepository(this._categories, this._subcategories, this._items) {
    _ensureDefaultV11Mappings();
    final bodyIds = _categories
        .where((c) => c.slug == 'body' || c.slug == 'feelings')
        .map((c) => c.id)
        .toSet();
    if (bodyIds.isNotEmpty) {
      _intentionCategories.removeWhere(
        (ic) => ic.intention == 'request' && bodyIds.contains(ic.categoryId),
      );
    }
  }

  final List<Category> _categories;
  final List<Subcategory> _subcategories;
  final List<Item> _items;
  final Map<int, int> _userLayouts = {};
  final List<SavedSentence> _savedSentences = [];
  final Map<String, String> _settings = {};
  final Map<String, Map<String, int>> _transitions = {};
  final List<String> _favoriteKeys = [];
  final Map<String, FavoriteRecord> _favoriteRecords = {};
  final Map<String, RecentTileEntry> _recentTiles = {};
  final Map<String, CommunicatorTilePref> _tilePrefs = {};
  final List<IntentionCategory> _intentionCategories = [];
  final Map<String, Set<int>> _itemCategories = {};
  final Map<String, ContextExpression> _contextExpressions = {};
  final List<CommunicationFolder> _folders = [];
  final Map<int, List<FolderItem>> _folderItems = {};

  @override
  Future<void> close() async {}

  void Function()? onMutation;
  void Function(Map<String, dynamic> op)? onSyncOp;

  void _notifyMutation() => onMutation?.call();
  void _emitSyncOp(Map<String, dynamic> op) => onSyncOp?.call(op);

  int _lastNewId = 0;

  /// An ID for a new tile, category or folder. It is based on the clock, not on
  /// the highest ID in use, because the server may already hold rows this
  /// browser has not loaded yet: counting from 1 would overwrite them. Seconds
  /// since 2025 keep it inside a 32-bit integer column.
  int _newId() {
    final seconds =
        DateTime.now().toUtc().difference(DateTime.utc(2025)).inSeconds;
    var id = 1000000 + (seconds > 0 ? seconds : 0);
    if (id <= _lastNewId) id = _lastNewId + 1;
    while (_items.any((e) => e.id == id) ||
        _categories.any((e) => e.id == id) ||
        _folders.any((e) => e.id == id)) {
      id++;
    }
    return _lastNewId = id;
  }

  Map<String, dynamic> _customItemPayload(Item it) => <String, dynamic>{
        'id': it.id,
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
      };

  void _ensureDefaultV11Mappings() {
    final catIdBySlug = <String, int>{
      for (final c in _categories)
        if (c.slug.isNotEmpty) c.slug: c.id,
    };
    for (final entry in kDefaultIntentionCategorySlugs.entries) {
      final intention = entry.key;
      final slugs = entry.value;
      for (int i = 0; i < slugs.length; i++) {
        final catId = catIdBySlug[slugs[i]];
        if (catId == null) continue;
        final exists = _intentionCategories.any(
          (ic) => ic.intention == intention && ic.categoryId == catId,
        );
        if (!exists) {
          _intentionCategories.add(
            IntentionCategory(
              intention: intention,
              categoryId: catId,
              sortOrder: i,
              isVisible: true,
            ),
          );
        }
      }
    }
    final bodyCatId = catIdBySlug['body'];
    final feelingsCatId = catIdBySlug['feelings'];
    // Categories somebody chose for a tile win over the defaults.
    final chosen = _itemCategories.keys.toSet();
    for (final item in _items) {
      final key = item.isCustom
          ? 'custom:${item.id}'
          : ((item.slug != null && item.slug!.trim().isNotEmpty)
              ? item.slug!.trim()
              : 'seed:${item.id}');
      if (chosen.contains(key)) continue;
      final set = _itemCategories.putIfAbsent(key, () => <int>{});
      final primaryCatId = (!item.isCustom &&
              item.categoryId == feelingsCatId &&
              item.communicatorCategory == 'requests_pain' &&
              bodyCatId != null)
          ? bodyCatId
          : item.categoryId;
      set.add(primaryCatId);
      for (final altSlug in item.alsoInCategories) {
        final altId = catIdBySlug[altSlug] ??
            (altSlug == 'requests_pain' ? bodyCatId : null);
        if (altId != null) set.add(altId);
      }
    }
  }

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
    final id = _newId();
    final catSlug = _categories.where((c) => c.id == categoryId).firstOrNull?.slug;
    final (commCat, tplType) = inferCommunicatorMapping(catSlug, wordType: wordType);
    final created = Item(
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
    );
    _items.add(created);
    _emitSyncOp({'type': 'upsert_custom_item', 'item': _customItemPayload(created)});
    _notifyMutation();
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
      final updated = old.copyWith(
        labelAm: labelAm,
        labelEn: labelEn,
        symbolPath: symbolPath,
        imagePath: symbolPath,
        audioPath: audioPath,
        audioAm: audioPath,
      );
      _items[index] = updated;
      _emitSyncOp({'type': 'upsert_custom_item', 'item': _customItemPayload(updated)});
      _notifyMutation();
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
    if (existingId == null) {
      FreeTierLimits.check('tile', _items.where((i) => i.isCustom).length,
          FreeTierLimits.maxCustomTiles);
    }

    if (existingId != null) {
      final index = _items.indexWhere((it) => it.id == existingId && it.isCustom);
      if (index != -1) {
        final old = _items[index];
        final updated = Item.fromMap({
          ...old.toMap(),
          ...cols,
          'id': existingId,
          'is_custom': 1,
        });
        _items[index] = updated;
        _emitSyncOp({'type': 'upsert_custom_item', 'item': _customItemPayload(updated)});
      }
      final catSet = _itemCategories.putIfAbsent('custom:$existingId', () => <int>{})..add(catId);
      _emitSyncOp({
        'type': 'set_item_categories',
        'tile_key': 'custom:$existingId',
        'category_ids': catSet.toList(),
      });
      _notifyMutation();
      return existingId;
    }

    final id = _newId();
    final pos = _items
        .where((it) => it.communicatorCategory == input.communicatorCategory)
        .length;
    final created = Item.fromMap({
      ...cols,
      'id': id,
      'is_custom': 1,
      'sort_order': pos,
      'position': pos,
    });
    _items.add(created);
    final catSet = _itemCategories.putIfAbsent('custom:$id', () => <int>{})..add(catId);
    _emitSyncOp({'type': 'upsert_custom_item', 'item': _customItemPayload(created)});
    _emitSyncOp({
      'type': 'set_item_categories',
      'tile_key': 'custom:$id',
      'category_ids': catSet.toList(),
    });
    _notifyMutation();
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
    _favoriteRecords.remove(key);
    _recentTiles.remove(key);
    _tilePrefs.remove(key);
    _itemCategories.remove(key);
    for (final list in _folderItems.values) {
      list.removeWhere((fi) => fi.tileKey == key);
    }
    _contextExpressions.removeWhere((k, _) => k.startsWith('$key\u0000'));
    _emitSyncOp({'type': 'delete_custom_item', 'id': id});
    _notifyMutation();
  }

  @override
  Future<List<String>> getFavoriteKeys() async => List.unmodifiable(_favoriteKeys);

  @override
  Future<bool> toggleFavoriteKey(
    String tileKey, {
    String? defaultIntention,
  }) async {
    if (_favoriteKeys.contains(tileKey)) {
      _favoriteKeys.remove(tileKey);
      _favoriteRecords.remove(tileKey);
      _emitSyncOp({'type': 'delete_favorite', 'tile_key': tileKey});
      _notifyMutation();
      return false;
    }
    final validIntention =
        (defaultIntention != null &&
                CommunicationIntention.tryParse(defaultIntention) != null)
            ? CommunicationIntention.tryParse(defaultIntention)!.key
            : null;
    _favoriteKeys.add(tileKey);
    final rec = FavoriteRecord(
      tileKey: tileKey,
      sortOrder: _favoriteKeys.length - 1,
      createdAt: DateTime.now().millisecondsSinceEpoch,
      defaultIntention: validIntention,
    );
    _favoriteRecords[tileKey] = rec;
    _emitSyncOp({'type': 'upsert_favorite', 'favorite': rec.toMap()});
    _notifyMutation();
    return true;
  }

  @override
  Future<List<FavoriteRecord>> getFavoriteRecords() async {
    return [
      for (int i = 0; i < _favoriteKeys.length; i++)
        _favoriteRecords[_favoriteKeys[i]] ??
            FavoriteRecord(
              tileKey: _favoriteKeys[i],
              sortOrder: i,
              createdAt: 0,
            ),
    ];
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
    _emitSyncOp({'type': 'set_favorite_order', 'ordered_keys': List<String>.from(next)});
    _notifyMutation();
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
    final pref = CommunicatorTilePref(
      tileKey: tileKey,
      communicatorCategory: communicatorCategory ?? prev?.communicatorCategory,
      customPosition: prev?.customPosition,
      isHidden: hidden,
    );
    _tilePrefs[tileKey] = pref;
    _emitSyncOp({'type': 'upsert_tile_pref', 'pref': pref.toMap()});
    if (tileKey.startsWith('custom:')) {
      final id = int.tryParse(tileKey.substring(7));
      if (id != null) {
        final index = _items.indexWhere((it) => it.id == id && it.isCustom);
        if (index != -1) {
          _items[index] = _items[index].copyWith(isHidden: hidden);
          _emitSyncOp({'type': 'upsert_custom_item', 'item': _customItemPayload(_items[index])});
        }
      }
    }
    _notifyMutation();
  }

  @override
  Future<void> saveCommunicatorCategoryOrder(
    String communicatorCategory,
    List<String> orderedTileKeys,
  ) async {
    for (int i = 0; i < orderedTileKeys.length; i++) {
      final key = orderedTileKeys[i];
      final prev = _tilePrefs[key];
      final pref = CommunicatorTilePref(
        tileKey: key,
        communicatorCategory: communicatorCategory,
        customPosition: i,
        isHidden: prev?.isHidden ?? false,
      );
      _tilePrefs[key] = pref;
      _emitSyncOp({'type': 'upsert_tile_pref', 'pref': pref.toMap()});
      if (key.startsWith('custom:')) {
        final id = int.tryParse(key.substring(7));
        if (id != null) {
          final idx = _items.indexWhere((it) => it.id == id && it.isCustom);
          if (idx != -1) {
            _items[idx] = _items[idx].copyWith(position: i);
            _emitSyncOp({'type': 'upsert_custom_item', 'item': _customItemPayload(_items[idx])});
          }
        }
      }
    }
    _notifyMutation();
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
        id: _nextSentenceId(),
        tileIds: tileIds,
        sentenceText: text,
        createdAt: DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  int _nextSentenceId() =>
      _savedSentences.fold(0, (top, s) => s.id > top ? s.id : top) + 1;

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
      clipGapMs: int.tryParse(_settings['clip_gap_ms'] ?? '') ?? 80,
      touchDelayMs: int.tryParse(_settings['touch_delay_ms'] ?? '') ?? 0,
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
      showFavoritesOnHome: _settings['show_favorites_on_home'] != 'false',
      showAmharicKeyboard:
          (_settings['show_amharic_keyboard'] ?? 'false') == 'true',
      voiceGender:
          _settings['voice_gender'] == 'male' ? 'male' : 'female',
    );
  }

  @override
  Future<void> saveSetting(String name, String value) async {
    _settings[name] = value;
    _emitSyncOp({'type': 'upsert_setting', 'key': name, 'value': value});
    _notifyMutation();
  }

  @override
  Future<String?> getSetting(String name) async => _settings[name];

  @override
  Future<void> resetAllData() async {
    final preserved = <String, String>{
      for (final k in kInstallationSettingKeys)
        if (_settings.containsKey(k)) k: _settings[k]!,
    };
    _userLayouts.clear();
    _savedSentences.clear();
    _favoriteKeys.clear();
    _favoriteRecords.clear();
    _recentTiles.clear();
    _tilePrefs.clear();
    _folders.clear();
    _folderItems.clear();
    _contextExpressions.clear();
    _items.removeWhere((it) => it.isCustom);
    _itemCategories.clear();
    _intentionCategories.clear();
    _settings
      ..clear()
      ..addAll(preserved);
    _emitSyncOp({'type': 'reset_all'});
    await reloadFromSeed();
    _applyDefaultMappings();
    _notifyMutation();
  }

  void _applyDefaultMappings() {
    _ensureDefaultV11Mappings();
    final bodyIds = _categories
        .where((c) => c.slug == 'body' || c.slug == 'feelings')
        .map((c) => c.id)
        .toSet();
    if (bodyIds.isNotEmpty) {
      _intentionCategories.removeWhere(
        (ic) => ic.intention == 'request' && bodyIds.contains(ic.categoryId),
      );
    }
  }

  @override
  Future<List<Category>> getCategoriesForIntention(
    String intention, {
    bool includeHidden = false,
  }) async {
    final parsed = CommunicationIntention.tryParse(intention);
    if (parsed == null) return const [];
    final catById = {for (final c in _categories) c.id: c};
    final rows = _intentionCategories
        .where((ic) =>
            ic.intention == parsed.key && (includeHidden || ic.isVisible))
        .toList()
      ..sort((a, b) {
        final cmp = a.sortOrder.compareTo(b.sortOrder);
        return cmp != 0 ? cmp : a.categoryId.compareTo(b.categoryId);
      });
    return [
      for (final r in rows)
        if (catById.containsKey(r.categoryId)) catById[r.categoryId]!,
    ];
  }

  @override
  Future<void> updateIntentionCategoryOrder(
    String intention,
    List<int> categoryIds,
  ) async {
    final parsed = CommunicationIntention.tryParse(intention);
    if (parsed == null) {
      throw ArgumentError('Invalid communication intention: $intention');
    }
    for (int i = 0; i < categoryIds.length; i++) {
      final catId = categoryIds[i];
      final idx = _intentionCategories.indexWhere(
        (ic) => ic.intention == parsed.key && ic.categoryId == catId,
      );
      if (idx != -1) {
        final old = _intentionCategories[idx];
        final updated = IntentionCategory(
          intention: parsed.key,
          categoryId: catId,
          sortOrder: i,
          isVisible: old.isVisible,
        );
        _intentionCategories[idx] = updated;
        _emitSyncOp({'type': 'upsert_intention_category', ...updated.toMap()});
      } else {
        final created = IntentionCategory(
          intention: parsed.key,
          categoryId: catId,
          sortOrder: i,
          isVisible: true,
        );
        _intentionCategories.add(created);
        _emitSyncOp({'type': 'upsert_intention_category', ...created.toMap()});
      }
    }
    _notifyMutation();
  }

  @override
  Future<void> setIntentionCategoryVisible(
    String intention,
    int categoryId,
    bool visible,
  ) async {
    final parsed = CommunicationIntention.tryParse(intention);
    if (parsed == null) {
      throw ArgumentError('Invalid communication intention: $intention');
    }
    final idx = _intentionCategories.indexWhere(
      (ic) => ic.intention == parsed.key && ic.categoryId == categoryId,
    );
    if (idx != -1) {
      final old = _intentionCategories[idx];
      final updated = IntentionCategory(
        intention: parsed.key,
        categoryId: categoryId,
        sortOrder: old.sortOrder,
        isVisible: visible,
      );
      _intentionCategories[idx] = updated;
      _emitSyncOp({'type': 'upsert_intention_category', ...updated.toMap()});
    } else {
      final created = IntentionCategory(
        intention: parsed.key,
        categoryId: categoryId,
        sortOrder: 0,
        isVisible: visible,
      );
      _intentionCategories.add(created);
      _emitSyncOp({'type': 'upsert_intention_category', ...created.toMap()});
    }
    _notifyMutation();
  }

  @override
  Future<int> saveCategory(Category category, {String? intention}) async {
    final amName = category.nameAm.trim();
    if (amName.isEmpty) {
      throw ArgumentError('Category Amharic name (nameAm) must not be empty.');
    }
    final parsedIntention =
        intention != null ? CommunicationIntention.tryParse(intention) : null;
    if (intention != null && parsedIntention == null) {
      throw ArgumentError('Invalid communication intention: $intention');
    }

    if (parsedIntention != null) {
      final existingInIntention = await getCategoriesForIntention(
        parsedIntention.key,
        includeHidden: true,
      );
      final duplicate = existingInIntention.any(
        (c) =>
            c.id != category.id &&
            c.nameAm.trim().toLowerCase() == amName.toLowerCase(),
      );
      if (duplicate) {
        throw StateError('A category named "$amName" already exists in ${parsedIntention.key}.');
      }
    }

    late final int categoryId;
    if (category.id <= 0) {
      FreeTierLimits.check('category',
          _categories.where((c) => c.slug.startsWith('custom_cat')).length,
          FreeTierLimits.maxCategories);
      categoryId = _newId();
      final slug = category.slug.trim().isNotEmpty
          ? category.slug.trim()
          : 'custom_cat_${DateTime.now().microsecondsSinceEpoch}';
      final nextOrder = category.sortOrder > 0 ? category.sortOrder : _categories.length;
      final createdCat = Category(
        id: categoryId,
        slug: slug,
        nameAm: amName,
        nameEn: category.nameEn.trim(),
        nameOm: category.nameOm?.trim(),
        nameTi: category.nameTi?.trim(),
        color: category.color,
        sortOrder: nextOrder,
        icon: category.icon,
      );
      _categories.add(createdCat);
      _emitSyncOp({'type': 'upsert_category', 'category': createdCat.toMap()});
    } else {
      final idx = _categories.indexWhere((c) => c.id == category.id);
      if (idx != -1) {
        final existing = _categories[idx];
        final updatedCat = Category(
          id: existing.id,
          slug: existing.slug,
          nameAm: amName,
          nameEn: category.nameEn.trim(),
          nameOm: category.nameOm?.trim(),
          nameTi: category.nameTi?.trim(),
          color: category.color,
          sortOrder: category.sortOrder,
          icon: category.icon,
        );
        _categories[idx] = updatedCat;
        _emitSyncOp({'type': 'upsert_category', 'category': updatedCat.toMap()});
      }
      categoryId = category.id;
    }

    if (parsedIntention != null) {
      final alreadyLinked = _intentionCategories.any(
        (ic) => ic.intention == parsedIntention.key && ic.categoryId == categoryId,
      );
      if (!alreadyLinked) {
        final currentOrders = _intentionCategories
            .where((ic) => ic.intention == parsedIntention.key)
            .map((ic) => ic.sortOrder);
        final nextOrder = currentOrders.isEmpty
            ? 0
            : (currentOrders.reduce((a, b) => a > b ? a : b) + 1);
        final link = IntentionCategory(
          intention: parsedIntention.key,
          categoryId: categoryId,
          sortOrder: nextOrder,
          isVisible: true,
        );
        _intentionCategories.add(link);
        _emitSyncOp({'type': 'upsert_intention_category', ...link.toMap()});
      }
    }

    _notifyMutation();
    return categoryId;
  }

  @override
  Future<void> removeCategoryFromIntention(
    String intention,
    int categoryId,
  ) async {
    final parsed = CommunicationIntention.tryParse(intention);
    if (parsed == null) return;
    _intentionCategories.removeWhere(
      (ic) => ic.intention == parsed.key && ic.categoryId == categoryId,
    );
    final slug =
        _categories.where((c) => c.id == categoryId).firstOrNull?.slug;
    if (kDefaultIntentionCategorySlugs[parsed.key]?.contains(slug) ?? false) {
      // A default category comes back with the vocabulary on the next load, so
      // the server has to remember that it is switched off here.
      _emitSyncOp({
        'type': 'upsert_intention_category',
        ...IntentionCategory(
          intention: parsed.key,
          categoryId: categoryId,
          sortOrder: 0,
          isVisible: false,
        ).toMap(),
      });
    } else {
      _emitSyncOp({
        'type': 'delete_intention_category',
        'intention': parsed.key,
        'category_id': categoryId,
      });
    }
    _notifyMutation();
  }

  @override
  Future<List<int>> getItemCategoryIds(String tileKey) async {
    final set = _itemCategories[tileKey];
    if (set == null) return const [];
    return set.toList(growable: false);
  }

  @override
  Future<void> setItemCategories(String tileKey, List<int> categoryIds) async {
    if (tileKey.trim().isEmpty) {
      throw ArgumentError('tileKey must not be empty.');
    }
    final validCatIds = _categories.map((c) => c.id).toSet();
    for (final catId in categoryIds) {
      if (!validCatIds.contains(catId)) {
        throw StateError('Invalid categoryId: $catId');
      }
    }
    _itemCategories[tileKey] = categoryIds.toSet();
    _emitSyncOp({
      'type': 'set_item_categories',
      'tile_key': tileKey,
      'category_ids': categoryIds,
    });
    _notifyMutation();
  }

  @override
  Future<List<String>> getTileKeysForCategory(int categoryId) async {
    final keys = <String>[];
    for (final entry in _itemCategories.entries) {
      if (entry.value.contains(categoryId)) keys.add(entry.key);
    }
    keys.sort();
    return keys;
  }

  @override
  Future<ContextExpression?> getContextExpression(
    String tileKey,
    String intention,
  ) async {
    final parsed = CommunicationIntention.tryParse(intention);
    if (parsed == null) return null;
    return _contextExpressions['$tileKey\u0000${parsed.key}'];
  }

  @override
  Future<List<ContextExpression>> getContextExpressions(String tileKey) async {
    return _contextExpressions.values
        .where((e) => e.tileKey == tileKey)
        .toList(growable: false);
  }

  @override
  Future<List<ContextExpression>> searchContextExpressions(String query) async {
    final clean = query.trim().toLowerCase();
    if (clean.isEmpty) return const [];
    return _contextExpressions.values.where((e) {
      return (e.textAm?.toLowerCase().contains(clean) ?? false) ||
          (e.textEn?.toLowerCase().contains(clean) ?? false) ||
          (e.textOm?.toLowerCase().contains(clean) ?? false) ||
          (e.textTi?.toLowerCase().contains(clean) ?? false);
    }).toList(growable: false);
  }

  @override
  Future<void> saveContextExpression(ContextExpression expression) async {
    expression.validate();
    final normIntention =
        CommunicationIntention.tryParse(expression.intention)!.key;
    final normalized = ContextExpression(
      tileKey: expression.tileKey,
      intention: normIntention,
      textAm: expression.textAm,
      textEn: expression.textEn,
      textOm: expression.textOm,
      textTi: expression.textTi,
      audioAm: expression.audioAm,
      audioEn: expression.audioEn,
      audioOm: expression.audioOm,
      audioTi: expression.audioTi,
      isCustomOverride: expression.isCustomOverride,
    );
    _contextExpressions['${expression.tileKey}\u0000$normIntention'] =
        normalized;
    _emitSyncOp({'type': 'upsert_context_expression', 'expression': normalized.toMap()});
    _notifyMutation();
  }

  @override
  Future<void> deleteContextExpression(String tileKey, String intention) async {
    final parsed = CommunicationIntention.tryParse(intention);
    if (parsed == null) return;
    _contextExpressions.remove('$tileKey\u0000${parsed.key}');
    _emitSyncOp({
      'type': 'delete_context_expression',
      'tile_key': tileKey,
      'intention': parsed.key,
    });
    _notifyMutation();
  }

  @override
  Future<List<CommunicationFolder>> getFolders({bool includeHidden = false}) async {
    final list = _folders
        .where((f) => includeHidden || f.isVisible)
        .toList(growable: false)
      ..sort((a, b) {
        final cmp = a.sortOrder.compareTo(b.sortOrder);
        return cmp != 0 ? cmp : (a.id ?? 0).compareTo(b.id ?? 0);
      });
    return list;
  }

  @override
  Future<int> saveFolder(CommunicationFolder folder) async {
    folder.validate();
    if (folder.id == null || folder.id! <= 0) {
      FreeTierLimits.check('hub', _folders.length, FreeTierLimits.maxFolders);
      final newId = _newId();
      final nextOrder = folder.sortOrder == 0 && _folders.isNotEmpty
          ? (_folders.map((f) => f.sortOrder).reduce((a, b) => a > b ? a : b) +
              1)
          : folder.sortOrder;
      final savedFolder = folder.copyWith(id: newId, sortOrder: nextOrder);
      _folders.add(savedFolder);
      _emitSyncOp({'type': 'upsert_folder', 'folder': savedFolder.toMap()});
      _notifyMutation();
      return newId;
    }
    final idx = _folders.indexWhere((f) => f.id == folder.id);
    if (idx != -1) {
      _folders[idx] = folder;
    } else {
      _folders.add(folder);
    }
    _emitSyncOp({'type': 'upsert_folder', 'folder': folder.toMap()});
    _notifyMutation();
    return folder.id!;
  }

  @override
  Future<void> deleteFolder(int folderId) async {
    _folders.removeWhere((f) => f.id == folderId);
    _folderItems.remove(folderId);
    _emitSyncOp({'type': 'delete_folder', 'id': folderId});
    _notifyMutation();
  }

  @override
  Future<List<FolderItem>> getFolderItems(int folderId) async {
    final items = _folderItems[folderId] ?? const <FolderItem>[];
    final sorted = List<FolderItem>.from(items)
      ..sort((a, b) {
        final cmp = a.sortOrder.compareTo(b.sortOrder);
        return cmp != 0 ? cmp : a.addedAt.compareTo(b.addedAt);
      });
    return sorted;
  }

  @override
  Future<void> addTileToFolder(int folderId, String tileKey) async {
    if (tileKey.trim().isEmpty) {
      throw ArgumentError('tileKey must not be empty.');
    }
    if (!_folders.any((f) => f.id == folderId)) {
      throw StateError('Folder $folderId does not exist.');
    }
    final list = _folderItems.putIfAbsent(folderId, () => <FolderItem>[]);
    if (list.any((fi) => fi.tileKey == tileKey)) return;
    final nextOrder = list.isEmpty
        ? 0
        : (list.map((e) => e.sortOrder).reduce((a, b) => a > b ? a : b) + 1);
    final fi = FolderItem(
      folderId: folderId,
      tileKey: tileKey,
      sortOrder: nextOrder,
      addedAt: DateTime.now().millisecondsSinceEpoch,
    );
    list.add(fi);
    _emitSyncOp({'type': 'add_folder_item', 'item': fi.toMap()});
    _notifyMutation();
  }

  @override
  Future<void> removeTileFromFolder(int folderId, String tileKey) async {
    _folderItems[folderId]?.removeWhere((fi) => fi.tileKey == tileKey);
    _emitSyncOp({
      'type': 'remove_folder_item',
      'folder_id': folderId,
      'tile_key': tileKey,
    });
    _notifyMutation();
  }

  @override
  Future<void> reorderFolderTiles(
    int folderId,
    List<String> orderedTileKeys,
  ) async {
    final list = _folderItems[folderId];
    if (list == null) return;
    for (int i = 0; i < orderedTileKeys.length; i++) {
      final idx = list.indexWhere((fi) => fi.tileKey == orderedTileKeys[i]);
      if (idx != -1) {
        final old = list[idx];
        list[idx] = FolderItem(
          folderId: old.folderId,
          tileKey: old.tileKey,
          sortOrder: i,
          addedAt: old.addedAt,
        );
        _emitSyncOp({'type': 'add_folder_item', 'item': list[idx].toMap()});
      }
    }
    _notifyMutation();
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
    final customItems =
        _items.where((it) => it.isCustom).map(_customItemPayload).toList();

    final mediaFiles = _collectCustomMediaFiles(
      customItems,
      tileOverridesJson: _settings[kCommunicatorTileOverridesSettingKey],
    );
    return {
      'version': 1,
      'exported_at': DateTime.now().toIso8601String(),
      'categories': _categories.map((c) => c.toMap()).toList(),
      'custom_items': customItems,
      'custom_media_files': mediaFiles,
      'user_layouts': _userLayouts.map((k, v) => MapEntry(k.toString(), v)),
      'saved_sentences': _savedSentences.map((s) => s.toMap()).toList(),
      'settings': {
        for (final e in _settings.entries)
          if (!kInstallationSettingKeys.contains(e.key)) e.key: e.value,
      },
      'favorites': [
        for (int i = 0; i < _favoriteKeys.length; i++)
          {
            'tile_key': _favoriteKeys[i],
            'sort_order': i,
            'created_at': _favoriteRecords[_favoriteKeys[i]]?.createdAt ?? 0,
            if (_favoriteRecords[_favoriteKeys[i]]?.defaultIntention != null)
              'default_intention':
                  _favoriteRecords[_favoriteKeys[i]]!.defaultIntention,
          },
      ],
      'recent_tiles': _recentTiles.values.map((e) => e.toMap()).toList(),
      'communicator_tile_prefs':
          _tilePrefs.values.map((e) => e.toMap()).toList(),
      'folders': _folders.map((f) => f.toMap()).toList(),
      'folder_items': [
        for (final list in _folderItems.values)
          for (final fi in list) fi.toMap(),
      ],
      'intention_categories':
          _intentionCategories.map((ic) => ic.toMap()).toList(),
      'item_categories': [
        for (final entry in _itemCategories.entries)
          for (final catId in entry.value)
            {'tile_key': entry.key, 'category_id': catId, 'sort_order': 0},
      ],
      'item_context_expressions':
          _contextExpressions.values.map((ce) => ce.toMap()).toList(),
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
    _applyData(data, restoredPaths, fromServer: false);
    _notifyMutation();
  }

  /// Shows what the server holds for this device. Unlike a restored backup it
  /// replaces the tiles that are open, keeps the server's IDs and is not sent
  /// back. It does not wait for anything, so no edit can slip in between.
  void applyServerState(Map<String, dynamic> data) {
    _items.removeWhere((it) => it.isCustom);
    _categories.removeWhere((c) => c.slug.startsWith('custom_cat'));
    _favoriteKeys.clear();
    _favoriteRecords.clear();
    _tilePrefs.clear();
    _folders.clear();
    _folderItems.clear();
    _contextExpressions.clear();
    _itemCategories.clear();
    _intentionCategories.clear();
    _applyData(data, const {}, fromServer: true);
  }

  /// A new word in the vocabulary may have been given the ID of a custom
  /// category made earlier. The custom one keeps it, as the server knows it by
  /// that ID; the built-in one moves to a fixed other ID.
  void _moveBuiltInCategory(int from) {
    final to = 500000 + from;
    for (var i = 0; i < _categories.length; i++) {
      if (_categories[i].id == from) {
        _categories[i] = _withCategoryId(_categories[i], to);
      }
    }
    for (var i = 0; i < _subcategories.length; i++) {
      final sub = _subcategories[i];
      if (sub.categoryId == from) {
        _subcategories[i] = Subcategory(
          id: sub.id,
          categoryId: to,
          slug: sub.slug,
          nameAm: sub.nameAm,
          nameEn: sub.nameEn,
          nameOm: sub.nameOm,
          nameTi: sub.nameTi,
          icon: sub.icon,
          sortOrder: sub.sortOrder,
        );
      }
    }
    for (var i = 0; i < _items.length; i++) {
      if (_items[i].categoryId == from && !_items[i].isCustom) {
        _items[i] = _items[i].copyWith(categoryId: to);
      }
    }
  }

  static Category _withCategoryId(Category c, int id) => Category(
        id: id,
        slug: c.slug,
        nameAm: c.nameAm,
        nameEn: c.nameEn,
        nameOm: c.nameOm,
        nameTi: c.nameTi,
        color: c.color,
        sortOrder: c.sortOrder,
        icon: c.icon,
      );

  void _applyData(
    Map<String, dynamic> data,
    Map<String, String> restoredPaths, {
    required bool fromServer,
  }) {
    void emit(Map<String, dynamic> op) {
      if (!fromServer) _emitSyncOp(op);
    }

    final categoryIds = <int, int>{};
    for (final c in _mapsIn(data['categories'])) {
      final oldId = (c['id'] as num?)?.toInt() ?? 0;
      final nameAm = c['name_am']?.toString() ?? '';
      if (oldId <= 0 || nameAm.trim().isEmpty) continue;
      final slug = c['slug']?.toString() ?? '';
      Category build(int id, String slug) => Category(
            id: id,
            slug: slug,
            nameAm: nameAm,
            nameEn: c['name_en']?.toString() ?? '',
            nameOm: c['name_om']?.toString(),
            nameTi: c['name_ti']?.toString(),
            color: (c['color'] as num?)?.toInt() ?? 0xFF0288D1,
            sortOrder: (c['sort_order'] as num?)?.toInt() ?? 0,
            icon: c['icon']?.toString(),
          );
      final idx = slug.isEmpty
          ? _categories.indexWhere((e) => e.id == oldId)
          : _categories.indexWhere((e) => e.slug == slug);
      if (idx != -1) {
        final old = _categories[idx];
        final next = build(old.id, old.slug);
        categoryIds[oldId] = old.id;
        if (jsonEncode(old.toMap()) != jsonEncode(next.toMap())) {
          _categories[idx] = next;
          emit({'type': 'upsert_category', 'category': next.toMap()});
        }
        continue;
      }
      final taken = _categories.any((e) => e.id == oldId);
      if (taken && fromServer) _moveBuiltInCategory(oldId);
      final id = taken && !fromServer ? _newId() : oldId;
      final created = build(id, slug.isEmpty ? 'custom_cat_$id' : slug);
      _categories.add(created);
      categoryIds[oldId] = id;
      emit({'type': 'upsert_category', 'category': created.toMap()});
    }
    final validCategories = {for (final c in _categories) c.id};
    int? categoryIdFor(Object? raw) {
      final old = (raw as num?)?.toInt();
      final id = categoryIds[old] ?? old;
      return validCategories.contains(id) ? id : null;
    }

    if (fromServer) {
      // Custom tiles keep their server IDs; built-in tiles are known by name,
      // so one that now has the same ID can take another.
      final serverIds = {
        for (final m in _mapsIn(data['custom_items'])) (m['id'] as num?)?.toInt(),
      };
      for (var i = 0; i < _items.length; i++) {
        if (serverIds.contains(_items[i].id)) {
          _items[i] = _items[i].copyWith(id: _newId());
        }
      }
    }
    final itemIds = _planItemIds(
      _mapsIn(data['custom_items']),
      usedIds: {for (final it in _items) it.id},
      existingCustom: {
        for (final it in _items)
          if (it.isCustom)
            it.id: _itemIdentity({'label_am': it.labelAm, 'label_en': it.labelEn}),
      },
    );
    for (final plan in itemIds.plans) {
      final id = plan.targetId ?? _newId();
      if (plan.oldId != null) itemIds.map[plan.oldId!] = id;
      final item = Item.fromMap({
        ..._importedItemRow(
          plan.source,
          restoredPaths,
          categoryId: categoryIdFor(plan.source['category_id']) ??
              _categories.firstOrNull?.id ??
              1,
        ),
        'id': id,
      });
      if (plan.exists) {
        _items[_items.indexWhere((e) => e.id == id)] = item;
      } else {
        _items.add(item);
      }
      emit({'type': 'upsert_custom_item', 'item': _customItemPayload(item)});
    }
    String tileKey(Object raw) => _remapTileKey(raw.toString(), itemIds.map);

    if (data['user_layouts'] is Map) {
      for (final entry in (data['user_layouts'] as Map).entries) {
        final tileId = int.tryParse(entry.key.toString());
        final pos = int.tryParse(entry.value.toString());
        if (tileId != null && pos != null) {
          _userLayouts[itemIds.map[tileId] ?? tileId] = pos;
        }
      }
    }

    for (final s in _mapsIn(data['saved_sentences'])) {
      final text = s['sentence_text']?.toString() ?? '';
      final createdAt = (s['created_at'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch;
      if (_savedSentences.any(
          (e) => e.sentenceText == text && e.createdAt == createdAt)) {
        continue;
      }
      _savedSentences.add(SavedSentence(
        id: _nextSentenceId(),
        tileIds: _importedTileIds(s['tile_ids'], itemIds.map),
        sentenceText: text,
        createdAt: createdAt,
      ));
    }

    if (data['settings'] is Map) {
      for (final entry in (data['settings'] as Map).entries) {
        final key = entry.key.toString();
        if (!fromServer && kInstallationSettingKeys.contains(key)) continue;
        var val = entry.value.toString();
        if (!fromServer && key == kCommunicatorTileOverridesSettingKey) {
          val = _remapTileOverridesJson(val, restoredPaths, itemIds.map);
        }
        _settings[key] = val;
        emit({'type': 'upsert_setting', 'key': key, 'value': val});
      }
    }

    var favoritesChanged = false;
    if (data['favorites'] is List) {
      for (final f in data['favorites'] as List) {
        final raw = f is Map ? f['tile_key'] : f;
        if (raw == null) continue;
        final key = tileKey(raw as Object);
        if (_favoriteKeys.contains(key)) continue;
        _favoriteKeys.add(key);
        final rec = f is Map
            ? FavoriteRecord.fromMap(
                {...Map<String, Object?>.from(f), 'tile_key': key})
            : FavoriteRecord(
                tileKey: key,
                sortOrder: _favoriteKeys.length - 1,
                createdAt: DateTime.now().millisecondsSinceEpoch,
              );
        _favoriteRecords[key] = rec;
        favoritesChanged = true;
        emit({'type': 'upsert_favorite', 'favorite': rec.toMap()});
      }
    }
    if (favoritesChanged) {
      emit({
        'type': 'set_favorite_order',
        'ordered_keys': List<String>.from(_favoriteKeys),
      });
    }

    for (final r in _mapsIn(data['recent_tiles'])) {
      if (r['tile_key'] == null) continue;
      final entry = RecentTileEntry.fromMap({
        ...Map<String, Object?>.from(r),
        'tile_key': tileKey(r['tile_key'] as Object),
      });
      _recentTiles[entry.tileKey] = entry;
    }

    for (final p in _mapsIn(data['communicator_tile_prefs'])) {
      if (p['tile_key'] == null) continue;
      final pref = CommunicatorTilePref.fromMap({
        ...Map<String, Object?>.from(p),
        'tile_key': tileKey(p['tile_key'] as Object),
      });
      _tilePrefs[pref.tileKey] = pref;
      emit({'type': 'upsert_tile_pref', 'pref': pref.toMap()});
    }

    for (final ic in _mapsIn(data['intention_categories'])) {
      final categoryId = categoryIdFor(ic['category_id']);
      if (ic['intention'] == null || categoryId == null) continue;
      final parsed = IntentionCategory.fromMap({
        ...Map<String, Object?>.from(ic),
        'category_id': categoryId,
      });
      final idx = _intentionCategories.indexWhere(
        (e) =>
            e.intention == parsed.intention &&
            e.categoryId == parsed.categoryId,
      );
      if (idx != -1) {
        final old = _intentionCategories[idx];
        if (old.sortOrder == parsed.sortOrder &&
            old.isVisible == parsed.isVisible) {
          continue;
        }
        _intentionCategories[idx] = parsed;
      } else {
        _intentionCategories.add(parsed);
      }
      emit({'type': 'upsert_intention_category', ...parsed.toMap()});
    }

    final importedCategories = <String, Set<int>>{};
    for (final row in _mapsIn(data['item_categories'])) {
      final categoryId = categoryIdFor(row['category_id']);
      if (row['tile_key'] == null || categoryId == null) continue;
      importedCategories
          .putIfAbsent(tileKey(row['tile_key'] as Object), () => <int>{})
          .add(categoryId);
    }
    importedCategories.forEach((key, ids) {
      final old = _itemCategories[key];
      if (old != null && old.length == ids.length && old.containsAll(ids)) {
        return;
      }
      _itemCategories[key] = ids;
      emit({
        'type': 'set_item_categories',
        'tile_key': key,
        'category_ids': ids.toList(),
      });
    });

    for (final row in _mapsIn(data['item_context_expressions'])) {
      if (row['tile_key'] == null || row['intention'] == null) continue;
      final ce = ContextExpression.fromMap({
        ...Map<String, Object?>.from(row),
        'tile_key': tileKey(row['tile_key'] as Object),
      });
      _contextExpressions['${ce.tileKey}\u0000${ce.intention}'] = ce;
      emit({'type': 'upsert_context_expression', 'expression': ce.toMap()});
    }

    final folderIds = <int, int>{};
    for (final f in _mapsIn(data['folders'])) {
      if (f['name_am'] == null) continue;
      final folder = CommunicationFolder.fromMap(Map<String, Object?>.from(f));
      final oldId = folder.id;
      final same = fromServer
          ? null
          : _folders
              .where((e) =>
                  e.nameAm == folder.nameAm && e.createdAt == folder.createdAt)
              .firstOrNull;
      if (same != null) {
        if (oldId != null) folderIds[oldId] = same.id!;
        continue;
      }
      final keepId =
          oldId != null && oldId > 0 && !_folders.any((e) => e.id == oldId);
      final id = keepId ? oldId : _newId();
      final restored = folder.copyWith(id: id);
      _folders.add(restored);
      if (oldId != null) folderIds[oldId] = id;
      emit({'type': 'upsert_folder', 'folder': restored.toMap()});
    }

    for (final fi in _mapsIn(data['folder_items'])) {
      final folderId = folderIds[(fi['folder_id'] as num?)?.toInt()];
      if (folderId == null || fi['tile_key'] == null) continue;
      final key = tileKey(fi['tile_key'] as Object);
      final list = _folderItems.putIfAbsent(folderId, () => <FolderItem>[]);
      if (list.any((e) => e.tileKey == key)) continue;
      final item = FolderItem(
        folderId: folderId,
        tileKey: key,
        sortOrder: (fi['sort_order'] as num?)?.toInt() ?? list.length,
        addedAt: (fi['added_at'] as num?)?.toInt() ??
            DateTime.now().millisecondsSinceEpoch,
      );
      list.add(item);
      emit({'type': 'add_folder_item', 'item': item.toMap()});
    }

    _applyDefaultMappings();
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

/// The maps in a list from a backup; anything else in it is skipped.
Iterable<Map<dynamic, dynamic>> _mapsIn(Object? raw) =>
    raw is List ? raw.whereType<Map<dynamic, dynamic>>() : const [];

/// `custom:5` becomes `custom:12` when tile 5 of the backup is tile 12 here.
String _remapTileKey(String key, Map<int, int> itemIds) {
  if (!key.startsWith('custom:')) return key;
  final id = itemIds[int.tryParse(key.substring(7))];
  return id == null ? key : 'custom:$id';
}

List<int> _importedTileIds(Object? raw, Map<int, int> itemIds) {
  try {
    final list = (raw is String ? jsonDecode(raw) : raw) as List;
    return [
      for (final e in list) itemIds[(e as num).toInt()] ?? e.toInt(),
    ];
  } catch (_) {
    return const [];
  }
}

String _itemIdentity(Map<dynamic, dynamic> row) =>
    '${row['label_am'] ?? ''}\u0000${row['label_en'] ?? ''}';

class _ItemPlan {
  const _ItemPlan(this.source, this.oldId, this.targetId, this.exists);

  final Map<dynamic, dynamic> source;
  final int? oldId;

  /// Null when a new ID has to be made.
  final int? targetId;
  final bool exists;
}

/// Decides which tile each custom tile of a backup becomes. A tile that is
/// still here is updated, so restoring twice does not make copies; an ID that
/// now belongs to another tile is not reused.
({List<_ItemPlan> plans, Map<int, int> map}) _planItemIds(
  Iterable<Map<dynamic, dynamic>> source, {
  required Set<int> usedIds,
  required Map<int, String> existingCustom,
}) {
  final used = {...usedIds};
  final open = {...existingCustom};
  final items = source.toList();
  final targets = List<int?>.filled(items.length, null);
  final exists = List<bool>.filled(items.length, false);
  int? oldIdOf(Map<dynamic, dynamic> m) => (m['id'] as num?)?.toInt();

  // First tiles with the same ID and words, then ones with the same words.
  for (var i = 0; i < items.length; i++) {
    final id = oldIdOf(items[i]);
    if (id != null && open[id] == _itemIdentity(items[i])) {
      targets[i] = id;
      exists[i] = true;
      open.remove(id);
    }
  }
  final plans = <_ItemPlan>[];
  final map = <int, int>{};
  for (var i = 0; i < items.length; i++) {
    final id = oldIdOf(items[i]);
    if (!exists[i]) {
      final identity = _itemIdentity(items[i]);
      final same = open.entries.where((e) => e.value == identity).firstOrNull;
      if (same != null) {
        targets[i] = same.key;
        exists[i] = true;
        open.remove(same.key);
      } else if (id != null && id > 0 && used.add(id)) {
        targets[i] = id;
      }
    }
    if (id != null && targets[i] != null) map[id] = targets[i]!;
    plans.add(_ItemPlan(items[i], id, targets[i], exists[i]));
  }
  return (plans: plans, map: map);
}

/// The `items` columns for one custom tile of a backup, without its ID.
Map<String, Object?> _importedItemRow(
  Map<dynamic, dynamic> item,
  Map<String, String> restoredPaths, {
  required int categoryId,
}) {
  String? text(String key) => item[key]?.toString();
  int flag(String key) => (item[key] == 1 || item[key] == true) ? 1 : 0;
  int whole(String key) => (item[key] as num?)?.toInt() ?? 0;
  final image =
      _remapPath(text('image_path') ?? text('symbol_path'), restoredPaths);
  final audioAm =
      _remapPath(text('audio_am') ?? text('audio_path'), restoredPaths);
  return {
    'category_id': categoryId,
    'label_am': text('label_am') ?? '',
    'label_en': text('label_en'),
    'label_om': text('label_om'),
    'label_ti': text('label_ti'),
    'symbol_path': image,
    'image_path': image,
    'audio_path': _remapPath(text('audio_path'), restoredPaths) ?? audioAm,
    'audio_en': _remapPath(text('audio_en'), restoredPaths),
    'audio_am': audioAm,
    'audio_om': _remapPath(text('audio_om'), restoredPaths),
    'audio_ti': _remapPath(text('audio_ti'), restoredPaths),
    'word_type': text('word_type'),
    'communicator_category': text('communicator_category'),
    'template_type': text('template_type'),
    'article_en': text('article_en') ?? '',
    'article_am': text('article_am') ?? '',
    'article_om': text('article_om') ?? '',
    'article_ti': text('article_ti') ?? '',
    'is_plural_en': flag('is_plural_en'),
    'is_plural_am': flag('is_plural_am'),
    'is_plural_om': flag('is_plural_om'),
    'is_plural_ti': flag('is_plural_ti'),
    'sentence_override_en': text('sentence_override_en'),
    'sentence_override_am': text('sentence_override_am'),
    'sentence_override_om': text('sentence_override_om'),
    'sentence_override_ti': text('sentence_override_ti'),
    'is_hidden': flag('is_hidden'),
    'is_custom': 1,
    'sort_order': whole('sort_order'),
    'position': whole('position'),
  };
}

String _remapTileOverridesJson(
  String rawJson,
  Map<String, String> restoredPaths,
  Map<int, int> itemIds,
) {
  if (restoredPaths.isEmpty && itemIds.isEmpty) return rawJson;
  final decoded = TileOverride.decodeMap(rawJson);
  if (decoded.isEmpty) return rawJson;
  final remapped = <String, TileOverride>{
    for (final entry in decoded.entries)
      _remapTileKey(entry.key, itemIds): entry.value.copyWithRemappedPaths(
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
