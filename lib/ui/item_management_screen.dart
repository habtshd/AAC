import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../data/free_tier_limits.dart';
import '../data/models.dart';
import 'pro_subscription_page.dart';
import '../data/tile_repository.dart';
import '../providers.dart';
import '../services/media_store.dart' as media_store;
import 'caregiver_asset_picker.dart';
import 'caregiver_ui.dart';
import 'communicator_responsive.dart';
import 'symbol_widget.dart';

/// Caregiver Communication-Item CRUD & Amharic Text / Context-Expression Editor.
/// Uses existing bundled images/audio and preserves physical assets on delete.
class ItemManagementScreen extends ConsumerStatefulWidget {
  const ItemManagementScreen({
    super.key,
    this.initialFocus,
  });

  /// Optional focus hint from Caregiver Dashboard: `'image'`, `'audio'`,
  /// or `'amharic_text'`.
  final String? initialFocus;

  @override
  ConsumerState<ItemManagementScreen> createState() =>
      _ItemManagementScreenState();
}

class _ItemManagementScreenState extends ConsumerState<ItemManagementScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  bool _loading = true;
  String? _error;
  String _query = '';
  List<CommunicationTile> _tiles = const <CommunicationTile>[];
  List<Category> _allCategories = const <Category>[];

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final tileRepo = ref.read(tileRepositoryProvider);
      final repo = ref.read(repositoryProvider);
      final all = (await tileRepo.getSearchableTiles(includeHidden: true))
          .where((t) => !t.tileKey.startsWith('phrase_'))
          .toList(growable: false);
      final cats = await repo.categories();
      if (!mounted) return;
      setState(() {
        _tiles = all;
        _allCategories = cats;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Failed to load communication items: $e';
        _loading = false;
      });
    }
  }

  void _bumpDataVersion() {
    ref.read(tileDataVersionProvider.notifier).state++;
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _openEditor({CommunicationTile? existing}) async {
    final repo = ref.read(repositoryProvider);
    if (existing == null && FreeTierLimits.limited) {
      final items = await repo.allItems();
      if (items.where((i) => i.isCustom).length >=
          FreeTierLimits.maxCustomTiles) {
        if (mounted) {
          await openProUpgradePage(
            context,
            requestedFeature: 'Unlimited words and photos',
          );
        }
        return;
      }
    }
    final initialCatIds = existing != null
        ? (await repo.getItemCategoryIds(existing.tileKey)).toSet()
        : <int>{
            if (_allCategories.isNotEmpty) _allCategories.first.id,
          };
    final existingExprs = existing != null
        ? await repo.getContextExpressions(existing.tileKey)
        : const <ContextExpression>[];

    if (!mounted) return;
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => _ItemEditorPage(
          existingTile: existing,
          allCategories: _allCategories,
          initialCategoryIds: initialCatIds,
          existingExpressions: existingExprs,
          initialFocus: widget.initialFocus,
        ),
      ),
    );
    if (changed == true) {
      _bumpDataVersion();
      await _reload();
    }
  }

  Future<void> _confirmDelete(CommunicationTile tile) async {
    final repo = ref.read(repositoryProvider);
    final catIds = await repo.getItemCategoryIds(tile.tileKey);
    if (!mounted) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => cgAlertDialog(
        title: Text(tile.isCustom ? 'Delete Custom Item?' : 'Hide Built-in Item?'),
        content: Text(
          tile.isCustom
              ? 'Delete "${tile.labelAm ?? tile.slug}" from ${catIds.length} category association(s)? '
                  'Physical image and audio assets will be preserved.'
              : 'Hide built-in item "${tile.labelAm ?? tile.slug}" from Child Mode? '
                  'Seeded content and physical assets remain untouched.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('confirm_delete_item_btn'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(tile.isCustom ? 'Delete' : 'Hide'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      if (tile.isCustom && tile.customId != null) {
        await repo.deleteCustomWord(tile.customId!, deleteMediaFiles: false);
        _showSnack('Custom item deleted (physical assets preserved).');
      } else {
        await ref.read(tileRepositoryProvider).setTileHidden(
              tile.tileKey,
              true,
              categorySlug: tile.communicatorCategory,
            );
        _showSnack('Built-in item hidden.');
      }
      _bumpDataVersion();
      await _reload();
    } catch (e) {
      _showSnack('Failed to update item: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final hc = settings.highContrast;
    final bg = CommunicatorPalette.scaffoldBackground(highContrast: hc);
    final surface = CommunicatorPalette.surfaceBackground(highContrast: hc);
    final textColor = CommunicatorPalette.primaryText(highContrast: hc);
    final muted = CommunicatorPalette.mutedText(highContrast: hc);
    final scheme = Theme.of(context).colorScheme;

    final filtered = _query.isEmpty
        ? _tiles
        : _tiles.where((t) {
            final q = _query;
            return (t.labelAm?.toLowerCase().contains(q) ?? false) ||
                (t.labelEn?.toLowerCase().contains(q) ?? false) ||
                t.slug.toLowerCase().contains(q);
          }).toList(growable: false);

    final (title, subtitle, focusIcon) = switch (widget.initialFocus) {
      'image' => (
          'Manage Images',
          'Tap Edit on an item to change its picture',
          Icons.image_outlined
        ),
      'audio' => (
          'Manage Audio',
          'Tap Edit on an item to change its sound',
          Icons.graphic_eq_rounded
        ),
      'amharic_text' => (
          'Edit Amharic Text',
          'Tap Edit on an item to change its words',
          Icons.translate_rounded
        ),
      _ => (
          'Words & Items',
          'Tap Edit to change a word, its picture, sound or Amharic text',
          Icons.dashboard_customize_outlined
        ),
    };

    return Scaffold(
      key: const Key('item_management_screen'),
      backgroundColor: bg,
      appBar: cgAppBar(title: title, textColor: textColor),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('item_mgmt_add_btn'),
        onPressed: () => _openEditor(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add Item'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                child: Row(
                  children: [
                    cgBadge(color: scheme.primary, icon: focusIcon, size: 40, radius: 14),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        subtitle,
                        style: TextStyle(fontFamily: 'Menbere', color: muted),
                      ),
                    ),
                    cgPill('${filtered.length} items', scheme.primary),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: TextField(
                  key: const Key('item_mgmt_search_field'),
                  controller: _searchCtrl,
                  style: TextStyle(fontFamily: 'Menbere', color: textColor),
                  decoration: cgInput(
                    hint: 'Search Amharic, English, or slug...',
                    hintColor: muted,
                    icon: Icons.search,
                    hc: hc,
                  ).copyWith(fillColor: surface),
                  onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
                ),
              ),
              if (_error != null) cgErrorNotice(_error!),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : filtered.isEmpty
                        ? cgEmptyState(
                            icon: Icons.search_off_rounded,
                            message: 'No matching communication items.',
                            color: muted,
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                            itemCount: filtered.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              final tile = filtered[index];
                              final audioAm = tile.audioFor('am');
                              return Container(
                                key: Key('item_mgmt_row_${tile.tileKey}'),
                                padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
                                decoration:
                                    cgCardDecoration(surface: surface, hc: hc),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 56,
                                      height: 56,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: scheme.primary.withValues(alpha: 0.07),
                                        borderRadius: BorderRadius.circular(18),
                                      ),
                                      child: AacSymbol(
                                        path: tile.imagePath,
                                        slug: tile.slug,
                                        size: 42,
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            tile.labelAm ?? tile.displayLabel('am'),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontFamily: 'Menbere',
                                              fontWeight: FontWeight.w800,
                                              fontSize: 16,
                                              color: textColor,
                                            ),
                                          ),
                                          if ((tile.labelEn ?? '').isNotEmpty)
                                            Text(
                                              tile.labelEn!,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontFamily: 'Menbere',
                                                fontSize: 13,
                                                color: muted,
                                              ),
                                            ),
                                          const SizedBox(height: 6),
                                          Wrap(
                                            spacing: 6,
                                            runSpacing: 4,
                                            children: [
                                              cgPill(
                                                audioAm != null ? 'Audio' : 'No audio',
                                                audioAm != null
                                                    ? const Color(0xFF2E7D32)
                                                    : const Color(0xFFE65100),
                                                icon: audioAm != null
                                                    ? Icons.volume_up_outlined
                                                    : Icons.volume_off_outlined,
                                              ),
                                              if (tile.isHidden)
                                                cgPill('Hidden', const Color(0xFF78909C),
                                                    icon: Icons.visibility_off_outlined),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                    IconButton(
                                      key: Key('item_edit_btn_${tile.tileKey}'),
                                      tooltip: 'Edit',
                                      onPressed: () => _openEditor(existing: tile),
                                      icon: const Icon(Icons.edit_outlined),
                                    ),
                                    IconButton(
                                      key: Key('item_delete_btn_${tile.tileKey}'),
                                      tooltip: tile.isCustom ? 'Delete' : 'Hide',
                                      color: Colors.red.shade700,
                                      onPressed: () => _confirmDelete(tile),
                                      icon: Icon(tile.isCustom
                                          ? Icons.delete_outline_rounded
                                          : Icons.visibility_off_outlined),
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

class _ItemEditorPage extends ConsumerStatefulWidget {
  const _ItemEditorPage({
    this.existingTile,
    required this.allCategories,
    required this.initialCategoryIds,
    required this.existingExpressions,
    this.initialFocus,
  });

  final CommunicationTile? existingTile;
  final List<Category> allCategories;
  final Set<int> initialCategoryIds;
  final List<ContextExpression> existingExpressions;
  final String? initialFocus;

  @override
  ConsumerState<_ItemEditorPage> createState() => _ItemEditorPageState();
}

class _ItemEditorPageState extends ConsumerState<_ItemEditorPage> {
  late final TextEditingController _amCtrl;
  late final TextEditingController _enCtrl;
  late final Map<CommunicationIntention, TextEditingController> _ctxCtrls;
  late final Set<int> _selectedCatIds;
  late final String _initialAmText;
  late final String? _initialAudioAmPath;
  late final Map<CommunicationIntention, String> _initialCtxTexts;
  String? _imagePath;
  String? _audioAmPath;
  late bool _isHidden;
  bool _saving = false;
  bool _uploadingImage = false;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    final t = widget.existingTile;
    _initialAmText = (t?.labelAm ?? '').trim();
    _initialAudioAmPath = t?.audioFor('am');
    _amCtrl = TextEditingController(text: t?.labelAm ?? '');
    _enCtrl = TextEditingController(text: t?.labelEn ?? '');
    _imagePath = t?.imagePath;
    _audioAmPath = _initialAudioAmPath;
    _isHidden = t?.isHidden ?? false;
    _selectedCatIds = Set<int>.from(widget.initialCategoryIds);

    final byIntention = <String, ContextExpression>{
      for (final e in widget.existingExpressions) e.intention: e,
    };
    _initialCtxTexts = <CommunicationIntention, String>{
      for (final intent in CommunicationIntention.values)
        intent: (byIntention[intent.key]?.textAm ?? '').trim(),
    };
    _ctxCtrls = <CommunicationIntention, TextEditingController>{
      for (final intent in CommunicationIntention.values)
        intent: TextEditingController(
          text: byIntention[intent.key]?.textAm ?? '',
        ),
    };
  }

  bool get _needsMatchingAudio {
    if (widget.existingTile == null) return false;
    final amChanged = _amCtrl.text.trim() != _initialAmText;
    final ctxChanged = _ctxCtrls.entries.any(
      (e) => e.value.text.trim() != (_initialCtxTexts[e.key] ?? ''),
    );
    final audioUpdated = _audioAmPath != null &&
        _audioAmPath!.trim().isNotEmpty &&
        _audioAmPath != _initialAudioAmPath;
    return (amChanged || ctxChanged) && !audioUpdated;
  }

  @override
  void dispose() {
    _amCtrl.dispose();
    _enCtrl.dispose();
    for (final c in _ctxCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  String _commCategoryForCatId(int catId) {
    final cat = widget.allCategories.where((c) => c.id == catId).firstOrNull;
    return switch (cat?.slug) {
      'feelings' => 'feelings',
      'food' => 'requests_food',
      'people' => 'people',
      'animals' => 'requests_animals',
      'places' => 'places',
      'body' => 'requests_pain',
      'greetings' => 'responses',
      'home' => 'responses',
      _ => 'things',
    };
  }

  Future<void> _pickImageFromDevice() async {
    if (_saving || _uploadingImage) return;
    try {
      final picker = ImagePicker();
      final XFile? selected = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 90,
        maxWidth: 1600,
        maxHeight: 1600,
      );
      if (selected == null || !mounted) return;

      setState(() {
        _uploadingImage = true;
        _validationError = null;
      });
      final bytes = await selected.readAsBytes();
      final savedPath = await media_store.processAndSaveSquareImageBytes(
        bytes,
        maxDimension: 512,
        maxInputBytes: 15 * 1024 * 1024,
      );
      if (!mounted) return;
      setState(() {
        _imagePath = savedPath;
        _validationError = null;
      });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(
          content: Text('Image added and saved on this device.'),
        ));
    } on media_store.CustomMediaException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(
          content: Text('Could not add this image. Please try another picture.'),
        ));
    } finally {
      if (mounted) setState(() => _uploadingImage = false);
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    final amText = _amCtrl.text.trim();
    if (amText.isEmpty) {
      setState(() => _validationError = 'Amharic label is required.');
      return;
    }
    if (_selectedCatIds.isEmpty) {
      setState(() => _validationError = 'Select at least one category.');
      return;
    }
    if (_needsMatchingAudio) {
      setState(
        () => _validationError =
            'You edited an existing sentence. Please add or select matching audio before saving.',
      );
      return;
    }

    setState(() {
      _saving = true;
      _validationError = null;
    });

    try {
      final repo = ref.read(repositoryProvider);
      final tileRepo = ref.read(tileRepositoryProvider);
      final primaryCatId = _selectedCatIds.first;
      final existing = widget.existingTile;

      final input = CustomWordInput(
        labelAm: amText,
        labelEn: _enCtrl.text.trim().isNotEmpty ? _enCtrl.text.trim() : null,
        labelOm: existing?.labelOm,
        labelTi: existing?.labelTi,
        imagePath: _imagePath,
        audioAm: _audioAmPath,
        audioEn: existing?.audioFor('en'),
        audioOm: existing?.audioFor('om'),
        audioTi: existing?.audioFor('ti'),
        communicatorCategory:
            existing?.communicatorCategory ?? _commCategoryForCatId(primaryCatId),
        templateType: existing?.templateType ?? 'request',
        isHidden: _isHidden,
      );

      late final String tileKey;
      if (existing == null) {
        final newId = await repo.saveCustomWord(input);
        tileKey = 'custom:$newId';
      } else if (existing.isCustom && existing.customId != null) {
        await repo.saveCustomWord(input, existingId: existing.customId);
        tileKey = existing.tileKey;
      } else {
        await tileRepo.saveTileOverride(existing.tileKey, input);
        await tileRepo.setTileHidden(
          existing.tileKey,
          _isHidden,
          categorySlug: existing.communicatorCategory,
        );
        tileKey = existing.tileKey;
      }

      await repo.setItemCategories(tileKey, _selectedCatIds.toList());

      for (final entry in _ctxCtrls.entries) {
        final txt = entry.value.text.trim();
        if (txt.isEmpty) {
          await repo.deleteContextExpression(tileKey, entry.key.key);
        } else {
          await repo.saveContextExpression(ContextExpression(
            tileKey: tileKey,
            intention: entry.key.key,
            textAm: txt,
            audioAm: _audioAmPath,
            isCustomOverride: true,
          ));
        }
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Communication item saved.')));
      Navigator.of(context).pop(true);
    } on FreeTierLimitException {
      if (!mounted) return;
      await openProUpgradePage(
        context,
        requestedFeature: 'Unlimited words and photos',
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _validationError = 'Failed to save item: $e';
      });
    }
  }

  Widget _section({
    required Color surface,
    required Color textColor,
    required bool hc,
    required IconData icon,
    required String title,
    String? subtitle,
    required Widget child,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(24),
        border: hc ? Border.all(color: textColor, width: 1.5) : null,
        boxShadow: hc
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, size: 20, color: scheme.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontFamily: 'Menbere',
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        color: textColor,
                      ),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: textColor.withValues(alpha: 0.6),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }

  InputDecoration _fieldDecoration(String label, IconData icon, bool hc) =>
      InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, size: 20),
        filled: true,
        isDense: true,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: hc ? const BorderSide() : BorderSide.none,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final hc = settings.highContrast;
    final bg = CommunicatorPalette.scaffoldBackground(highContrast: hc);
    final surface = CommunicatorPalette.surfaceBackground(highContrast: hc);
    final textColor = CommunicatorPalette.primaryText(highContrast: hc);
    final muted = CommunicatorPalette.mutedText(highContrast: hc);
    final registry = ref.read(assetRegistryProvider);
    final audioService = ref.read(audioServiceProvider);
    final scheme = Theme.of(context).colorScheme;
    final imageLabel = _uploadingImage
        ? 'Uploading image...'
        : (_imagePath == null
            ? 'No image selected'
            : (_imagePath!.startsWith('data:')
                ? 'Custom image saved in app data'
                : _imagePath!.split('/').last));

    return Scaffold(
      key: const Key('item_editor_page'),
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: textColor,
        title: Text(
          widget.existingTile == null ? 'Add Communication Item' : 'Edit Communication Item',
          style: const TextStyle(fontFamily: 'Menbere', fontWeight: FontWeight.w800),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          decoration: BoxDecoration(
            color: surface,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.08),
                blurRadius: 16,
                offset: const Offset(0, -4),
              ),
            ],
          ),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Row(
                children: [
                  TextButton(
                    key: const Key('item_editor_cancel_btn'),
                    onPressed: _saving ? null : () => Navigator.of(context).pop(false),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(96, 52),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16)),
                    ),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SizedBox(
                      height: 52,
                      child: FilledButton.icon(
                        key: const Key('item_editor_save_btn'),
                        onPressed: _saving ? null : _save,
                        style: FilledButton.styleFrom(
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16)),
                          textStyle: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w800),
                        ),
                        icon: _saving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2.5, color: Colors.white),
                              )
                            : const Icon(Icons.check_rounded),
                        label: Text(_saving ? 'Saving...' : 'Save'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_validationError != null)
                  Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.red.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.error_outline, color: Colors.red),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _validationError!,
                            style: const TextStyle(
                                color: Colors.red, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  ),
                // ---------------------------------------------- Text -----
                _section(
                  surface: surface,
                  textColor: textColor,
                  hc: hc,
                  icon: Icons.translate_rounded,
                  title: 'Amharic & Label Text',
                  child: Column(
                    children: [
                      TextField(
                        key: const Key('item_editor_am_field'),
                        controller: _amCtrl,
                        autofocus: widget.initialFocus == 'amharic_text',
                        style: TextStyle(
                            fontFamily: 'Menbere', color: textColor, fontSize: 18),
                        decoration: _fieldDecoration(
                            'Amharic Text (Required)', Icons.text_fields, hc),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        key: const Key('item_editor_en_field'),
                        controller: _enCtrl,
                        style: TextStyle(fontFamily: 'Menbere', color: textColor),
                        decoration: _fieldDecoration(
                            'English Label (Optional)', Icons.language, hc),
                      ),
                    ],
                  ),
                ),
                // --------------------------------------------- Image -----
                _section(
                  surface: surface,
                  textColor: textColor,
                  hc: hc,
                  icon: Icons.image_outlined,
                  title: 'Picture',
                  child: Column(
                    children: [
                      Container(
                        width: 120,
                        height: 120,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: scheme.primary.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(26),
                          border: Border.all(
                              color: scheme.primary.withValues(alpha: 0.18)),
                        ),
                        child: _uploadingImage
                            ? const CircularProgressIndicator(strokeWidth: 3)
                            : AacSymbol(
                                path: _imagePath,
                                slug: widget.existingTile?.slug ?? 'custom',
                                size: 88,
                              ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        imageLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: 'Menbere', color: muted),
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          FilledButton.icon(
                            key: const Key('item_editor_upload_image_btn'),
                            onPressed: (_saving || _uploadingImage)
                                ? null
                                : _pickImageFromDevice,
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 48),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14)),
                            ),
                            icon: _uploadingImage
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Icon(Icons.upload_rounded),
                            label: Text(
                              _uploadingImage ? 'Uploading...' : 'Upload from Device',
                            ),
                          ),
                          OutlinedButton.icon(
                            key: const Key('item_editor_pick_image_btn'),
                            onPressed: (_saving || _uploadingImage)
                                ? null
                                : () async {
                                    final picked = await showExistingImagePicker(
                                      context,
                                      registry: registry,
                                      currentPath: _imagePath,
                                      highContrast: hc,
                                    );
                                    if (picked != null && mounted) {
                                      setState(() => _imagePath = picked);
                                    }
                                  },
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 48),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14)),
                            ),
                            icon: const Icon(Icons.collections_outlined),
                            label: const Text('Select Existing'),
                          ),
                          if (_imagePath != null)
                            IconButton.filledTonal(
                              key: const Key('item_editor_remove_image_btn'),
                              tooltip: 'Remove selected image',
                              onPressed: _saving
                                  ? null
                                  : () => setState(() => _imagePath = null),
                              icon: const Icon(Icons.delete_outline),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                // --------------------------------------------- Audio -----
                _section(
                  surface: surface,
                  textColor: textColor,
                  hc: hc,
                  icon: Icons.graphic_eq_rounded,
                  title: 'Amharic Audio',
                  child: Row(
                    children: [
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 14),
                          decoration: BoxDecoration(
                            color: scheme.primary.withValues(alpha: 0.06),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.audiotrack_outlined,
                                  size: 18, color: muted),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _audioAmPath ?? 'No Amharic audio selected',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontFamily: 'Menbere', color: muted),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton(
                        key: const Key('item_editor_pick_audio_btn'),
                        onPressed: () async {
                          final picked = await showExistingAudioPicker(
                            context,
                            registry: registry,
                            audioService: audioService,
                            language: 'am',
                            currentPath: _audioAmPath,
                            highContrast: hc,
                          );
                          if (picked != null) {
                            setState(() => _audioAmPath = picked);
                          }
                        },
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 48),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14)),
                        ),
                        child: const Text('Choose'),
                      ),
                    ],
                  ),
                ),
                // ----------------------------------------- Categories -----
                _section(
                  surface: surface,
                  textColor: textColor,
                  hc: hc,
                  icon: Icons.category_outlined,
                  title: 'Categories',
                  subtitle: 'Shown in every category you pick (no duplicates)',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final cat in widget.allCategories)
                            FilterChip(
                              key: Key('item_editor_cat_${cat.slug}'),
                              selected: _selectedCatIds.contains(cat.id),
                              showCheckmark: false,
                              avatar: _selectedCatIds.contains(cat.id)
                                  ? const Icon(Icons.check, size: 16)
                                  : null,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(20)),
                              label: Text('${cat.nameAm} (${cat.nameEn})'),
                              onSelected: (sel) {
                                setState(() {
                                  if (sel) {
                                    _selectedCatIds.add(cat.id);
                                  } else {
                                    _selectedCatIds.remove(cat.id);
                                  }
                                });
                              },
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Material(
                        color: scheme.primary.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(16),
                        child: SwitchListTile(
                          key: const Key('item_editor_hidden_switch'),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16)),
                          secondary: Icon(Icons.visibility_off_outlined,
                              color: textColor),
                          title: Text(
                            'Hide from Child Mode',
                            style: TextStyle(
                                fontFamily: 'Menbere',
                                fontWeight: FontWeight.w600,
                                color: textColor),
                          ),
                          value: _isHidden,
                          onChanged: (v) => setState(() => _isHidden = v),
                        ),
                      ),
                    ],
                  ),
                ),
                // ---------------------------------- Context expressions ---
                _section(
                  surface: surface,
                  textColor: textColor,
                  hc: hc,
                  icon: Icons.chat_bubble_outline_rounded,
                  title: 'Contextual Expressions',
                  subtitle: 'Optional Amharic wording for each situation',
                  child: Column(
                    children: [
                      for (final intent in CommunicationIntention.values) ...[
                        TextField(
                          key: Key('item_editor_ctx_${intent.key}'),
                          controller: _ctxCtrls[intent],
                          style: TextStyle(fontFamily: 'Menbere', color: textColor),
                          decoration: _fieldDecoration(
                            '${intent.key[0].toUpperCase()}${intent.key.substring(1)} Expression (Amharic)',
                            Icons.chat_outlined,
                            hc,
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
