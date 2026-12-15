import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../services/asset_registry.dart';

class AacSymbol extends StatelessWidget {
  const AacSymbol({
    super.key,
    this.path,
    required this.slug,
    this.wordType,
    this.categorySlug,
    this.size = 72,
    this.animate = false,
    this.fallback,
  });

  final String? path;
  final String slug;
  final String? wordType;
  final String? categorySlug;
  final double size;
  final bool? animate;
  final Widget? fallback;

  // Kept for hot-reload compatibility with const AacSymbol instances.
  // ignore: unused_field
  static const Set<String> _animatedVerbSlugs = {
    'sleep',
    'open',
    'open_action',
    'finished',
    'want',
    'drank',
    'ate',
  };

  @override
  Widget build(BuildContext context) {
    try {
      final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 2.0;
      final cacheDim = (size * dpr).round().clamp(64, 512);

      if (path != null && path!.startsWith('data:image/')) {
        final commaIdx = path!.indexOf(',');
        if (commaIdx != -1 && commaIdx + 1 < path!.length) {
          final bytes = base64Decode(path!.substring(commaIdx + 1));
          return Image.memory(
            bytes,
            width: size,
            height: size,
            cacheWidth: cacheDim,
            gaplessPlayback: true,
            filterQuality: FilterQuality.medium,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => fallback ?? _buildVectorIcon(context),
          );
        }
      }

      if (path != null &&
          (path!.startsWith('/api/media/') ||
              path!.startsWith('https://') ||
              path!.startsWith('http://') ||
              (kIsWeb && path!.startsWith('blob:')))) {
        final resolvedUrl = (kIsWeb && path!.startsWith('/'))
            ? Uri.base.resolve(path!).toString()
            : path!;
        return Image.network(
          resolvedUrl,
          width: size,
          height: size,
          gaplessPlayback: true,
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => fallback ?? _buildVectorIcon(context),
        );
      }

      final bool isAbs = !kIsWeb &&
          path != null &&
          path!.isNotEmpty &&
          (path!.startsWith('/') || (path!.length > 2 && path![1] == ':'));

      if (isAbs) {
        final f = File(path!);
        if (f.existsSync() && f.lengthSync() > 0) {
          return Image.memory(
            f.readAsBytesSync(),
            width: size,
            height: size,
            cacheWidth: cacheDim,
            gaplessPlayback: true,
            filterQuality: FilterQuality.medium,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => fallback ?? _buildVectorIcon(context),
          );
        }
      }

      final rawCleanSlug = slug.contains('.') ? slug.split('.').last : slug;
      final cleanSlug = switch (rawCleanSlug) {
        'resp_yes' => 'yes',
        'resp_no' => 'no',
        'pain_shortcut' => 'pain',
        'emergency' => 'emergency_help',
        final s => s,
      };

      String? resolvedPath = path;
      if (resolvedPath != null && resolvedPath.isNotEmpty && !isAbs) {
        if (!AssetRegistry.isValidRelativeAssetPath(resolvedPath)) {
          resolvedPath = null;
        } else {
          resolvedPath = 'assets/${AssetRegistry.normalizeAssetPath(resolvedPath)}';
          if (resolvedPath.startsWith('assets/symbols/')) {
            final fileName = resolvedPath.substring('assets/symbols/'.length);
            if (fileName.contains('.')) {
              final parts = fileName.split('.');
              final rawBase =
                  parts.length > 2 ? parts[parts.length - 2] : parts.first;
              final mapped = switch (rawBase) {
                'resp_yes' => 'yes',
                'resp_no' => 'no',
                'pain_shortcut' => 'pain',
                'emergency' => 'emergency_help',
                final s => s,
              };
              resolvedPath = 'assets/symbols/$mapped.${parts.last}';
            }
          }
        }
      }

      final fallbackAssetPath = 'assets/symbols/$cleanSlug.png';
      final String primaryPath =
          (resolvedPath != null && resolvedPath.isNotEmpty && !isAbs)
              ? resolvedPath
              : fallbackAssetPath;

      return Image.asset(
        primaryPath,
        width: size,
        height: size,
        cacheWidth: cacheDim,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) {
          if (primaryPath != fallbackAssetPath) {
            return Image.asset(
              fallbackAssetPath,
              width: size,
              height: size,
              cacheWidth: cacheDim,
              gaplessPlayback: true,
              filterQuality: FilterQuality.medium,
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) =>
                  fallback ?? _buildVectorIcon(context),
            );
          }
          return fallback ?? _buildVectorIcon(context);
        },
      );
    } catch (_) {
      return fallback ?? _buildVectorIcon(context);
    }
  }

  Widget _buildVectorIcon(BuildContext context) {
    try {
      final cleanSlug = slug.contains('.') ? slug.split('.').last : slug;
      final iconData = _getSymbolIcon(cleanSlug, wordType);
      final color = _getSymbolColor(wordType, categorySlug);

      return Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        child: CustomPaint(
          size: Size(size, size),
          painter: _SymbolPainter(
            slug: cleanSlug,
            wordType: wordType,
            color: color,
            fallbackIcon: iconData,
          ),
        ),
      );
    } catch (_) {
      return Icon(Icons.touch_app, size: size, color: const Color(0xFF37474F));
    }
  }

  IconData _getSymbolIcon(String s, String? type) {
    // People
    if (s == 'mom' || s == 'family') return Icons.family_restroom;
    if (s == 'dad') return Icons.person;
    if (s == 'brother' || s == 'sister') return Icons.face;
    if (s == 'grandma' || s == 'grandpa') return Icons.elderly;
    if (s == 'baby') return Icons.child_care;
    if (s == 'doctor') return Icons.medical_services;
    if (s == 'police') return Icons.local_police;
    if (s == 'neighbor' || s == 'cousin_uncle' || s == 'cousin_aunt') return Icons.group;

    // Feelings
    if (s == 'happy') return Icons.sentiment_satisfied_alt;
    if (s == 'shy') return Icons.sentiment_neutral;
    if (s == 'bored') return Icons.sentiment_dissatisfied;
    if (s == 'fell') return Icons.personal_injury;
    if (s == 'sleepy') return Icons.bedtime;
    if (s == 'thinking') return Icons.psychology;
    if (s == 'dont_understand') return Icons.help_outline;
    if (s == 'scared') return Icons.sentiment_very_dissatisfied;
    if (s == 'calm') return Icons.self_improvement;
    if (s == 'sad') return Icons.sentiment_dissatisfied;
    if (s == 'angry') return Icons.mood_bad;

    // Time
    if (s == 'now') return Icons.access_time_filled;
    if (s == 'today') return Icons.today;
    if (s == 'earlier') return Icons.history;
    if (s == 'yesterday') return Icons.event_repeat;

    // Food
    if (s == 'injera' || s == 'wat' || s == 'doro_wat' || s == 'shiro' || s == 'gomen') {
      return Icons.dinner_dining;
    }
    if (s == 'pasta' || s == 'rice') return Icons.ramen_dining;
    if (s == 'scrambled_eggs') return Icons.egg;
    if (s == 'meat' || s == 'tibs') return Icons.kebab_dining;
    if (s == 'dabo') return Icons.bakery_dining;
    if (s == 'pizza') return Icons.local_pizza;
    if (s == 'burger') return Icons.lunch_dining;
    if (s == 'potato') return Icons.lunch_dining;
    if (s == 'water') return Icons.water_drop;
    if (s == 'milk') return Icons.local_drink;
    if (s == 'juice') return Icons.emoji_food_beverage;
    if (s == 'tea' || s == 'coffee') return Icons.coffee;

    // Objects
    if (s == 'sweater' || s == 'dress' || s == 'pants' || s == 'jacket') return Icons.checkroom;
    if (s == 'shoes' || s == 'socks') return Icons.roller_skating;
    if (s == 'pen' || s == 'pencil') return Icons.edit;
    if (s == 'balloon') return Icons.celebration;
    if (s == 'bag') return Icons.backpack;
    if (s == 'toy') return Icons.smart_toy;
    if (s == 'glasses') return Icons.visibility;
    if (s == 'chair') return Icons.chair;
    if (s == 'table') return Icons.table_bar;
    if (s == 'window') return Icons.window;
    if (s == 'door') return Icons.door_front_door;
    if (s == 'phone') return Icons.phone_android;
    if (s == 'scarf') return Icons.dry_cleaning;
    if (s == 'eraser') return Icons.auto_fix_high;
    if (s == 'sharpener') return Icons.build;

    // Verbs / Core
    if (s == 'want') return Icons.favorite;
    if (s == 'stopped') return Icons.pan_tool;
    if (s == 'received') return Icons.move_to_inbox;
    if (s == 'gave') return Icons.volunteer_activism;
    if (s == 'helped') return Icons.handshake;
    if (s == 'drank' || s == 'drank_verb') return Icons.local_drink;
    if (s == 'saw') return Icons.visibility;
    if (s == 'placed') return Icons.input;
    if (s == 'ate') return Icons.restaurant;
    if (s == 'went') return Icons.directions_walk;
    if (s == 'played') return Icons.sports_soccer;
    if (s == 'came') return Icons.directions_run;
    if (s == 'sitting') return Icons.airline_seat_recline_normal;
    if (s == 'waited') return Icons.hourglass_top;
    if (s == 'finished') return Icons.task_alt;
    if (s == 'toilet') return Icons.wc;

    // Questions
    if (s == 'what') return Icons.help;
    if (s == 'who') return Icons.person_search;
    if (s == 'where') return Icons.place;
    if (s == 'when') return Icons.schedule;

    // Greetings
    if (s == 'hello') return Icons.waving_hand;
    if (s == 'thank_you') return Icons.thumb_up;
    if (s == 'sorry') return Icons.sentiment_dissatisfied;
    if (s == 'please') return Icons.front_hand;
    if (s == 'welcome') return Icons.door_sliding;
    if (s.startsWith('fine') || s.startsWith('good_')) return Icons.wb_sunny;

    // Response panel items
    if (s == 'yes' || s == 'resp_yes') return Icons.thumb_up;
    if (s == 'no' || s == 'resp_no') return Icons.thumb_down;
    if (s == 'resp_is') return Icons.check_circle;
    if (s == 'resp_is_not') return Icons.cancel;
    if (s == 'resp_ok') return Icons.task_alt;
    if (s == 'resp_why') return Icons.help_outline;

    return Icons.widgets_outlined;
  }

  Color _getSymbolColor(String? type, String? cat) {
    if (type == 'question' || type == 'core') return const Color(0xFF7B1FA2);
    if (type == 'verb') return const Color(0xFF673AB7);
    if (type == 'feeling') return const Color(0xFF388E3C);
    if (type == 'time') return const Color(0xFF8E24AA);
    if (type == 'food') return const Color(0xFF1976D2);
    if (type == 'object') return const Color(0xFFC2185B);
    if (type == 'people' || type == 'person') return const Color(0xFF558B2F);
    if (type == 'greeting' || type == 'greetings') return const Color(0xFF546E7A);
    if (type == 'place') return const Color(0xFF7B1FA2);
    if (type == 'action') return const Color(0xFFE65100);
    if (type == 'body') return const Color(0xFFD84315);
    if (type == 'animal') return const Color(0xFFF57F17);

    if (cat == 'home') return const Color(0xFF0288D1);
    if (cat == 'feelings') return const Color(0xFF388E3C);
    if (cat == 'food') return const Color(0xFF1976D2);
    if (cat == 'objects') return const Color(0xFFC2185B);
    if (cat == 'people') return const Color(0xFF558B2F);
    if (cat == 'greetings') return const Color(0xFF546E7A);
    if (cat == 'places') return const Color(0xFF7B1FA2);
    if (cat == 'actions') return const Color(0xFFE65100);
    if (cat == 'body') return const Color(0xFFD84315);
    if (cat == 'animals') return const Color(0xFFF57F17);

    return const Color(0xFF37474F);
  }
}

