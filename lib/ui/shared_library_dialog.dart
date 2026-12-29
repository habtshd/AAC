import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';

import '../data/free_tier_limits.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../services/shared_library_service.dart';
import 'pro_subscription_page.dart';
import 'symbol_widget.dart';
import 'communicator_widgets.dart';

/// Short, readable display code for an owner ID, e.g. `UA 0001`.
/// Sequential IDs (`UA0001`, assigned by the server) are shown as-is.
/// Older random IDs fall back to a stable SHA-256 based code.
String shortUserCode(String ownerId) {
  final seq = RegExp(r'^UA(\d+)$').firstMatch(ownerId.trim());
  if (seq != null) {
    return 'UA ${seq.group(1)!.padLeft(4, '0')}';
  }
  final digest = sha256.convert(utf8.encode(ownerId)).bytes;
  final n = ((digest[0] << 24) | (digest[1] << 16) | (digest[2] << 8) | digest[3])
      .abs() % 10000;
  return 'UA ${n.toString().padLeft(4, '0')}';
}

/// Asks the user after saving a new item whether to also publish it to
/// the shared Community Library (`true` = Yes, `false` = No / private only).
Future<bool> showShareToLibraryPrompt(
  BuildContext context, {
  required String language,
  required bool highContrast,
}) async {
  if (FreeTierLimits.limited || FreeTierLimits.proOnlyLimited) {
    return false;
  }
  final res = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) {
      final isAm = kUiLanguage == 'am';
      final bg = highContrast ? const Color(0xFF111827) : Colors.white;
      final titleColor = highContrast ? Colors.white : const Color(0xFF0F172A);
      final mutedColor =
          highContrast ? Colors.white70 : const Color(0xFF475569);
      return Dialog(
        key: const Key('share_to_library_dialog'),
        backgroundColor: bg,
        surfaceTintColor: Colors.transparent,
        insetPadding: const EdgeInsets.fromLTRB(20, 24, 20, 90),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: highContrast
              ? const BorderSide(color: Colors.white54, width: 1.5)
              : BorderSide.none,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  isAm ? 'ወደ ላይብረሪ ይጨመር?' : 'Add to Shared Library?',
                  style: TextStyle(
                    fontFamily: 'Menbere',
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: titleColor,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  isAm
                      ? 'ሌሎች ተጠቃሚዎች እንዲያገኙት ወደ የጋራ ላይብረሪ ማስቀመጥ ይፈልጋሉ? (አይ ካሉ ለእርስዎ ብቻ ይታያል።)'
                      : 'Do you want to put this in the shared library so other users can add it to their own boards? (No keeps it private to you.)',
                  style: TextStyle(
                    fontFamily: 'Menbere',
                    fontSize: 13.5,
                    height: 1.4,
                    color: mutedColor,
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        key: const Key('share_to_library_no_btn'),
                        onPressed: () => Navigator.of(ctx).pop(false),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 44),
                          foregroundColor: titleColor,
                          side: BorderSide(
                            color: highContrast
                                ? Colors.white54
                                : const Color(0xFFCBD5E1),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          isAm ? 'አይ (ለእኔ ብቻ)' : 'No (Private)',
                          style: const TextStyle(
                            fontFamily: 'Menbere',
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        key: const Key('share_to_library_yes_btn'),
                        onPressed: () => Navigator.of(ctx).pop(true),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 44),
                          backgroundColor: highContrast
                              ? Colors.white
                              : const Color(0xFF111827),
                          foregroundColor:
                              highContrast ? Colors.black : Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          isAm ? 'አዎ' : 'Yes',
                          style: const TextStyle(
                            fontFamily: 'Menbere',
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
  return res == true;
}

/// Dialog allowing users to browse Community Library items and add any item
/// to their own private workspace at its destination.
Future<bool?> showSharedLibraryBrowserDialog(
  BuildContext context, {
  required Repository repository,
  required String language,
  required bool highContrast,
  SharedLibraryService? service,
}) async {
  if (FreeTierLimits.limited || FreeTierLimits.proOnlyLimited) {
    final featureLabel = switch (language) {
      'am' => 'የጋራ ላይብረሪ (Shared Library)',
      'om' => 'Kuusaa Waliinii (Shared Library)',
      'ti' => 'ናይ ሓባር ላይብረሪ (Shared Library)',
      _ => 'Shared Library',
    };
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ProSubscriptionPage(requestedFeature: featureLabel),
      ),
    );
    return false;
  }
  return showDialog<bool>(
    context: context,
    builder: (_) => _SharedLibraryBrowserDialog(
      repository: repository,
      language: language,
      highContrast: highContrast,
      service: service ?? SharedLibraryService.instance,
    ),
  );
}

class _SharedLibraryBrowserDialog extends StatefulWidget {
  const _SharedLibraryBrowserDialog({
    required this.repository,
    required this.language,
    required this.highContrast,
    required this.service,
  });

  final Repository repository;
  final String language;
  final bool highContrast;
  final SharedLibraryService service;

  @override
  State<_SharedLibraryBrowserDialog> createState() =>
      _SharedLibraryBrowserDialogState();
}

class _SharedLibraryBrowserDialogState
    extends State<_SharedLibraryBrowserDialog> {
  bool _loading = true;
  String? _error;
  List<SharedLibraryItem> _items = const <SharedLibraryItem>[];
  final Set<int> _addedIds = <int>{};
  final Set<int> _addingIds = <int>{};
  bool _addedAny = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await widget.service.fetchItems();
      if (!mounted) return;
      setState(() {
        _items = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'የጋራ ላይብረሪውን መጫን አልተቻለም። ኢንተርኔትዎን ያረጋግጡና እንደገና ይሞክሩ።';
      });
    }
  }

  Future<void> _addToMine(SharedLibraryItem item) async {
    if (_addedIds.contains(item.id)) return;
    final text = item.labelAm.trim();
    if (text.isEmpty) return;

    if (!_addingIds.add(item.id)) return;

    final String? image;
    final String? audio;
    try {
      // Kept on the device so the new tile also works offline.
      image = await widget.service.saveForOffline(item.imagePath);
      audio = await widget.service.saveForOffline(item.audioAmPath);
    } catch (_) {
      _addingIds.remove(item.id);
      if (!mounted) return;
      setState(() => _error =
          'ማውረድ አልተሳካም። ኢንተርኔትዎን ያረጋግጡና እንደገና ይሞክሩ።');
      return;
    }

    final intention = CommunicationIntention.tryParse(item.intention);
    final templateType = switch (intention) {
      CommunicationIntention.greeting => 'greeting',
      CommunicationIntention.question => 'question',
      CommunicationIntention.preference => 'preference',
      CommunicationIntention.request => 'request',
      _ => 'response',
    };

    try {
      final id = await widget.repository.saveCustomWord(
        CustomWordInput(
          labelEn: (item.labelEn != null && item.labelEn!.trim().isNotEmpty)
              ? item.labelEn!.trim()
              : text,
          labelAm: text,
          labelOm: text,
          labelTi: text,
          sentenceOverrideAm: text,
          sentenceOverrideEn: text,
          sentenceOverrideOm: text,
          sentenceOverrideTi: text,
          imagePath: image,
          audioAm: audio,
          audioEn: audio,
          audioOm: audio,
          audioTi: audio,
          // Older versions shared words from user-made request categories as
          // 'responses'; they are not answers, so keep them out of that hub.
          communicatorCategory: item.communicatorCategory == 'responses' &&
                  (intention == CommunicationIntention.request ||
                      intention == CommunicationIntention.question ||
                      intention == CommunicationIntention.preference)
              ? 'things'
              : item.communicatorCategory ?? 'responses',
          templateType: templateType,
        ),
      );
      final tileKey = 'custom:$id';
      final catSlug = item.categorySlug?.trim();
      if (catSlug != null && catSlug.isNotEmpty) {
        final cats = await widget.repository.categories();
        final match = cats.where((c) => c.slug == catSlug).firstOrNull;
        if (match != null) {
          await widget.repository.setItemCategories(tileKey, [match.id]);
        }
      }
      if (intention != null) {
        await widget.repository.saveContextExpression(
          ContextExpression(
            tileKey: tileKey,
            intention: intention.key,
            textAm: text,
            textEn: text,
            textOm: text,
            textTi: text,
            audioAm: audio,
            audioEn: audio,
            audioOm: audio,
            audioTi: audio,
            isCustomOverride: true,
          ),
        );
      }

      if (!mounted) return;
      setState(() {
        _addedIds.add(item.id);
        _addedAny = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = '$e');
    } finally {
      _addingIds.remove(item.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAm = kUiLanguage == 'am';
    final hc = widget.highContrast;
    final bg = hc ? const Color(0xFF111827) : Colors.white;
    final titleColor = hc ? Colors.white : const Color(0xFF0F172A);
    final muted = hc ? Colors.white70 : const Color(0xFF64748B);
    final cardBg = hc ? const Color(0xFF1F2937) : const Color(0xFFF8FAFC);
    final border = hc ? Colors.white38 : const Color(0xFFE2E8F0);

    return Dialog(
      key: const Key('shared_library_browser_dialog'),
      backgroundColor: bg,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.fromLTRB(20, 24, 20, 90),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: hc
            ? const BorderSide(color: Colors.white54, width: 1.5)
            : BorderSide.none,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 480),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isAm ? 'የጋራ ላይብረሪ' : 'Shared Library',
                          style: TextStyle(
                            fontFamily: 'Menbere',
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: titleColor,
                          ),
                        ),
                        Text(
                          key: const Key('shared_library_counts'),
                          isAm
                              ? 'ዕቃዎች: ${_items.length} · ተጠቃሚዎች: ${_items.map((e) => e.ownerId).toSet().length}'
                              : 'Items: ${_items.length} · Users: ${_items.map((e) => e.ownerId).toSet().length}',
                          style: TextStyle(
                            fontFamily: 'Menbere',
                            fontSize: 10,
                            color: muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  OutlinedButton(
                    key: const Key('shared_library_close_btn'),
                    onPressed: () => Navigator.of(context).pop(_addedAny),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 38),
                      foregroundColor: titleColor,
                      side: BorderSide(color: border),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Text(
                      isAm ? 'ዝጋ' : 'Done',
                      style: const TextStyle(
                        fontFamily: 'Menbere',
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (_error != null) ...[
                Text(
                  _error!,
                  style: const TextStyle(color: Colors.red, fontSize: 12.5),
                ),
                const SizedBox(height: 8),
              ],
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _items.isEmpty
                        ? Center(
                            child: Text(
                              isAm
                                  ? 'በጋራ ላይብረሪ ውስጥ ምንም ቃል የለም።'
                                  : 'No shared items in the library yet.',
                              style: TextStyle(
                                fontFamily: 'Menbere',
                                color: muted,
                                fontSize: 14,
                              ),
                            ),
                          )
                        : ListView.separated(
                            itemCount: _items.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 8),
                            itemBuilder: (_, idx) {
                              final item = _items[idx];
                              final added = _addedIds.contains(item.id);
                              return Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: cardBg,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: border),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 48,
                                      height: 48,
                                      padding: const EdgeInsets.all(4),
                                      decoration: BoxDecoration(
                                        color: hc
                                            ? const Color(0xFF0F172A)
                                            : Colors.white,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: AacSymbol(
                                        path: item.imagePath,
                                        slug: 'lib_${item.id}',
                                        size: 40,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            item.labelAm,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontFamily: 'Menbere',
                                              fontSize: 14.5,
                                              fontWeight: FontWeight.w700,
                                              color: titleColor,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            item.destinationBadge(
                                                widget.language),
                                            style: TextStyle(
                                              fontFamily: 'Menbere',
                                              fontSize: 11.5,
                                              color: muted,
                                            ),
                                          ),
                                          if (item.ownerId.isNotEmpty) ...[
                                            const SizedBox(height: 1),
                                            Text(
                                              shortUserCode(item.ownerId),
                                              key: Key(
                                                  'library_owner_${item.id}'),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontFamily: 'Menbere',
                                                fontSize: 9,
                                                color: muted,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    FilledButton(
                                      key: Key('library_add_item_${item.id}'),
                                      onPressed: added
                                          ? null
                                          : () => _addToMine(item),
                                      style: FilledButton.styleFrom(
                                        minimumSize: const Size(0, 38),
                                        backgroundColor: hc
                                            ? Colors.white
                                            : const Color(0xFF111827),
                                        foregroundColor:
                                            hc ? Colors.black : Colors.white,
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                      ),
                                      child: Text(
                                        added
                                            ? (isAm ? 'ታክሏል' : 'Added')
                                            : (isAm ? '+ ጨምር' : '+ Add'),
                                        style: const TextStyle(
                                          fontFamily: 'Menbere',
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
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
        ),
      ),
    );
  }
}
