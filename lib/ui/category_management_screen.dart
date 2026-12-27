import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../data/free_tier_limits.dart';
import '../data/models.dart';
import 'pro_subscription_page.dart';
import '../providers.dart';
import '../services/media_store.dart' as media_store;
import 'caregiver_asset_picker.dart';
import 'caregiver_ui.dart';
import 'communicator_responsive.dart';
import 'symbol_widget.dart';

Future<String?> _pickAndSaveCustomImage({
  VoidCallback? onFileSelected,
}) async {
  final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
  if (picked == null) return null;
  onFileSelected?.call();
  final bytes = await picked.readAsBytes();
  return media_store.processAndSaveSquareImageBytes(bytes);
}

/// Caregiver Category CRUD (Request/Question/Preference) and Folder Content
/// Organization screen using existing SQLite structures and bundled assets.
class CategoryManagementScreen extends ConsumerStatefulWidget {
  const CategoryManagementScreen({
    super.key,
    this.initialTab = 'categories',
    this.initialIntention,
  });

  final String initialTab;
  final CommunicationIntention? initialIntention;

  @override
  ConsumerState<CategoryManagementScreen> createState() =>
      _CategoryManagementScreenState();
}

class _CategoryManagementScreenState
    extends ConsumerState<CategoryManagementScreen> {
  static const List<CommunicationIntention> _categoryIntentions =
      <CommunicationIntention>[
    CommunicationIntention.request,
    CommunicationIntention.question,
    CommunicationIntention.preference,
  ];

  late String _activeTab;
  CommunicationIntention _selectedIntention = CommunicationIntention.request;
  bool _loading = true;
  String? _error;

  List<Category> _categories = const <Category>[];
  Set<int> _visibleCategoryIds = const <int>{};
  Map<int, int> _categoryItemCounts = const <int, int>{};

  List<CommunicationFolder> _folders = const <CommunicationFolder>[];
  Map<int, int> _folderItemCounts = const <int, int>{};

  @override
  void initState() {
    super.initState();
    _activeTab = widget.initialTab == 'folders' ? 'folders' : 'categories';
    if (widget.initialIntention != null &&
        _categoryIntentions.contains(widget.initialIntention)) {
      _selectedIntention = widget.initialIntention!;
    }
    _reload();
  }

  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = ref.read(repositoryProvider);
      final allCats =
          await repo.getCategoriesForIntention(_selectedIntention.key, includeHidden: true);
      final visibleCats =
          await repo.getCategoriesForIntention(_selectedIntention.key, includeHidden: false);
      final counts = <int, int>{};
      for (final c in allCats) {
        final keys = await repo.getTileKeysForCategory(c.id);
        counts[c.id] = keys.length;
      }

      final folders = await repo.getFolders(includeHidden: true);
      final fCounts = <int, int>{};
      for (final f in folders) {
        if (f.id != null) {
          final items = await repo.getFolderItems(f.id!);
          fCounts[f.id!] = items.length;
        }
      }

      if (!mounted) return;
      setState(() {
        _categories = allCats;
        _visibleCategoryIds = visibleCats.map((c) => c.id).toSet();
        _categoryItemCounts = counts;
        _folders = folders;
        _folderItemCounts = fCounts;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Failed to load categories/folders: $e';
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

  String _symbolForCategory(Category c) {
    final icon = c.icon?.trim();
    if (icon != null &&
        (icon.startsWith('symbols/') ||
            icon.startsWith('/') ||
            (icon.length >= 3 && icon[1] == ':') ||
            icon.startsWith('data:') ||
            icon.startsWith('blob:'))) {
      return icon;
    }
    return switch (c.slug) {
      'feelings' => 'symbols/happy.png',
      'food' => 'symbols/injera.png',
      'people' => 'symbols/mom.png',
      'animals' => 'symbols/dog.png',
      'objects' => 'symbols/bag.png',
      'places' => 'symbols/house.png',
      'body' => 'symbols/hand.png',
      _ => 'symbols/all_core.png',
    };
  }

  Future<void> _openCategoryDialog({Category? existing}) async {
    final hc = ref.read(settingsProvider).highContrast;
    final registry = ref.read(assetRegistryProvider);
    final repo = ref.read(repositoryProvider);

    if (existing == null && FreeTierLimits.limited) {
      final cats = await repo.categories();
      if (cats.where((c) => c.slug.startsWith('custom_cat')).length >=
          FreeTierLimits.maxCategories) {
        if (mounted) {
          await openProUpgradePage(
            context,
            requestedFeature: 'Unlimited categories',
          );
        }
        return;
      }
    }
    if (!mounted) return;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => _CategoryEditorDialog(
        existing: existing,
        initialImage: existing != null
            ? _symbolForCategory(existing)
            : 'symbols/all_core.png',
        defaultSortOrder: _categories.length,
        intentionKey: _selectedIntention.key,
        highContrast: hc,
        registry: registry,
        repository: repo,
      ),
    );

    if (saved == true) {
      _bumpDataVersion();
      await _reload();
      _showSnack(existing == null ? 'Category added.' : 'Category updated.');
    }
  }

  Future<void> _addExistingCategory() async {
    final repo = ref.read(repositoryProvider);
    final all = await repo.categories();
    final have = _categories.map((c) => c.id).toSet();
    final candidates =
        all.where((c) => !have.contains(c.id)).toList(growable: false);
    if (!mounted) return;
    if (candidates.isEmpty) {
      _showSnack('Every category is already in ${_selectedIntention.key}.');
      return;
    }
    final picked = await showDialog<Category>(
      context: context,
      builder: (ctx) => cgAlertDialog(
        key: const Key('add_existing_category_dialog'),
        title: Text(
          'Add to ${_selectedIntention.key[0].toUpperCase()}${_selectedIntention.key.substring(1)}',
          style: const TextStyle(fontFamily: 'Menbere', fontWeight: FontWeight.w800),
        ),
        content: SizedBox(
          width: 420,
          height: 360,
          child: ListView.separated(
            itemCount: candidates.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (_, i) {
              final c = candidates[i];
              return Material(
                color: Theme.of(ctx).colorScheme.primary.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  key: Key('add_existing_cat_${c.slug}'),
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => Navigator.of(ctx).pop(c),
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Row(
                      children: [
                        AacSymbol(path: _symbolForCategory(c), slug: c.slug, size: 40),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            '${c.nameAm} (${c.nameEn})',
                            style: const TextStyle(
                                fontFamily: 'Menbere', fontWeight: FontWeight.w700),
                          ),
                        ),
                        const Icon(Icons.add_circle_outline),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
    if (picked == null) return;
    await repo.setIntentionCategoryVisible(_selectedIntention.key, picked.id, true);
    await repo.updateIntentionCategoryOrder(
      _selectedIntention.key,
      [..._categories.map((c) => c.id), picked.id],
    );
    _bumpDataVersion();
    await _reload();
    _showSnack('"${picked.nameAm}" added to ${_selectedIntention.key}.');
  }

  Future<void> _confirmDeleteCategory(Category cat) async {
    final itemCount = _categoryItemCounts[cat.id] ?? 0;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => cgAlertDialog(
        title: const Text('Remove Category?'),
        content: Text(
          'Remove "${cat.nameAm}" from ${_selectedIntention.key}? '
          'All $itemCount reusable communication items and their physical assets will be preserved.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('confirm_remove_category_btn'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref
          .read(repositoryProvider)
          .removeCategoryFromIntention(_selectedIntention.key, cat.id);
      _bumpDataVersion();
      await _reload();
      _showSnack('Category removed from ${_selectedIntention.key}.');
    } catch (e) {
      _showSnack('Failed to remove category: $e');
    }
  }

  Future<void> _moveCategory(int index, int delta) async {
    final target = index + delta;
    if (target < 0 || target >= _categories.length) return;
    final list = List<Category>.from(_categories);
    final moved = list.removeAt(index);
    list.insert(target, moved);
    await ref.read(repositoryProvider).updateIntentionCategoryOrder(
          _selectedIntention.key,
          list.map((c) => c.id).toList(),
        );
    _bumpDataVersion();
    await _reload();
  }

  Future<void> _openFolderDialog({CommunicationFolder? existing}) async {
    final hc = ref.read(settingsProvider).highContrast;
    final registry = ref.read(assetRegistryProvider);
    final repo = ref.read(repositoryProvider);

    if (existing == null &&
        FreeTierLimits.limited &&
        _folders.length >= FreeTierLimits.maxFolders) {
      await openProUpgradePage(
        context,
        requestedFeature: 'Unlimited folders',
      );
      return;
    }

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => _FolderEditorDialog(
        existing: existing,
        initialImage: existing?.iconPath ?? 'symbols/all_core.png',
        defaultSortOrder: _folders.length,
        highContrast: hc,
        registry: registry,
        repository: repo,
      ),
    );

    if (saved == true) {
      _bumpDataVersion();
      await _reload();
      _showSnack(existing == null ? 'Folder created.' : 'Folder updated.');
    }
  }

  Future<void> _openFolderItemsDialog(CommunicationFolder folder) async {
    if (folder.id == null) return;
    final repo = ref.read(repositoryProvider);
    final tileRepo = ref.read(tileRepositoryProvider);
    final allTiles = (await tileRepo.getSearchableTiles(includeHidden: true))
        .where((t) => !t.tileKey.startsWith('phrase_'))
        .toList(growable: false);
    final existing = await repo.getFolderItems(folder.id!);
    final selectedKeys = existing.map((e) => e.tileKey).toSet();
    if (!mounted) return;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => cgAlertDialog(
          title: Text('Items in "${folder.nameAm}"'),
          content: SizedBox(
            width: 480,
            height: 380,
            child: ListView.builder(
              itemCount: allTiles.length,
              itemBuilder: (_, idx) {
                final tile = allTiles[idx];
                final checked = selectedKeys.contains(tile.tileKey);
                return CheckboxListTile(
                  value: checked,
                  title: Text(tile.labelAm ?? tile.slug),
                  subtitle: tile.labelEn != null ? Text(tile.labelEn!) : null,
                  onChanged: (val) async {
                    if (val == true) {
                      await repo.addTileToFolder(folder.id!, tile.tileKey);
                      selectedKeys.add(tile.tileKey);
                    } else {
                      await repo.removeTileFromFolder(folder.id!, tile.tileKey);
                      selectedKeys.remove(tile.tileKey);
                    }
                    setDialogState(() {});
                  },
                );
              },
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Done'),
            ),
          ],
        ),
      ),
    );
    _bumpDataVersion();
    await _reload();
  }

  Future<void> _confirmDeleteFolder(CommunicationFolder folder) async {
    if (folder.id == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => cgAlertDialog(
        title: const Text('Delete Folder?'),
        content: Text(
          'Delete folder "${folder.nameAm}"? Reusable communication items and physical assets will not be deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('confirm_delete_folder_btn'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(repositoryProvider).deleteFolder(folder.id!);
    _bumpDataVersion();
    await _reload();
    _showSnack('Folder deleted.');
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final hc = settings.highContrast;
    final bg = CommunicatorPalette.scaffoldBackground(highContrast: hc);
    final surface = CommunicatorPalette.surfaceBackground(highContrast: hc);
    final textColor = CommunicatorPalette.primaryText(highContrast: hc);
    final muted = CommunicatorPalette.mutedText(highContrast: hc);
    final isCategories = _activeTab == 'categories';

    return Scaffold(
      key: const Key('category_management_screen'),
      backgroundColor: bg,
      appBar: cgAppBar(
        title: 'Categories & Folders',
        textColor: textColor,
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: Key(isCategories ? 'cat_mgmt_add_btn' : 'folder_mgmt_add_btn'),
        onPressed: isCategories ? () => _openCategoryDialog() : () => _openFolderDialog(),
        icon: const Icon(Icons.add_rounded),
        label: Text(isCategories ? 'Add Category' : 'Add Folder'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    cgChipBar(
                      surface: surface,
                      children: [
                        ChoiceChip(
                          key: const Key('cat_mgmt_tab_categories'),
                          selected: isCategories,
                          showCheckmark: false,
                          avatar: const Icon(Icons.category_outlined, size: 18),
                          shape: cgChipShape,
                          label: const Text('Categories'),
                          onSelected: (_) => setState(() => _activeTab = 'categories'),
                        ),
                        ChoiceChip(
                          key: const Key('cat_mgmt_tab_folders'),
                          selected: !isCategories,
                          showCheckmark: false,
                          avatar: const Icon(Icons.folder_open_outlined, size: 18),
                          shape: cgChipShape,
                          label: const Text('Folders'),
                          onSelected: (_) => setState(() => _activeTab = 'folders'),
                        ),
                      ],
                    ),
                    if (isCategories) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: surface,
                          borderRadius: BorderRadius.circular(18),
                          border: hc ? Border.all(color: textColor) : null,
                        ),
                        child: Row(
                          children: [
                            for (final intent in _categoryIntentions)
                              Expanded(
                                child: InkWell(
                                  key: Key('cat_mgmt_intent_${intent.key}'),
                                  borderRadius: BorderRadius.circular(14),
                                  onTap: () {
                                    setState(() => _selectedIntention = intent);
                                    _reload();
                                  },
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 160),
                                    padding: const EdgeInsets.symmetric(vertical: 12),
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: _selectedIntention == intent
                                          ? Theme.of(context).colorScheme.primary
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Text(
                                      intent.key[0].toUpperCase() +
                                          intent.key.substring(1),
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: _selectedIntention == intent
                                            ? Colors.white
                                            : textColor,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          key: const Key('cat_mgmt_add_existing_btn'),
                          onPressed: _addExistingCategory,
                          icon: const Icon(Icons.library_add_outlined, size: 18),
                          label: const Text('Add existing category'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (_error != null) cgErrorNotice(_error!),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : isCategories
                        ? _buildCategoriesList(surface, textColor, muted, hc)
                        : _buildFoldersList(surface, textColor, muted, hc),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _rowCard({
    required Key key,
    required Color surface,
    required bool hc,
    required Widget leading,
    required String title,
    required Color textColor,
    required List<Widget> pills,
    Widget? trailing,
    required List<Widget> actions,
  }) {
    return Container(
      key: key,
      padding: const EdgeInsets.fromLTRB(14, 14, 10, 8),
      decoration: cgCardDecoration(surface: surface, hc: hc),
      child: Column(
        children: [
          Row(
            children: [
              leading,
              const SizedBox(width: 14),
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
                    const SizedBox(height: 6),
                    Wrap(spacing: 6, runSpacing: 4, children: pills),
                  ],
                ),
              ),
              if (trailing != null) trailing,
            ],
          ),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerRight,
            child: Wrap(spacing: 2, children: actions),
          ),
        ],
      ),
    );
  }

  Widget _symbolTile(String? path, String slug) => Container(
        width: 56,
        height: 56,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(18),
        ),
        child: AacSymbol(path: path, slug: slug, size: 42),
      );

  Widget _buildCategoriesList(
      Color surface, Color textColor, Color muted, bool hc) {
    if (_categories.isEmpty) {
      return cgEmptyState(
        icon: Icons.category_outlined,
        message: 'No categories configured for ${_selectedIntention.key}.',
        color: muted,
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      itemCount: _categories.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final cat = _categories[index];
        final isVisible = _visibleCategoryIds.contains(cat.id);
        final itemCount = _categoryItemCounts[cat.id] ?? 0;
        return _rowCard(
          key: Key('cat_mgmt_row_${cat.slug}'),
          surface: surface,
          hc: hc,
          textColor: textColor,
          leading: _symbolTile(_symbolForCategory(cat), cat.slug),
          title: '${cat.nameAm} (${cat.nameEn})',
          pills: [
            cgPill('$itemCount items', const Color(0xFF1565C0),
                icon: Icons.layers_outlined),
            cgPill(isVisible ? 'Visible' : 'Hidden',
                isVisible ? const Color(0xFF2E7D32) : const Color(0xFF78909C),
                icon: isVisible
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined),
          ],
          trailing: Switch(
            key: Key('cat_visible_switch_${cat.slug}'),
            value: isVisible,
            onChanged: (val) async {
              await ref.read(repositoryProvider).setIntentionCategoryVisible(
                    _selectedIntention.key,
                    cat.id,
                    val,
                  );
              _bumpDataVersion();
              await _reload();
            },
          ),
          actions: [
            IconButton(
              tooltip: 'Move up',
              onPressed: index > 0 ? () => _moveCategory(index, -1) : null,
              icon: const Icon(Icons.arrow_upward_rounded),
            ),
            IconButton(
              tooltip: 'Move down',
              onPressed: index < _categories.length - 1
                  ? () => _moveCategory(index, 1)
                  : null,
              icon: const Icon(Icons.arrow_downward_rounded),
            ),
            IconButton(
              key: Key('cat_edit_btn_${cat.slug}'),
              tooltip: 'Edit',
              onPressed: () => _openCategoryDialog(existing: cat),
              icon: const Icon(Icons.edit_outlined),
            ),
            IconButton(
              key: Key('cat_delete_btn_${cat.slug}'),
              tooltip: 'Remove',
              color: Colors.red.shade700,
              onPressed: () => _confirmDeleteCategory(cat),
              icon: const Icon(Icons.delete_outline_rounded),
            ),
          ],
        );
      },
    );
  }

  Widget _buildFoldersList(Color surface, Color textColor, Color muted, bool hc) {
    if (_folders.isEmpty) {
      return cgEmptyState(
        icon: Icons.folder_open_outlined,
        message: 'No folders created yet.\nTap "Add Folder" to organize items.',
        color: muted,
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      itemCount: _folders.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final folder = _folders[index];
        final count = _folderItemCounts[folder.id] ?? 0;
        return _rowCard(
          key: Key('folder_mgmt_row_${folder.id}'),
          surface: surface,
          hc: hc,
          textColor: textColor,
          leading: _symbolTile(folder.iconPath, 'folder_${folder.id}'),
          title: folder.nameEn?.isNotEmpty == true
              ? '${folder.nameAm} (${folder.nameEn})'
              : folder.nameAm,
          pills: [
            cgPill('$count items', const Color(0xFF1565C0),
                icon: Icons.layers_outlined),
            cgPill(folder.isVisible ? 'Visible' : 'Hidden',
                folder.isVisible ? const Color(0xFF2E7D32) : const Color(0xFF78909C),
                icon: folder.isVisible
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined),
          ],
          actions: [
            OutlinedButton.icon(
              key: Key('folder_items_btn_${folder.id}'),
              onPressed: () => _openFolderItemsDialog(folder),
              icon: const Icon(Icons.playlist_add_check_rounded, size: 18),
              label: const Text('Items'),
              style: OutlinedButton.styleFrom(
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
            ),
            IconButton(
              key: Key('folder_edit_btn_${folder.id}'),
              tooltip: 'Edit',
              onPressed: () => _openFolderDialog(existing: folder),
              icon: const Icon(Icons.edit_outlined),
            ),
            IconButton(
              key: Key('folder_delete_btn_${folder.id}'),
              tooltip: 'Delete',
              color: Colors.red.shade700,
              onPressed: () => _confirmDeleteFolder(folder),
              icon: const Icon(Icons.delete_outline_rounded),
            ),
          ],
        );
      },
    );
  }
}

/// Picture chooser used by the category and folder dialogs: big preview tile,
/// file name, and two full-width buttons (existing / upload).
class _DialogImageChooser extends StatelessWidget {
  const _DialogImageChooser({
    required this.path,
    required this.slug,
    required this.uploading,
    required this.pickKey,
    required this.uploadKey,
    required this.onPick,
    required this.onUpload,
  });

  final String? path;
  final String slug;
  final bool uploading;
  final Key pickKey;
  final Key uploadKey;
  final VoidCallback? onPick;
  final VoidCallback? onUpload;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Container(
          width: 96,
          height: 96,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: scheme.primary.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: scheme.primary.withValues(alpha: 0.18)),
          ),
          child: uploading
              ? const CircularProgressIndicator(strokeWidth: 3)
              : AacSymbol(path: path, slug: slug, size: 72),
        ),
        const SizedBox(height: 8),
        Text(
          uploading ? 'Uploading image...' : (path ?? 'No image'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontFamily: 'Menbere', fontSize: 12),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                key: pickKey,
                onPressed: onPick,
                icon: const Icon(Icons.collections_outlined, size: 18),
                label: const Text('Choose'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 46),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.tonalIcon(
                key: uploadKey,
                onPressed: onUpload,
                icon: const Icon(Icons.upload_rounded, size: 18),
                label: Text(uploading ? 'Uploading...' : 'Upload'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 46),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _CategoryEditorDialog extends StatefulWidget {
  const _CategoryEditorDialog({
    required this.existing,
    required this.initialImage,
    required this.defaultSortOrder,
    required this.intentionKey,
    required this.highContrast,
    required this.registry,
    required this.repository,
  });

  final Category? existing;
  final String? initialImage;
  final int defaultSortOrder;
  final String intentionKey;
  final bool highContrast;
  final dynamic registry;
  final dynamic repository;

  @override
  State<_CategoryEditorDialog> createState() => _CategoryEditorDialogState();
}

class _CategoryEditorDialogState extends State<_CategoryEditorDialog> {
  late final TextEditingController _amCtrl;
  late final TextEditingController _enCtrl;
  String? _chosenImage;
  String? _validationError;
  bool _saving = false;
  bool _uploadingImage = false;

  @override
  void initState() {
    super.initState();
    _amCtrl = TextEditingController(text: widget.existing?.nameAm ?? '');
    _enCtrl = TextEditingController(text: widget.existing?.nameEn ?? '');
    _chosenImage = widget.initialImage;
  }

  @override
  void dispose() {
    _amCtrl.dispose();
    _enCtrl.dispose();
    super.dispose();
  }

  Future<void> _chooseExisting() async {
    final picked = await showExistingImagePicker(
      context,
      registry: widget.registry,
      currentPath: _chosenImage,
      highContrast: widget.highContrast,
    );
    if (picked != null && mounted) setState(() => _chosenImage = picked);
  }

  Future<void> _upload() async {
    try {
      final savedPath = await _pickAndSaveCustomImage(
        onFileSelected: () {
          if (mounted) setState(() => _uploadingImage = true);
        },
      );
      if (savedPath != null && mounted) {
        setState(() {
          _chosenImage = savedPath;
          _validationError = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _validationError = 'Image upload failed: $e');
    } finally {
      if (mounted) setState(() => _uploadingImage = false);
    }
  }

  Future<void> _save() async {
    final existing = widget.existing;
    final am = _amCtrl.text.trim();
    if (am.isEmpty) {
      setState(() => _validationError = 'Amharic name is required.');
      return;
    }
    setState(() {
      _saving = true;
      _validationError = null;
    });
    try {
      await widget.repository.saveCategory(
        Category(
          id: existing?.id ?? 0,
          slug: existing?.slug ?? '',
          nameAm: am,
          nameEn: _enCtrl.text.trim(),
          nameOm: existing?.nameOm,
          nameTi: existing?.nameTi,
          color: existing?.color ?? CommunicatorPalette.neutralColor,
          sortOrder: existing?.sortOrder ?? widget.defaultSortOrder,
          icon: _chosenImage,
        ),
        intention: widget.intentionKey,
      );
      if (mounted) Navigator.of(context).pop(true);
    } on FreeTierLimitException catch (e) {
      if (!mounted) return;
      final nav = Navigator.of(context);
      nav.pop(false);
      await nav.push<void>(
        MaterialPageRoute<void>(
          builder: (_) =>
              ProSubscriptionPage(requestedFeature: 'Unlimited ${e.what}s'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _validationError = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final existing = widget.existing;
    final hc = widget.highContrast;
    return cgAlertDialog(
      key: const Key('category_editor_dialog'),
      title: Text(
        existing == null ? 'Add Category' : 'Edit Category',
        style: const TextStyle(fontFamily: 'Menbere', fontWeight: FontWeight.w800),
      ),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 4),
              _DialogImageChooser(
                path: _chosenImage,
                slug: existing?.slug ?? 'custom_cat',
                uploading: _uploadingImage,
                pickKey: const Key('category_pick_image_btn'),
                uploadKey: const Key('category_upload_image_btn'),
                onPick: _uploadingImage ? null : _chooseExisting,
                onUpload: _uploadingImage ? null : _upload,
              ),
              const SizedBox(height: 16),
              TextField(
                key: const Key('category_name_am_field'),
                controller: _amCtrl,
                decoration: cgInput(
                  label: 'Amharic name *',
                  icon: Icons.text_fields,
                  hc: hc,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('category_name_en_field'),
                controller: _enCtrl,
                decoration: cgInput(
                  label: 'English name',
                  icon: Icons.language,
                  hc: hc,
                ),
              ),
              if (_validationError != null) ...[
                const SizedBox(height: 10),
                Text(
                  _validationError!,
                  style: const TextStyle(
                    fontFamily: 'Menbere',
                    color: Colors.red,
                    fontWeight: FontWeight.w600,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('category_save_btn'),
          onPressed: _saving ? null : _save,
          style: FilledButton.styleFrom(
            minimumSize: const Size(96, 46),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _FolderEditorDialog extends StatefulWidget {
  const _FolderEditorDialog({
    required this.existing,
    required this.initialImage,
    required this.defaultSortOrder,
    required this.highContrast,
    required this.registry,
    required this.repository,
  });

  final CommunicationFolder? existing;
  final String? initialImage;
  final int defaultSortOrder;
  final bool highContrast;
  final dynamic registry;
  final dynamic repository;

  @override
  State<_FolderEditorDialog> createState() => _FolderEditorDialogState();
}

class _FolderEditorDialogState extends State<_FolderEditorDialog> {
  late final TextEditingController _amCtrl;
  late final TextEditingController _enCtrl;
  String? _chosenImage;
  String? _validationError;
  bool _saving = false;
  bool _uploadingImage = false;

  @override
  void initState() {
    super.initState();
    _amCtrl = TextEditingController(text: widget.existing?.nameAm ?? '');
    _enCtrl = TextEditingController(text: widget.existing?.nameEn ?? '');
    _chosenImage = widget.initialImage;
  }

  @override
  void dispose() {
    _amCtrl.dispose();
    _enCtrl.dispose();
    super.dispose();
  }

  Future<void> _chooseExisting() async {
    final picked = await showExistingImagePicker(
      context,
      registry: widget.registry,
      currentPath: _chosenImage,
      highContrast: widget.highContrast,
    );
    if (picked != null && mounted) setState(() => _chosenImage = picked);
  }

  Future<void> _upload() async {
    try {
      final savedPath = await _pickAndSaveCustomImage(
        onFileSelected: () {
          if (mounted) setState(() => _uploadingImage = true);
        },
      );
      if (savedPath != null && mounted) {
        setState(() {
          _chosenImage = savedPath;
          _validationError = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _validationError = 'Image upload failed: $e');
    } finally {
      if (mounted) setState(() => _uploadingImage = false);
    }
  }

  Future<void> _save() async {
    final existing = widget.existing;
    final am = _amCtrl.text.trim();
    if (am.isEmpty) {
      setState(() => _validationError = 'Amharic folder name is required.');
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.repository.saveFolder(
        CommunicationFolder(
          id: existing?.id,
          nameAm: am,
          nameEn: _enCtrl.text.trim(),
          iconPath: _chosenImage,
          sortOrder: existing?.sortOrder ?? widget.defaultSortOrder,
          isVisible: existing?.isVisible ?? true,
          createdAt:
              existing?.createdAt ?? DateTime.now().millisecondsSinceEpoch,
        ),
      );
      if (mounted) Navigator.of(context).pop(true);
    } on FreeTierLimitException catch (e) {
      if (!mounted) return;
      final nav = Navigator.of(context);
      nav.pop(false);
      await nav.push<void>(
        MaterialPageRoute<void>(
          builder: (_) =>
              ProSubscriptionPage(requestedFeature: 'Unlimited ${e.what}s'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _validationError = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final existing = widget.existing;
    final hc = widget.highContrast;
    return cgAlertDialog(
      key: const Key('folder_editor_dialog'),
      title: Text(
        existing == null ? 'Create Folder' : 'Edit Folder',
        style: const TextStyle(fontFamily: 'Menbere', fontWeight: FontWeight.w800),
      ),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 4),
              _DialogImageChooser(
                path: _chosenImage,
                slug: 'folder',
                uploading: _uploadingImage,
                pickKey: const Key('folder_pick_image_btn'),
                uploadKey: const Key('folder_upload_image_btn'),
                onPick: _uploadingImage ? null : _chooseExisting,
                onUpload: _uploadingImage ? null : _upload,
              ),
              const SizedBox(height: 16),
              TextField(
                key: const Key('folder_name_am_field'),
                controller: _amCtrl,
                decoration: cgInput(
                  label: 'Amharic folder name *',
                  icon: Icons.folder_outlined,
                  hc: hc,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('folder_name_en_field'),
                controller: _enCtrl,
                decoration: cgInput(
                  label: 'English name',
                  icon: Icons.language,
                  hc: hc,
                ),
              ),
              if (_validationError != null) ...[
                const SizedBox(height: 10),
                Text(
                  _validationError!,
                  style: const TextStyle(
                    color: Colors.red,
                    fontWeight: FontWeight.w600,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('folder_save_btn'),
          onPressed: _saving ? null : _save,
          style: FilledButton.styleFrom(
            minimumSize: const Size(96, 46),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