class _SymbolPainter extends CustomPainter {
  const _SymbolPainter({
    required this.slug,
    this.wordType,
    required this.color,
    required this.fallbackIcon,
  });

  final String slug;
  final String? wordType;
  final Color color;
  final IconData fallbackIcon;

  @override
  void paint(Canvas canvas, Size size) {
    try {
      final w = size.width;
      final h = size.height;

      // Draw rich illustration for people with diverse darker skin tones
      if (wordType == 'people' || wordType == 'person' || slug == 'mom' || slug == 'dad' || slug == 'brother' ||
          slug == 'sister' || slug == 'grandma' || slug == 'grandpa' || slug == 'baby' ||
          slug == 'doctor' || slug == 'police') {
        _drawPersonIllustration(canvas, size);
        return;
      }

      // Draw special food illustrations
      if (slug == 'injera') {
        _drawInjera(canvas, size);
        return;
      }

      if (slug == 'coffee' || slug == 'tea') {
        _drawCoffee(canvas, size);
        return;
      }

      // Default: draw crisp icon with soft circular backdrop
      final bgPaint = Paint()
        ..color = color.withValues(alpha: 0.12)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(Offset(w / 2, h / 2), w * 0.46, bgPaint);

      final borderPaint = Paint()
        ..color = color.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0;
      canvas.drawCircle(Offset(w / 2, h / 2), w * 0.46, borderPaint);

      final textPainter = TextPainter(
        text: TextSpan(
          text: String.fromCharCode(fallbackIcon.codePoint),
          style: TextStyle(
            fontSize: w * 0.58,
            fontFamily: fallbackIcon.fontFamily,
            package: fallbackIcon.fontPackage,
            color: color,
          ),
        ),
        textDirection: TextDirection.ltr,
      );
      textPainter.layout();
      textPainter.paint(
        canvas,
        Offset((w - textPainter.width) / 2, (h - textPainter.height) / 2),
      );
    } catch (_) {
      // In case of canvas/text layout issues, ensure painter never throws
    }
  }

