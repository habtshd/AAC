import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;
import 'package:sqflite/sqflite.dart';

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
  Future<void> importBackup(Map<String, dynamic> data);
  Future<void> recordSentenceTransitions(List<Item> items);
  Future<Map<String, int>> getNextWordCounts(String prev2, String prev1);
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
    final order = res.first['n'] as int;
    return _db.insert('items', {
      'category_id': categoryId,
      'label_am': labelAm,
      'label_en': labelEn,
      'symbol_path': symbolPath,
      'audio_path': audioPath,
      'word_type': wordType,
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
        'audio_path': audioPath,
      },
      where: 'id = ? AND is_custom = 1',
      whereArgs: [id],
    );
  }

  @override
  Future<void> deleteCustomItem(int id) async {
    await _db.delete('items', where: 'id = ? AND is_custom = 1', whereArgs: [id]);
    await _db.delete('user_layouts', where: 'tile_id = ?', whereArgs: [id]);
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
      await txn.delete('items', where: 'is_custom = 1');
      await txn.delete(
        'settings',
        where:
            "name NOT IN ('seed_version', 'reg_name', 'reg_phone', 'reg_agreed_at', 'trial_start_date', 'trial_end_date', 'trial_last_opened_date', 'reg_synced', 'auth_pin_hash', 'auth_signed_in', 'auth_device_id', 'sub_status', 'sub_plan', 'sub_token', 'sub_tx_id', 'sub_purchased_at', 'sub_expires_at', 'sub_last_verified_at', 'sub_trial_used')",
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
      'symbol_path': r['symbol_path'],
      'audio_path': r['audio_path'],
      'word_type': r['word_type'],
      'sort_order': r['sort_order'],
      'position': r['position'],
    }).toList();

    final layouts = await getUserLayouts();
    final sentences = await getSavedSentences();
    final settingsRows = await _db.query('settings');
    final settings = {for (final r in settingsRows) r['name'] as String: r['value'] as String};

    return {
      'version': 1,
      'exported_at': DateTime.now().toIso8601String(),
      'custom_items': customItems,
      'user_layouts': layouts.map((k, v) => MapEntry(k.toString(), v)),
      'saved_sentences': sentences.map((s) => s.toMap()).toList(),
      'settings': settings,
    };
  }

  @override
  Future<void> importBackup(Map<String, dynamic> data) async {
    await _db.transaction((txn) async {
      if (data['custom_items'] is List) {
        for (final item in data['custom_items'] as List) {
          if (item is Map) {
            await txn.insert('items', {
              'category_id': item['category_id'] ?? 1,
              'label_am': item['label_am'] ?? '',
              'label_en': item['label_en'],
              'symbol_path': item['symbol_path'],
              'audio_path': item['audio_path'],
              'word_type': item['word_type'],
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
          await txn.insert(
            'settings',
            {'name': entry.key.toString(), 'value': entry.value.toString()},
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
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

  static Future<InMemoryRepository> loadFromSeed() async {
    final str = await rootBundle.loadString(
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

        items.add(Item(
          id: itemId++,
          categoryId: currentCatId,
          subcategoryId: currentSubcatId,
          slug: itemSlug,
          labelAm: item['am'] as String,
          labelEn: item['en'] as String?,
          labelOm: item['om'] as String?,
          labelTi: item['ti'] as String?,
          symbolPath: item['symbol'] as String? ?? 'symbols/$rawSlug.png',
          audioPath: item['audio'] as String? ?? 'audio/am/$rawSlug.mp3',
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
    final id = _items.length + 1;
    _items.add(Item(
      id: id,
      categoryId: categoryId,
      labelAm: labelAm,
      labelEn: labelEn,
      symbolPath: symbolPath,
      audioPath: audioPath,
      wordType: wordType,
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
        audioPath: audioPath,
      );
    }
  }

  @override
  Future<void> deleteCustomItem(int id) async {
    _items.removeWhere((it) => it.id == id && it.isCustom);
    _userLayouts.remove(id);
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
      'symbol_path': it.symbolPath,
      'audio_path': it.audioPath,
      'word_type': it.wordType,
      'sort_order': it.position,
      'position': it.position,
    }).toList();

    return {
      'version': 1,
      'exported_at': DateTime.now().toIso8601String(),
      'custom_items': customItems,
      'user_layouts': _userLayouts.map((k, v) => MapEntry(k.toString(), v)),
      'saved_sentences': _savedSentences.map((s) => s.toMap()).toList(),
      'settings': Map<String, String>.from(_settings),
    };
  }

  @override
  Future<void> importBackup(Map<String, dynamic> data) async {
    if (data['custom_items'] is List) {
      for (final item in data['custom_items'] as List) {
        if (item is Map) {
          final id = _items.length + 1;
          _items.add(Item(
            id: id,
            categoryId: (item['category_id'] as num?)?.toInt() ?? 1,
            labelAm: item['label_am'] as String? ?? '',
            labelEn: item['label_en'] as String?,
            symbolPath: item['symbol_path'] as String?,
            audioPath: item['audio_path'] as String?,
            wordType: item['word_type'] as String?,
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
        _settings[entry.key.toString()] = entry.value.toString();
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
