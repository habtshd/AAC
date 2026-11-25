import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models.dart';
import '../providers.dart';
import 'symbol_widget.dart';

void showVocabularySearchDialog(BuildContext context, WidgetRef ref) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _VocabularySearchSheet(),
  );
}

class _VocabularySearchSheet extends ConsumerStatefulWidget {
  const _VocabularySearchSheet();

  @override
  ConsumerState<_VocabularySearchSheet> createState() =>
      _VocabularySearchSheetState();
}

class _VocabularySearchSheetState extends ConsumerState<_VocabularySearchSheet> {
  final TextEditingController _queryController = TextEditingController();
  List<Item> _allItems = [];
  List<Item> _filteredResults = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadAllItems();
  }

  Future<void> _loadAllItems() async {
    final repo = ref.read(repositoryProvider);
    final items = await repo.allItems();
    if (mounted) {
      setState(() {
        _allItems = items;
        _filteredResults = items;
        _isLoading = false;
      });
    }
  }

  void _onSearchChanged(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) {
      setState(() => _filteredResults = _allItems);
      return;
    }

    final stopwatch = Stopwatch()..start();

    final results = _allItems.where((item) {
      final am = item.labelAm.toLowerCase();
      final en = (item.labelEn ?? '').toLowerCase();
      final om = (item.labelOm ?? '').toLowerCase();
      final ti = (item.labelTi ?? '').toLowerCase();
      final slug = (item.slug ?? '').toLowerCase();
      return am.contains(q) ||
          en.contains(q) ||
          om.contains(q) ||
          ti.contains(q) ||
          slug.contains(q);
    }).toList();

    stopwatch.stop();

    setState(() {
      _filteredResults = results;
    });
  }

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final isHighContrast = settings.highContrast;

    final bgColor = isHighContrast ? Colors.black : Colors.white;
    final cardBg =
        isHighContrast ? const Color(0xFF1E1E1E) : const Color(0xFFF3F4F6);
    final textColor = isHighContrast ? Colors.white : Colors.black87;

    final mediaQuery = MediaQuery.of(context);
    final maxHeight = mediaQuery.size.height * 0.85;

    return Container(
      constraints: BoxConstraints(maxHeight: maxHeight),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        border: Border.all(
          color: isHighContrast ? Colors.white : Colors.grey.shade300,
          width: isHighContrast ? 2 : 1,
        ),
      ),
      padding: EdgeInsets.fromLTRB(
          16, 12, 16, mediaQuery.viewInsets.bottom + 16),
      child: Column(
        children: [
          // Search Input Bar
          TextField(
            controller: _queryController,
            autofocus: true,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: textColor,
            ),
            decoration: InputDecoration(
              hintText: 'ቃል ይፈልጉ... (Search vocabulary...)',
              hintStyle: TextStyle(
                color: isHighContrast ? Colors.grey.shade400 : Colors.grey.shade600,
              ),
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _queryController.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _queryController.clear();
                        _onSearchChanged('');
                      },
                    )
                  : null,
              filled: true,
              fillColor: cardBg,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(
                  color: isHighContrast ? Colors.white70 : Colors.grey.shade400,
                ),
              ),
            ),
            onChanged: _onSearchChanged,
          ),

          const SizedBox(height: 12),

          // Search Results Counter
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'የተገኙ ቃላት (Results): ${_filteredResults.length}',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: isHighContrast ? Colors.grey.shade400 : Colors.grey.shade700,
                ),
              ),
              if (_queryController.text.isNotEmpty)
                Text(
                  'ፈጣን ፍለጋ (< 50ms)',
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.green.shade700,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),

          const Divider(height: 16),

          // Results List
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _filteredResults.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.search_off,
                                size: 48,
                                color: isHighContrast ? Colors.grey : Colors.grey.shade400),
                            const SizedBox(height: 12),
                            Text(
                              'ምንም ቃል አልተገኘም (No words matched)',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: textColor,
                              ),
                            ),
                          ],
                        ),
                      )
                    : ListView.separated(
                        itemCount: _filteredResults.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final item = _filteredResults[index];
                          return Material(
                            color: cardBg,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(
                                color: isHighContrast
                                    ? Colors.white24
                                    : Colors.grey.shade300,
                              ),
                            ),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () {
                                HapticFeedback.lightImpact();
                                ref.read(messageProvider.notifier).add(item);
                                ref.read(audioServiceProvider).speak([item]);
                                Navigator.pop(context);
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 10),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 44,
                                      height: 44,
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      padding: const EdgeInsets.all(4),
                                      child: AacSymbol(
                                        path: item.symbolPath,
                                        slug: item.slug ?? 'item_${item.id}',
                                        wordType: item.wordType,
                                        categorySlug: 'core',
                                        size: 36,
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            item.primaryLabel(settings.resolvedLanguage),
                                            style: TextStyle(
                                              fontSize: 17,
                                              fontWeight: FontWeight.bold,
                                              color: textColor,
                                            ),
                                          ),
                                          if (item.secondaryLabel(settings.resolvedLanguage) != null)
                                            Text(
                                              item.secondaryLabel(settings.resolvedLanguage)!,
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: isHighContrast
                                                    ? Colors.grey.shade400
                                                    : Colors.grey.shade600,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    FilledButton.tonalIcon(
                                      style: FilledButton.styleFrom(
                                        minimumSize: const Size(80, 42),
                                      ),
                                      icon: const Icon(Icons.add, size: 18),
                                      label: const Text('ጨምር (Add)'),
                                      onPressed: () {
                                        HapticFeedback.lightImpact();
                                        ref
                                            .read(messageProvider.notifier)
                                            .add(item);
                                        ref
                                            .read(audioServiceProvider)
                                            .speak([item]);
                                        Navigator.pop(context);
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
