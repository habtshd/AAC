import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;

import 'web_user_identity.dart';

/// An item shared to the Community Library with its original destination metadata.
class SharedLibraryItem {
  const SharedLibraryItem({
    required this.id,
    required this.ownerId,
    required this.labelAm,
    this.labelEn,
    this.imagePath,
    this.audioAmPath,
    this.intention,
    this.categorySlug,
    this.communicatorCategory,
    required this.createdAt,
  });

  final int id;
  final String ownerId;
  final String labelAm;
  final String? labelEn;
  final String? imagePath;
  final String? audioAmPath;
  final String? intention;
  final String? categorySlug;
  final String? communicatorCategory;
  final int createdAt;

  String destinationBadge(String language) {
    final isAm = language == 'am';
    final intentLabel = switch (intention) {
      'greeting' => isAm ? 'ሰላምታ' : 'Greeting',
      'response' => isAm ? 'መልስ' : 'Response',
      'request' => isAm ? 'ፍላጎት' : 'Request',
      'question' => isAm ? 'ጥያቄ' : 'Question',
      'preference' => isAm ? 'ምርጫ' : 'Preference',
      _ => isAm ? 'የእኔ ካርዶች' : 'My Tiles',
    };
    final cat = categorySlug?.trim();
    if (cat != null && cat.isNotEmpty) {
      return '$intentLabel / $cat';
    }
    return intentLabel;
  }

  /// Accepts ints, doubles, or numeric strings (the API may send `"17"`).
  static int _toInt(Object? v) {
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v.trim()) ?? 0;
    return 0;
  }

  /// Converts any JSON scalar to a trimmed String, or null when absent.
  static String? _toStr(Object? v) {
    if (v == null) return null;
    return v.toString();
  }

  factory SharedLibraryItem.fromJson(Map<String, dynamic> json) {
    return SharedLibraryItem(
      id: _toInt(json['id']),
      ownerId: _toStr(json['owner_id']) ?? '',
      labelAm: _toStr(json['label_am']) ?? '',
      labelEn: _toStr(json['label_en']),
      imagePath: _toStr(json['image_path']),
      audioAmPath: _toStr(json['audio_am_path']),
      intention: _toStr(json['intention']),
      categorySlug: _toStr(json['category_slug']),
      communicatorCategory: _toStr(json['communicator_category']),
      createdAt: _toInt(json['created_at']),
    );
  }
}

/// Manages publishing user-created items to the shared Community Library
/// and browsing/importing items into the current user's private workspace.
class SharedLibraryService {
  SharedLibraryService._();

  static final SharedLibraryService instance = SharedLibraryService._();

  final List<SharedLibraryItem> _memoryItems = <SharedLibraryItem>[];
  int _nextMemoryId = 1;

  @visibleForTesting
  void resetMemory() {
    _memoryItems.clear();
    _nextMemoryId = 1;
  }

  Dio _buildDio() => Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 6),
          receiveTimeout: const Duration(seconds: 12),
          headers: <String, dynamic>{'X-AAC-User-Id': getWebUserId()},
        ),
      );

  Future<List<SharedLibraryItem>> fetchItems() async {
    if (!kIsWeb) {
      return List<SharedLibraryItem>.unmodifiable(_memoryItems.reversed);
    }
    final resp = await _buildDio().get<dynamic>('/api/library');
    final data = resp.data;
    if (data is Map && data['items'] is List) {
      return (data['items'] as List)
          .whereType<Map>()
          .map((m) => SharedLibraryItem.fromJson(Map<String, dynamic>.from(m)))
          .toList(growable: false);
    }
    return const <SharedLibraryItem>[];
  }

  Future<SharedLibraryItem> publishItem({
    required String labelAm,
    String? labelEn,
    String? imagePath,
    String? audioAmPath,
    String? intention,
    String? categorySlug,
    String? communicatorCategory,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (!kIsWeb) {
      final item = SharedLibraryItem(
        id: _nextMemoryId++,
        ownerId: getWebUserId(),
        labelAm: labelAm.trim(),
        labelEn: labelEn?.trim(),
        imagePath: imagePath,
        audioAmPath: audioAmPath,
        intention: intention,
        categorySlug: categorySlug,
        communicatorCategory: communicatorCategory,
        createdAt: now,
      );
      _memoryItems.add(item);
      return item;
    }

    final resp = await _buildDio().post<dynamic>(
      '/api/library',
      data: <String, dynamic>{
        'label_am': labelAm.trim(),
        'label_en': labelEn?.trim(),
        'image_path': imagePath,
        'audio_am_path': audioAmPath,
        'intention': intention,
        'category_slug': categorySlug,
        'communicator_category': communicatorCategory,
        'created_at': now,
      },
      options: Options(contentType: 'application/json'),
    );
    final data = resp.data;
    if (data is Map && data['item'] is Map) {
      return SharedLibraryItem.fromJson(
        Map<String, dynamic>.from(data['item'] as Map),
      );
    }
    return SharedLibraryItem(
      id: 0,
      ownerId: getWebUserId(),
      labelAm: labelAm.trim(),
      labelEn: labelEn?.trim(),
      imagePath: imagePath,
      audioAmPath: audioAmPath,
      intention: intention,
      categorySlug: categorySlug,
      communicatorCategory: communicatorCategory,
      createdAt: now,
    );
  }
}