  void _drawPersonIllustration(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;

    // Dark skin tones
    const skinTone = Color(0xFF6D4C41);
    const skinToneHighlight = Color(0xFF795548);
    const hairColor = Color(0xFF212121);

    // Background circle
    final bgPaint = Paint()..color = const Color(0xFFDCEDC8);
    canvas.drawCircle(Offset(cx, h / 2), w * 0.48, bgPaint);

    // Body / Shirt
    final shirtPaint = Paint()
      ..color = (slug == 'doctor')
          ? Colors.white
          : (slug == 'police' ? const Color(0xFF1565C0) : const Color(0xFF43A047));
    final bodyPath = Path()
      ..moveTo(cx - w * 0.36, h * 0.95)
      ..quadraticBezierTo(cx, h * 0.65, cx + w * 0.36, h * 0.95)
      ..close();
    canvas.drawPath(bodyPath, shirtPaint);

    // Stethoscope if doctor
    if (slug == 'doctor') {
      final stethPaint = Paint()
        ..color = const Color(0xFF37474F)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5;
      canvas.drawArc(
        Rect.fromCircle(center: Offset(cx, h * 0.72), radius: w * 0.18),
        0.2,
        2.7,
        false,
        stethPaint,
      );
    }

    // Neck
    final neckPaint = Paint()..color = skinTone;
    canvas.drawRect(
      Rect.fromCenter(center: Offset(cx, h * 0.62), width: w * 0.16, height: h * 0.14),
      neckPaint,
    );

    // Face / Head (dark skin tone)
    final facePaint = Paint()..color = skinTone;
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, h * 0.42), width: w * 0.46, height: h * 0.52),
      facePaint,
    );

    // Cheeks / highlights
    final cheekPaint = Paint()..color = skinToneHighlight;
    canvas.drawCircle(Offset(cx - w * 0.13, h * 0.46), w * 0.06, cheekPaint);
    canvas.drawCircle(Offset(cx + w * 0.13, h * 0.46), w * 0.06, cheekPaint);

    // Hair
    final hairPaint = Paint()..color = hairColor;
    if (slug == 'grandpa' || slug == 'grandma') {
      // White / grey netela or hair
      final elderPaint = Paint()..color = const Color(0xFFEEEEEE);
      canvas.drawArc(
        Rect.fromCenter(center: Offset(cx, h * 0.35), width: w * 0.52, height: h * 0.48),
        3.14,
        3.14,
        true,
        elderPaint,
      );
    } else if (slug == 'mom' || slug == 'sister') {
      // Braided / styled hair
      canvas.drawArc(
        Rect.fromCenter(center: Offset(cx, h * 0.32), width: w * 0.52, height: h * 0.44),
        3.14,
        3.14,
        true,
        hairPaint,
      );
      canvas.drawCircle(Offset(cx - w * 0.22, h * 0.42), w * 0.08, hairPaint);
      canvas.drawCircle(Offset(cx + w * 0.22, h * 0.42), w * 0.08, hairPaint);
    } else {
      // Short hair
      canvas.drawArc(
        Rect.fromCenter(center: Offset(cx, h * 0.32), width: w * 0.48, height: h * 0.38),
        3.14,
        3.14,
        true,
        hairPaint,
      );
    }

    // Eyes
    final eyePaint = Paint()..color = const Color(0xFF212121);
    canvas.drawCircle(Offset(cx - w * 0.09, h * 0.42), w * 0.035, eyePaint);
    canvas.drawCircle(Offset(cx + w * 0.09, h * 0.42), w * 0.035, eyePaint);

    // Smile
    final smilePaint = Paint()
      ..color = const Color(0xFF212121)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2.2;
    canvas.drawArc(
      Rect.fromCenter(center: Offset(cx, h * 0.49), width: w * 0.16, height: h * 0.12),
      0.2,
      2.74,
      false,
      smilePaint,
    );
  }

  void _drawInjera(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;
    final cy = h / 2;

    // Traditional circular basket/plate
    final basketPaint = Paint()..color = const Color(0xFF8D6E63);
    canvas.drawCircle(Offset(cx, cy), w * 0.46, basketPaint);

    // Injera base (creamy / beige honeycomb)
    final injeraPaint = Paint()..color = const Color(0xFFD7CCC8);
    canvas.drawCircle(Offset(cx, cy), w * 0.40, injeraPaint);

    // Injera texture dots
    final dotPaint = Paint()..color = const Color(0xFFBCAAA4);
    for (int i = 0; i < 8; i++) {
      canvas.drawCircle(
        Offset(cx + (w * 0.22) * (i.isEven ? 1 : -1) * 0.6,
            cy + (h * 0.22) * (i > 3 ? 1 : -1) * 0.6),
        w * 0.02,
        dotPaint,
      );
    }

    // Injera rolls
    final rollPaint = Paint()
      ..color = const Color(0xFFEFEBE9)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.07
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(Offset(cx - w * 0.2, cy - h * 0.08), Offset(cx + w * 0.2, cy - h * 0.08), rollPaint);
    canvas.drawLine(Offset(cx - w * 0.18, cy + h * 0.12), Offset(cx + w * 0.18, cy + h * 0.12), rollPaint);

    // Sauces/Wat in center
    final watPaint = Paint()..color = const Color(0xFFC62828);
    canvas.drawCircle(Offset(cx - w * 0.08, cy), w * 0.07, watPaint);

    final shiroPaint = Paint()..color = const Color(0xFFEF6C00);
    canvas.drawCircle(Offset(cx + w * 0.08, cy), w * 0.07, shiroPaint);
  }

  void _drawCoffee(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;
    final cy = h / 2;

    final bgPaint = Paint()..color = const Color(0xFFFFF3E0);
    canvas.drawCircle(Offset(cx, cy), w * 0.46, bgPaint);

    // Traditional Jebena body
    final clayPaint = Paint()..color = const Color(0xFF3E2723);
    canvas.drawCircle(Offset(cx, cy + h * 0.08), w * 0.24, clayPaint);

    // Jebena neck & spout
    final neckPath = Path()
      ..moveTo(cx - w * 0.06, cy + h * 0.04)
      ..lineTo(cx - w * 0.04, cy - h * 0.24)
      ..lineTo(cx + w * 0.04, cy - h * 0.24)
      ..lineTo(cx + w * 0.06, cy + h * 0.04)
      ..close();
    canvas.drawPath(neckPath, clayPaint);

    // Spout
    final spoutPaint = Paint()
      ..color = const Color(0xFF3E2723)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.04
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(cx - w * 0.14, cy), Offset(cx - w * 0.26, cy - h * 0.14), spoutPaint);

    // Handle
    canvas.drawArc(
      Rect.fromCenter(center: Offset(cx + w * 0.18, cy - h * 0.02), width: w * 0.18, height: h * 0.28),
      -1.5,
      3.0,
      false,
      spoutPaint,
    );

    // Small sini cup beside it
    final cupPaint = Paint()..color = Colors.white;
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx + w * 0.24, cy + h * 0.22), width: w * 0.18, height: h * 0.14),
      cupPaint,
    );
    final coffeeInside = Paint()..color = const Color(0xFF4E342E);
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx + w * 0.24, cy + h * 0.20), width: w * 0.14, height: h * 0.08),
      coffeeInside,
    );
  }

  @override
  bool shouldRepaint(covariant _SymbolPainter oldDelegate) =>
      oldDelegate.slug != slug ||
      oldDelegate.wordType != wordType ||
      oldDelegate.color != color ||
      oldDelegate.fallbackIcon != fallbackIcon;
}
