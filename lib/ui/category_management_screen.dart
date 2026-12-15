import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../data/models.dart';
import '../providers.dart';
import '../services/media_store.dart' as media_store;
import 'caregiver_asset_picker.dart';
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

  Future<void> _confirmDeleteCategory(Category cat) async {
    final itemCount = _categoryItemCounts[cat.id] ?? 0;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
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
        builder: (ctx, setDialogState) => AlertDialog(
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
      builder: (ctx) => AlertDialog(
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

    return Scaffold(
      key: const Key('category_management_screen'),
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: surface,
        foregroundColor: textColor,
        title: Text(
          _activeTab == 'categories'
              ? 'Manage Categories'
              : 'Content Organization (Folders)',
          style: const TextStyle(fontFamily: 'Menbere', fontWeight: FontWeight.w700),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(
              key: Key(_activeTab == 'categories'
                  ? 'cat_mgmt_add_btn'
                  : 'folder_mgmt_add_btn'),
              onPressed: _activeTab == 'categories'
                  ? () => _openCategoryDialog()
                  : () => _openFolderDialog(),
              child: Text(
                _activeTab == 'categories' ? '+ Add Category' : '+ Add Folder',
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ChoiceChip(
                  key: const Key('cat_mgmt_tab_categories'),
                  selected: _activeTab == 'categories',
                  label: const Text('Categories'),
                  onSelected: (_) => setState(() => _activeTab = 'categories'),
                ),
                ChoiceChip(
                  key: const Key('cat_mgmt_tab_folders'),
                  selected: _activeTab == 'folders',
                  label: const Text('Folders'),
                  onSelected: (_) => setState(() => _activeTab = 'folders'),
                ),
                if (_activeTab == 'categories') ...[
                  const SizedBox(width: 12),
                  for (final intent in _categoryIntentions)
                    ChoiceChip(
                      key: Key('cat_mgmt_intent_${intent.key}'),
                      selected: _selectedIntention == intent,
                      label: Text(
                        intent.key[0].toUpperCase() + intent.key.substring(1),
                      ),
                      onSelected: (_) {
                        setState(() => _selectedIntention = intent);
                        _reload();
                      },
                    ),
                ],
              ],
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(_error!, style: const TextStyle(color: Colors.red)),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _activeTab == 'categories'
                    ? _buildCategoriesList(surface, textColor, muted)
                    : _buildFoldersList(surface, textColor, muted),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoriesList(Color surface, Color textColor, Color muted) {
    if (_categories.isEmpty) {
      return Center(
        child: Text(
          'No categories configured for ${_selectedIntention.key}.',
          style: TextStyle(fontFamily: 'Menbere', color: muted),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _categories.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final cat = _categories[index];
        final isVisible = _visibleCategoryIds.contains(cat.id);
        final itemCount = _categoryItemCounts[cat.id] ?? 0;
        return Card(
          key: Key('cat_mgmt_row_${cat.slug}'),
          color: surface,
          child: ListTile(
            leading: AacSymbol(
              path: _symbolForCategory(cat),
              slug: cat.slug,
              size: 44,
            ),
            title: Text(
              '${cat.nameAm} (${cat.nameEn})',
              style: TextStyle(
                fontFamily: 'Menbere',
                fontWeight: FontWeight.w700,
                color: textColor,
              ),
            ),
            subtitle: Text(
              '$itemCount items • ${isVisible ? "Visible" : "Hidden"}',
              style: TextStyle(fontFamily: 'Menbere', fontSize: 12, color: muted),
            ),
            trailing: Wrap(
              spacing: 4,
              children: [
                IconButton(
                  tooltip: 'Move up',
                  onPressed: index > 0 ? () => _moveCategory(index, -1) : null,
                  icon: const Icon(Icons.arrow_upward),
                ),
                IconButton(
                  tooltip: 'Move down',
                  onPressed: index < _categories.length - 1
                      ? () => _moveCategory(index, 1)
                      : null,
                  icon: const Icon(Icons.arrow_downward),
                ),
                Switch(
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
                TextButton(
                  key: Key('cat_edit_btn_${cat.slug}'),
                  onPressed: () => _openCategoryDialog(existing: cat),
                  child: const Text('Edit'),
                ),
                TextButton(
                  key: Key('cat_delete_btn_${cat.slug}'),
                  onPressed: () => _confirmDeleteCategory(cat),
                  child: const Text('Remove'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildFoldersList(Color surface, Color textColor, Color muted) {
    if (_folders.isEmpty) {
      return Center(
        child: Text(
          'No folders created yet. Tap "+ Add Folder" to organize items.',
          style: TextStyle(fontFamily: 'Menbere', color: muted),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _folders.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final folder = _folders[index];
        final count = _folderItemCounts[folder.id] ?? 0;
        return Card(
          key: Key('folder_mgmt_row_${folder.id}'),
          color: surface,
          child: ListTile(
            leading: AacSymbol(
              path: folder.iconPath,
              slug: 'folder_${folder.id}',
              size: 44,
            ),
            title: Text(
              folder.nameEn?.isNotEmpty == true
                  ? '${folder.nameAm} (${folder.nameEn})'
                  : folder.nameAm,
              style: TextStyle(
                fontFamily: 'Menbere',
                fontWeight: FontWeight.w700,
                color: textColor,
              ),
            ),
            subtitle: Text(
              '$count items • ${folder.isVisible ? "Visible" : "Hidden"}',
              style: TextStyle(fontFamily: 'Menbere', fontSize: 12, color: muted),
            ),
            trailing: Wrap(
              spacing: 6,
              children: [
                OutlinedButton(
                  key: Key('folder_items_btn_${folder.id}'),
                  onPressed: () => _openFolderItemsDialog(folder),
                  child: const Text('Items'),
                ),
                TextButton(
                  key: Key('folder_edit_btn_${folder.id}'),
                  onPressed: () => _openFolderDialog(existing: folder),
                  child: const Text('Edit'),
                ),
                TextButton(
                  key: Key('folder_delete_btn_${folder.id}'),
                  onPressed: () => _confirmDeleteFolder(folder),
                  child: const Text('Delete'),
                ),
              ],
            ),
          ),
        );
      },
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

  @override
  Widget build(BuildContext context) {
    final existing = widget.existing;
    return AlertDialog(
      key: const Key('category_editor_dialog'),
      title: Text(
        existing == null ? 'Add Category' : 'Edit Category',
        style: const TextStyle(fontFamily: 'Menbere', fontWeight: FontWeight.w700),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const Key('category_name_am_field'),
              controller: _amCtrl,
              decoration: const InputDecoration(
                labelText: 'Amharic Name (Required)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('category_name_en_field'),
              controller: _enCtrl,
              decoration: const InputDecoration(
                labelText: 'English Name (Optional)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                if (_uploadingImage)
                  const SizedBox(
                    width: 44,
                    height: 44,
                    child: Center(
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      ),
                    ),
                  )
                else
                  AacSymbol(
                    path: _chosenImage,
                    slug: existing?.slug ?? 'custom_cat',
                    size: 44,
                  ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _uploadingImage
                        ? 'Uploading image...'
                        : (_chosenImage ?? 'No image'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontFamily: 'Menbere', fontSize: 12),
                  ),
                ),
                OutlinedButton(
                  key: const Key('category_pick_image_btn'),
                  onPressed: _uploadingImage
                      ? null
                      : () async {
                          final picked = await showExistingImagePicker(
                            context,
                            registry: widget.registry,
                            currentPath: _chosenImage,
                            highContrast: widget.highContrast,
                          );
                          if (picked != null && mounted) {
                            setState(() => _chosenImage = picked);
                          }
                        },
                  child: const Text('Choose Image'),
                ),
                const SizedBox(width: 6),
                OutlinedButton(
                  key: const Key('category_upload_image_btn'),
                  onPressed: _uploadingImage
                      ? null
                      : () async {
                          try {
                            final savedPath = await _pickAndSaveCustomImage(
                              onFileSelected: () {
                                if (mounted) {
                                  setState(() => _uploadingImage = true);
                                }
                              },
                            );
                            if (savedPath != null && mounted) {
                              setState(() {
                                _chosenImage = savedPath;
                                _validationError = null;
                              });
                            }
                          } catch (e) {
                            if (mounted) {
                              setState(
                                () =>
                                    _validationError = 'Image upload failed: $e',
                              );
                            }
                          } finally {
                            if (mounted) {
                              setState(() => _uploadingImage = false);
                            }
                          }
                        },
                  child: Text(_uploadingImage ? 'Uploading...' : 'Upload'),
                ),
              ],
            ),
            if (_validationError != null) ...[
              const SizedBox(height: 8),
              Text(
                _validationError!,
                style: const TextStyle(
                  fontFamily: 'Menbere',
                  color: Colors.red,
                  fontSize: 12.5,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('category_save_btn'),
          onPressed: _saving
              ? null
              : () async {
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
                    if (context.mounted) Navigator.of(context).pop(true);
                  } catch (e) {
                    if (!mounted) return;
                    setState(() {
                      _saving = false;
                      _validationError = e.toString();
                    });
                  }
                },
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

  @override
  Widget build(BuildContext context) {
    final existing = widget.existing;
    return AlertDialog(
      key: const Key('folder_editor_dialog'),
      title: Text(
        existing == null ? 'Create Folder' : 'Edit Folder',
        style: const TextStyle(fontFamily: 'Menbere', fontWeight: FontWeight.w700),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const Key('folder_name_am_field'),
              controller: _amCtrl,
              decoration: const InputDecoration(
                labelText: 'Amharic Folder Name (Required)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('folder_name_en_field'),
              controller: _enCtrl,
              decoration: const InputDecoration(
                labelText: 'English Name (Optional)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                if (_uploadingImage)
                  const SizedBox(
                    width: 40,
                    height: 40,
                    child: Center(
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      ),
                    ),
                  )
                else
                  AacSymbol(path: _chosenImage, slug: 'folder', size: 40),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _uploadingImage
                        ? 'Uploading image...'
                        : (_chosenImage ?? 'No image'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontFamily: 'Menbere', fontSize: 12),
                  ),
                ),
                OutlinedButton(
                  onPressed: _uploadingImage
                      ? null
                      : () async {
                          final picked = await showExistingImagePicker(
                            context,
                            registry: widget.registry,
                            currentPath: _chosenImage,
                            highContrast: widget.highContrast,
                          );
                          if (picked != null && mounted) {
                            setState(() => _chosenImage = picked);
                          }
                        },
                  child: const Text('Choose Image'),
                ),
                const SizedBox(width: 6),
                OutlinedButton(
                  key: const Key('folder_upload_image_btn'),
                  onPressed: _uploadingImage
                      ? null
                      : () async {
                          try {
                            final savedPath = await _pickAndSaveCustomImage(
                              onFileSelected: () {
                                if (mounted) {
                                  setState(() => _uploadingImage = true);
                                }
                              },
                            );
                            if (savedPath != null && mounted) {
                              setState(() {
                                _chosenImage = savedPath;
                                _validationError = null;
                              });
                            }
                          } catch (e) {
                            if (mounted) {
                              setState(
                                () =>
                                    _validationError = 'Image upload failed: $e',
                              );
                            }
                          } finally {
                            if (mounted) {
                              setState(() => _uploadingImage = false);
                            }
                          }
                        },
                  child: Text(_uploadingImage ? 'Uploading...' : 'Upload'),
                ),
              ],
            ),
            if (_validationError != null) ...[
              const SizedBox(height: 8),
              Text(
                _validationError!,
                style: const TextStyle(color: Colors.red, fontSize: 12.5),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('folder_save_btn'),
          onPressed: _saving
              ? null
              : () async {
                  final am = _amCtrl.text.trim();
                  if (am.isEmpty) {
                    setState(
                      () => _validationError = 'Amharic folder name is required.',
                    );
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
                        createdAt: existing?.createdAt ??
                            DateTime.now().millisecondsSinceEpoch,
                      ),
                    );
                    if (context.mounted) Navigator.of(context).pop(true);
                  } catch (e) {
                    if (!mounted) return;
                    setState(() {
                      _saving = false;
                      _validationError = e.toString();
                    });
                  }
                },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
