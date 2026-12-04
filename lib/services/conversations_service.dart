import 'dart:convert';

import 'package:flutter/services.dart' show AssetBundle, rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A single turn in a Mom-and-Child AAC story conversation.
class ConversationTurn {
  const ConversationTurn({
    required this.speaker,
    required this.textAm,
    required this.textEn,
    required this.highlightSlugs,
    this.audioAm,
  });

  factory ConversationTurn.fromJson(Map<String, dynamic> json) {
    final slugsRaw = (json['highlight_slugs'] as List<dynamic>?) ?? const [];
    final rawAudioAm = (json['audio_am'] as String?)?.trim();
    return ConversationTurn(
      speaker: (json['speaker'] as String?) ?? 'mom',
      textAm: (json['text_am'] as String?) ?? '',
      textEn: (json['text_en'] as String?) ?? '',
      highlightSlugs: slugsRaw.map((e) => e.toString()).toList(growable: false),
      audioAm: (rawAudioAm != null && rawAudioAm.isNotEmpty) ? rawAudioAm : null,
    );
  }

  final String speaker;
  final String textAm;
  final String textEn;
  final List<String> highlightSlugs;
  final String? audioAm;

  bool get isMom => speaker == 'mom';
}

/// A full-category story conversation loaded from `assets/seed/conversations.json`.
class ConversationStory {
  const ConversationStory({
    required this.id,
    required this.categorySlug,
    required this.titleAm,
    required this.titleEn,
    required this.colorHex,
    required this.iconSlug,
    required this.wordCount,
    required this.turns,
  });

  factory ConversationStory.fromJson(Map<String, dynamic> json) {
    final turnsRaw = (json['turns'] as List<dynamic>?) ?? const [];
    return ConversationStory(
      id: (json['id'] as String?) ?? '',
      categorySlug: (json['category_slug'] as String?) ?? '',
      titleAm: (json['title_am'] as String?) ?? '',
      titleEn: (json['title_en'] as String?) ?? '',
      colorHex: (json['color'] as String?) ?? '#1976D2',
      iconSlug: (json['icon_slug'] as String?) ?? 'chat',
      wordCount: (json['word_count'] as num?)?.toInt() ?? 0,
      turns: turnsRaw
          .map((e) => ConversationTurn.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
    );
  }

  final String id;
  final String categorySlug;
  final String titleAm;
  final String titleEn;
  final String colorHex;
  final String iconSlug;
  final int wordCount;
  final List<ConversationTurn> turns;
}

/// Loads offline story conversations from `assets/seed/conversations.json`.
class ConversationsService {
  static const String seedAssetPath = 'assets/seed/conversations.json';

  static Future<List<ConversationStory>> loadConversations({
    AssetBundle? bundle,
  }) async {
    final source = bundle ?? rootBundle;
    final raw = await source.loadString(seedAssetPath);
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    final list = (decoded['conversations'] as List<dynamic>?) ?? const [];
    return list
        .map((e) => ConversationStory.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }
}

final conversationsProvider = FutureProvider<List<ConversationStory>>(
  (ref) => ConversationsService.loadConversations(),
);
