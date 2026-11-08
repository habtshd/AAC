import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show AssetManifest, HapticFeedback, rootBundle, SystemUiOverlayStyle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models.dart';
import '../data/repository.dart';
import '../providers.dart';
import '../services/audio_service.dart';
import '../services/device_control_service.dart';
import 'dialogs.dart';
import 'message_bar.dart';
import 'symbol_widget.dart';
import 'vocabulary_search_dialog.dart';

/// Offline asset manifest provider to determine which symbols actually exist on disk/assets.
final _availableAssetsProvider = FutureProvider<Set<String>>((ref) async {
  try {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    return manifest.listAssets().toSet();
  } catch (_) {
    return const {};
  }
});

class BoardScreen extends ConsumerStatefulWidget {
  const BoardScreen({super.key});

  @override
  ConsumerState<BoardScreen> createState() => _BoardScreenState();
}

class _BoardScreenState extends ConsumerState<BoardScreen>
    with WidgetsBindingObserver {
  AudioService? _audioService;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _audioService = ref.read(audioServiceProvider);
    _audioService?.visualFeedbackNotifier.addListener(_onVisualFeedback);

    final initialSettings = ref.read(settingsProvider);
    DeviceControlService.applyOrientationPreference(initialSettings.orientationPreference);
    if (initialSettings.keepScreenAwake) {
      DeviceControlService.setKeepScreenAwake(true);
    }
  }

  @override
  void reassemble() {
    super.reassemble();
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    final repo = ref.read(repositoryProvider);
    if (repo is InMemoryRepository) {
      repo.reloadFromSeed().then((_) {
        if (!mounted) return;
        ref.invalidate(categoriesProvider);
        ref.invalidate(subcategoriesProvider);
        ref.invalidate(itemsProvider);
        ref.invalidate(quickAccessItemsProvider);
        ref.invalidate(allItemsProvider);
      });
    }
  }

  void _onVisualFeedback() {
    final msg = _audioService?.visualFeedbackNotifier.value;
    if (msg != null && mounted) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: const Color(0xFF263238),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          content: Row(
            children: [
              const Icon(Icons.volume_off, color: Colors.amber, size: 24),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  msg,
                  style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.3),
                ),
              ),
            ],
          ),
          duration: const Duration(seconds: 4),
          action: SnackBarAction(
            label: 'ቅንብሮች',
            textColor: Colors.amber,
            onPressed: () => showSettingsSheet(context),
          ),
        ),
      );
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      ref.read(editModeProvider.notifier).state = false;
      _audioService?.stop();
      // Temporarily release wake lock while in background
      DeviceControlService.setKeepScreenAwake(false);
    } else if (state == AppLifecycleState.resumed) {
      final settings = ref.read(settingsProvider);
      DeviceControlService.applyOrientationPreference(settings.orientationPreference);
      if (settings.keepScreenAwake) {
        DeviceControlService.setKeepScreenAwake(true);
      }
    } else if (state == AppLifecycleState.detached) {
      // Exiting application: restore device orientation and release wake lock
      DeviceControlService.restoreDeviceOrientation();
      DeviceControlService.setKeepScreenAwake(false);
    }
  }

  @override
  void dispose() {
    _audioService?.visualFeedbackNotifier.removeListener(_onVisualFeedback);
    WidgetsBinding.instance.removeObserver(this);
    DeviceControlService.restoreDeviceOrientation();
    DeviceControlService.setKeepScreenAwake(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<String>(
      settingsProvider.select((s) => s.orientationPreference),
      (previous, next) {
        if (previous != next) {
          DeviceControlService.applyOrientationPreference(next);
        }
      },
    );

    ref.listen<bool>(
      settingsProvider.select((s) => s.keepScreenAwake),
      (previous, next) {
        if (previous != next) {
          DeviceControlService.setKeepScreenAwake(next);
        }
      },
    );

    final categories = ref.watch(categoriesProvider);
    final editMode = ref.watch(editModeProvider);
    final settings = ref.watch(settingsProvider);
    final mediaQuery = MediaQuery.of(context);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: settings.highContrast
          ? SystemUiOverlayStyle.light.copyWith(
              statusBarColor: Colors.transparent,
              systemNavigationBarColor: Colors.black,
            )
          : SystemUiOverlayStyle.dark.copyWith(
              statusBarColor: Colors.transparent,
              systemNavigationBarColor: const Color(0xFFF5F5F5),
            ),
      child: Scaffold(
        body: SafeArea(
          top: true,
          bottom: true,
          child: BoardScope(
            child: Padding(
              padding: EdgeInsets.only(
                top: mediaQuery.padding.top == 0 ? 10.0 : 4.0,
                bottom: mediaQuery.padding.bottom == 0 ? 8.0 : 4.0,
              ),
              child: Column(
                children: [
                  // 1. Top Bar & Message Bar
                  const MessageBar(),

                  // 2. Main Workspace (Sidebar Rail, Tile Grid, Response Panel)
                  Expanded(
                    child: categories.when(
                      data: (cats) => cats.isEmpty
                          ? const Center(child: Text('No vocabulary found'))
                          : _Board(categories: cats),
                      loading: () =>
                          const Center(child: CircularProgressIndicator()),
                      error: (e, _) =>
                          Center(child: Text('Could not load vocabulary: $e')),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        floatingActionButton: editMode
            ? FloatingActionButton.extended(
                onPressed: () {
                  final selectedId = ref.read(selectedCategoryProvider) ??
                      categories.valueOrNull?.firstOrNull?.id;
                  if (selectedId != null) {
                    showItemEditScreen(context, ref, selectedId);
                  }
                },
                icon: const Icon(Icons.add),
                label: const Text('አዲስ ቃል ጨምር (Add word)'),
              )
            : null,
      ),
    );
  }
}

class _Board extends ConsumerWidget {
  const _Board({required this.categories});

  final List<Category> categories;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final homeCat = categories.firstWhere(
      (c) => c.slug == 'home' || c.sortOrder == 0,
      orElse: () => categories.first,
    );

    final selectedId = ref.watch(selectedCategoryProvider) ?? homeCat.id;
    final selected = categories.firstWhere(
      (c) => c.id == selectedId,
      orElse: () => homeCat,
    );

    final isHome = selected.id == homeCat.id;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isLandscape = constraints.maxWidth >= 600;

        if (isLandscape) {
          // Tablet & Landscape layout:
          // Left sidebar rail -> VerticalDivider -> Center Area (Header + Grid) -> Right Response Panel
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Left Sidebar (Category rail, scrollable)
              SizedBox(
                width: 178,
                child: _CategoryRail(
                  categories: categories,
                  homeCategory: homeCat,
                  selectedCategory: selected,
                  isHome: isHome,
                ),
              ),

              const VerticalDivider(width: 1, color: Colors.transparent),

              // 2. Center Area: Category Header + Scrollable tile grid
              Expanded(
                child: _ItemGrid(
                  category: selected,
                  isWide: true,
                  isHome: isHome,
                ),
              ),

              // 3. Right Action Panel (pastel action cards matching mockup)
              const SizedBox(
                width: 124,
                child: _ResponsePanel(isVertical: true),
              ),
            ],
          );
        } else {
          // Phone / Portrait layout
          return Column(
            children: [
              // Top Category Bar
              SizedBox(
                height: 60,
                child: _CategoryRailHorizontal(
                  categories: categories,
                  homeCategory: homeCat,
                  selectedCategory: selected,
                  isHome: isHome,
                ),
              ),

              // Main Area Tile Grid
              Expanded(
                child: _ItemGrid(
                  category: selected,
                  isWide: false,
                  isHome: isHome,
                ),
              ),

              // Bottom Response Panel
              const _ResponsePanel(isVertical: false),
            ],
          );
        }
      },
    );
  }
}

class _CategoryRail extends ConsumerWidget {
  const _CategoryRail({
    required this.categories,
    required this.homeCategory,
    required this.selectedCategory,
    required this.isHome,
  });

  final List<Category> categories;
  final Category homeCategory;
  final Category selectedCategory;
  final bool isHome;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);

    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      itemCount: categories.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) {
        if (i == 0 && !isHome) {
          // Grey/White ተመለስ (Back) button at the top inside any category replacing Home
          return _BackButton(
            isHighContrast: settings.highContrast,
            onTap: () {
              HapticFeedback.lightImpact();
              ref.read(selectedCategoryProvider.notifier).state = homeCategory.id;
              ref.read(selectedSubcategoryProvider.notifier).state = null;
            },
          );
        }

        final cat = categories[i];
        return _CategoryButton(
          category: cat,
          isSelected: cat.id == selectedCategory.id,
          isHighContrast: settings.highContrast,
          onTap: () {
            HapticFeedback.lightImpact();
            ref.read(selectedCategoryProvider.notifier).state = cat.id;
            ref.read(selectedSubcategoryProvider.notifier).state = null;
          },
        );
      },
    );
  }
}

class _CategoryRailHorizontal extends ConsumerWidget {
  const _CategoryRailHorizontal({
    required this.categories,
    required this.homeCategory,
    required this.selectedCategory,
    required this.isHome,
  });

  final List<Category> categories;
  final Category homeCategory;
  final Category selectedCategory;
  final bool isHome;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);

    return ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      itemCount: categories.length,
      separatorBuilder: (_, __) => const SizedBox(width: 8),
      itemBuilder: (_, i) {
        if (i == 0 && !isHome) {
          return _BackButton(
            isHighContrast: settings.highContrast,
            onTap: () {
              HapticFeedback.lightImpact();
              ref.read(selectedCategoryProvider.notifier).state = homeCategory.id;
              ref.read(selectedSubcategoryProvider.notifier).state = null;
            },
          );
        }

        final cat = categories[i];
        return _CategoryButton(
          category: cat,
          isSelected: cat.id == selectedCategory.id,
          isHighContrast: settings.highContrast,
          onTap: () {
            HapticFeedback.lightImpact();
            ref.read(selectedCategoryProvider.notifier).state = cat.id;
            ref.read(selectedSubcategoryProvider.notifier).state = null;
          },
        );
      },
    );
  }
}

class _BackButton extends StatelessWidget {
  const _BackButton({
    required this.isHighContrast,
    required this.onTap,
  });

  final bool isHighContrast;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'ተመለስ, Back to home',
      child: Material(
        color: isHighContrast ? Colors.black : Colors.white,
        borderRadius: BorderRadius.circular(16),
        elevation: 0,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minWidth: 88, minHeight: 52),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: isHighContrast ? Colors.black : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isHighContrast
                    ? Colors.white
                    : const Color(0xFFE2E0F5),
                width: 1.2,
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x06000000),
                  blurRadius: 6,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            alignment: Alignment.center,
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: const BoxDecoration(
                    color: Color(0xFFEDE9FE),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.arrow_back_rounded,
                    color: Color(0xFF4F35C7),
                    size: 18,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'ተመለስ',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: isHighContrast
                              ? Colors.white
                              : const Color(0xFF1E1B4B),
                        ),
                      ),
                      Text(
                        'Back to home',
                        style: TextStyle(
                          fontSize: 11,
                          color: isHighContrast
                              ? Colors.white70
                              : const Color(0xFF6B7280),
                        ),
                      ),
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

class _CategoryButton extends ConsumerWidget {
  const _CategoryButton({
    required this.category,
    required this.isSelected,
    required this.isHighContrast,
    required this.onTap,
  });

  final Category category;
  final bool isSelected;
  final bool isHighContrast;
  final VoidCallback onTap;

  static IconData getCategoryIcon(String slug) {
    switch (slug) {
      case 'home':
      case 'core':
        return Icons.home_rounded;
      case 'feelings':
        return Icons.sentiment_satisfied_alt_rounded;
      case 'food':
      case 'eat':
        return Icons.restaurant_rounded;
      case 'objects':
        return Icons.inventory_2_rounded;
      case 'people':
        return Icons.people_rounded;
      case 'places':
        return Icons.place_rounded;
      case 'actions':
        return Icons.directions_run_rounded;
      case 'body':
        return Icons.favorite_rounded;
      case 'animals':
        return Icons.pets_rounded;
      case 'greetings':
        return Icons.waving_hand_rounded;
      default:
        return Icons.category_rounded;
    }
  }

  static Color getCategoryBadgeColor(String slug) {
    switch (slug) {
      case 'home':
      case 'core':
        return const Color(0xFF4F35C7);
      case 'feelings':
        return const Color(0xFF22C55E);
      case 'food':
      case 'eat':
        return const Color(0xFFF97316);
      case 'objects':
        return const Color(0xFF3B82F6);
      case 'people':
        return const Color(0xFF8B5CF6);
      case 'places':
        return const Color(0xFFEC4899);
      case 'actions':
        return const Color(0xFFEAB308);
      case 'body':
        return const Color(0xFFEF4444);
      case 'animals':
        return const Color(0xFFA16207);
      case 'greetings':
        return const Color(0xFF06B6D4);
      default:
        return const Color(0xFF6B7280);
    }
  }

  void _showSubcategoriesMenu(
    BuildContext context,
    WidgetRef ref,
    List<Subcategory> subcats,
    int? selectedSubId,
  ) {
    final renderBox = context.findRenderObject() as RenderBox?;
    if (renderBox == null) return;
    final offset = renderBox.localToGlobal(Offset.zero);
    final rect = RelativeRect.fromLTRB(
      offset.dx,
      offset.dy + renderBox.size.height,
      offset.dx + renderBox.size.width,
      offset.dy + renderBox.size.height + 10,
    );

    showMenu<int>(
      context: context,
      position: rect,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      items: subcats.map((sub) {
        final isCurrent = sub.id == selectedSubId ||
            (selectedSubId == null && sub.slug == 'all');
        return PopupMenuItem<int>(
          value: sub.slug == 'all' ? -1 : sub.id,
          child: Row(
            children: [
              if (isCurrent)
                const Icon(Icons.check, size: 18, color: Color(0xFF4F35C7))
              else
                const SizedBox(width: 18),
              const SizedBox(width: 8),
              Text(
                sub.nameAm,
                style: TextStyle(
                  fontWeight:
                      isCurrent ? FontWeight.bold : FontWeight.normal,
                  color: isCurrent ? const Color(0xFF4F35C7) : null,
                ),
              ),
              if (sub.nameEn != null && sub.nameEn!.isNotEmpty) ...[
                const SizedBox(width: 6),
                Text(
                  '(${sub.nameEn})',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey.shade600,
                  ),
                ),
              ],
            ],
          ),
        );
      }).toList(),
    ).then((chosenSubId) {
      if (chosenSubId != null) {
        HapticFeedback.lightImpact();
        ref.read(selectedSubcategoryProvider.notifier).state =
            chosenSubId == -1 ? null : chosenSubId;
      }
    });
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final subcatsAsync = ref.watch(subcategoriesProvider(category.id));
    final subcats = subcatsAsync.valueOrNull ?? [];
    final selectedSubId = ref.watch(selectedSubcategoryProvider);
    final selectedSubItem =
        subcats.where((s) => s.id == selectedSubId).firstOrNull;
    final subcatText =
        (selectedSubItem != null && selectedSubItem.slug != 'all')
            ? selectedSubItem.nameAm
            : null;

    final badgeColor = getCategoryBadgeColor(category.slug);
    final iconData = getCategoryIcon(category.slug);

    if (isHighContrast) {
      final bgColor = isSelected ? const Color(0xFF1E1E1E) : Colors.black;
      final borderSide = BorderSide(
        color: isSelected ? Colors.white : Colors.white60,
        width: isSelected ? 3.0 : 1.5,
      );

      return Semantics(
        button: true,
        selected: isSelected,
        label: '${category.nameAm}, ${category.nameEn}',
        child: Material(
          color: bgColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: borderSide,
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () {
              HapticFeedback.lightImpact();
              if (!isSelected) {
                onTap();
              } else if (subcats.length > 1) {
                _showSubcategoriesMenu(context, ref, subcats, selectedSubId);
              }
            },
            child: Container(
              constraints: const BoxConstraints(minWidth: 88, minHeight: 52),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              alignment: Alignment.centerLeft,
              child: Row(
                children: [
                  Icon(iconData, color: Colors.white, size: 22),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          subcatText != null
                              ? '${category.nameAm}: $subcatText'
                              : category.nameAm,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        if (category.nameEn.isNotEmpty)
                          Text(
                            category.nameEn,
                            style: const TextStyle(
                              fontSize: 11,
                              color: Colors.white70,
                            ),
                          ),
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

    if (isSelected) {
      // Vibrant Purple card matching the exact mockup
      return Semantics(
        button: true,
        selected: true,
        label: '${category.nameAm}, ${category.nameEn}',
        child: Material(
          color: const Color(0xFF4F35C7),
          borderRadius: BorderRadius.circular(16),
          elevation: 0,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () {
              HapticFeedback.lightImpact();
              if (subcats.length > 1) {
                _showSubcategoriesMenu(context, ref, subcats, selectedSubId);
              }
            },
            child: Container(
              constraints: const BoxConstraints(minWidth: 88, minHeight: 52),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF4F35C7),
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF4F35C7).withValues(alpha: 0.35),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Icon(iconData, color: Colors.white, size: 22),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          subcatText != null
                              ? '${category.nameAm}: $subcatText'
                              : category.nameAm,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        if (category.nameEn.isNotEmpty)
                          Text(
                            category.nameEn,
                            style: const TextStyle(
                              fontSize: 11,
                              color: Colors.white70,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    // Unselected: Pure white card with soft circular colored badge
    return Semantics(
      button: true,
      selected: false,
      label: '${category.nameAm}, ${category.nameEn}',
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        elevation: 0,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            HapticFeedback.lightImpact();
            onTap();
          },
          child: Container(
            constraints: const BoxConstraints(minWidth: 88, minHeight: 52),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: const Color(0xFFE2E0F5),
                width: 1.0,
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x06000000),
                  blurRadius: 6,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: badgeColor,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Icon(iconData, color: Colors.white, size: 18),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        category.nameAm,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1E1B4B),
                        ),
                      ),
                      if (category.nameEn.isNotEmpty)
                        Text(
                          category.nameEn,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF6B7280),
                          ),
                        ),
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

class _ResponsePanel extends ConsumerWidget {
  const _ResponsePanel({required this.isVertical});

  final bool isVertical;

  static void triggerEmergency(BuildContext context, WidgetRef ref) {
    HapticFeedback.heavyImpact();
    const item = Item(
      id: -99,
      categoryId: 1,
      slug: 'help_me',
      labelAm: 'እርዳኝ!',
      labelEn: 'Help!',
      ttsText: 'እርዳኝ! እባካችሁ እርዳኝ!',
      audioPath: 'audio/am/help_me.mp3',
      wordType: 'emergency',
    );
    ref.read(messageProvider.notifier).add(item);

    final settings = ref.read(settingsProvider);
    final audio = ref.read(audioServiceProvider);
    audio.speakEmergency(
      item: item,
      withAlertTone: settings.playEmergencyAlertTone,
    );

    showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFFB71C1C),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: Colors.white, width: 3),
        ),
        title: const Row(
          children: [
            Icon(Icons.warning, color: Colors.white, size: 36),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'አስቸኳይ እርዳታ! (EMERGENCY)',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'እባካችሁ እርዳኝ! አሁን አስቸኳይ እርዳታ እፈልጋለሁ!\n\n(I need urgent help immediately!)',
              style: TextStyle(color: Colors.white, fontSize: 16, height: 1.4),
            ),
            const SizedBox(height: 16),
            ValueListenableBuilder<EmergencyPlaybackStatus>(
              valueListenable: audio.emergencyStatusNotifier,
              builder: (context, status, _) {
                switch (status) {
                  case EmergencyPlaybackStatus.playing:
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.volume_up, color: Colors.white, size: 20),
                          SizedBox(width: 8),
                          Text(
                            'የአስቸኳይ ጥሪ በመሰማት ላይ ነው... (Alert sounding...)',
                            style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    );
                  case EmergencyPlaybackStatus.completed:
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.green.shade800,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.check_circle_outline, color: Colors.white, size: 20),
                          SizedBox(width: 8),
                          Text(
                            'የአስቸኳይ ጥሪ ተሰምቷል (Alert sounded)',
                            style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    );
                  case EmergencyPlaybackStatus.failed:
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.amber.shade900,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.volume_off, color: Colors.white, size: 20),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'ድምፅ አልተሰማም: እባክዎ በአቅራቢያዎ ያለን ሰው ይጠሩ!',
                              style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                    );
                  case EmergencyPlaybackStatus.idle:
                    return const SizedBox.shrink();
                }
              },
            ),
          ],
        ),
        actions: [
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: const Color(0xFFB71C1C),
            ),
            icon: const Icon(Icons.volume_up),
            label: const Text('እንደገና ተናገር (Repeat Alarm)'),
            onPressed: () {
              audio.speakEmergency(
                item: item,
                withAlertTone: settings.playEmergencyAlertTone,
              );
            },
          ),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: const BorderSide(color: Colors.white),
            ),
            onPressed: () {
              audio.stop();
              Navigator.pop(ctx);
            },
            child: const Text('አቁም (Dismiss)'),
          ),
        ],
      ),
    );
  }

  static void triggerPain(BuildContext context, WidgetRef ref) {
    HapticFeedback.mediumImpact();
    const item = Item(
      id: -98,
      categoryId: 1,
      labelAm: 'አመመኝ',
      labelEn: "I'm in pain",
      ttsText: 'አመመኝ! በከፍተኛ ሁኔታ አሞኛል!',
      audioPath: 'audio/am/pain.mp3',
      wordType: 'feeling',
    );
    ref.read(messageProvider.notifier).add(item);
    ref.read(audioServiceProvider).speak([item]);

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        backgroundColor: Color(0xFFD84315),
        content: Text(
          'የህመም ምልክት ተልኳል፡ "አመመኝ" (Pain alert recorded)',
          style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
        ),
        duration: Duration(seconds: 3),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);

    final actions = [
      _ActionItem(
        labelAm: 'አዎ',
        labelEn: 'Yes',
        icon: Icons.check_circle_rounded,
        bgColor: const Color(0xFFEDFDF4),
        fgColor: const Color(0xFF16A34A),
        onTap: () {
          HapticFeedback.lightImpact();
          const item = Item(
            id: -1,
            categoryId: 1,
            labelAm: 'አዎ',
            labelEn: 'Yes',
            symbolPath: 'symbols/yes.png',
            audioPath: 'audio/am/resp_yes.mp3',
            wordType: 'response',
          );
          ref.read(messageProvider.notifier).add(item);
          ref.read(audioServiceProvider).speak([item]);
        },
      ),
      _ActionItem(
        labelAm: 'አይ',
        labelEn: 'No',
        icon: Icons.cancel_rounded,
        bgColor: const Color(0xFFFEF2F2),
        fgColor: const Color(0xFFDC2626),
        onTap: () {
          HapticFeedback.lightImpact();
          const item = Item(
            id: -2,
            categoryId: 1,
            labelAm: 'አይ',
            labelEn: 'No',
            symbolPath: 'symbols/no.png',
            audioPath: 'audio/am/resp_no.mp3',
            wordType: 'response',
          );
          ref.read(messageProvider.notifier).add(item);
          ref.read(audioServiceProvider).speak([item]);
        },
      ),
      _ActionItem(
        labelAm: 'ተስማማሁ',
        labelEn: 'OK',
        icon: Icons.check_rounded,
        bgColor: const Color(0xFFF0FDF4),
        fgColor: const Color(0xFF16A34A),
        onTap: () {
          HapticFeedback.lightImpact();
          const item = Item(
            id: -3,
            categoryId: 1,
            labelAm: 'ተስማማሁ',
            labelEn: 'OK',
            symbolPath: 'symbols/fine.png',
            audioPath: 'audio/am/resp_ok.mp3',
            wordType: 'response',
          );
          ref.read(messageProvider.notifier).add(item);
          ref.read(audioServiceProvider).speak([item]);
        },
      ),
      _ActionItem(
        labelAm: 'አደጋ',
        labelEn: 'Problem',
        subAm: 'እርዳኝ!',
        icon: Icons.warning_rounded,
        bgColor: const Color(0xFFFEF3C7),
        fgColor: const Color(0xFFD97706),
        isEmergency: true,
        onTap: () => triggerEmergency(context, ref),
      ),
      _ActionItem(
        labelAm: 'መሰረዝ',
        labelEn: 'Delete last',
        icon: Icons.backspace_outlined,
        bgColor: const Color(0xFFF1F5F9),
        fgColor: const Color(0xFF475569),
        tooltip: 'Delete last',
        onTap: () {
          HapticFeedback.lightImpact();
          ref.read(messageProvider.notifier).backspace();
        },
      ),
      _ActionItem(
        labelAm: 'ሁሉን አጥፋ',
        labelEn: 'Clear all',
        icon: Icons.delete_sweep_outlined,
        bgColor: const Color(0xFFFEF2F2),
        fgColor: const Color(0xFFDC2626),
        tooltip: 'Clear',
        onTap: () {
          HapticFeedback.lightImpact();
          ref.read(messageProvider.notifier).clear();
        },
      ),
      _ActionItem(
        labelAm: 'አመመኝ',
        labelEn: 'Pain',
        icon: Icons.healing_rounded,
        bgColor: const Color(0xFFFFF7ED),
        fgColor: const Color(0xFFEA580C),
        isPain: true,
        onTap: () => triggerPain(context, ref),
      ),
    ];

    if (isVertical) {
      return Container(
        color: settings.highContrast
            ? const Color(0xFF141414)
            : Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: ListView.separated(
          padding: EdgeInsets.zero,
          itemCount: actions.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (_, i) {
            final act = actions[i];
            return _ResponseCardWidget(
              labelAm: act.labelAm,
              labelEn: act.labelEn,
              subAm: act.subAm,
              icon: act.icon,
              bgColor: act.bgColor,
              fgColor: act.fgColor,
              isHighContrast: settings.highContrast,
              onTap: act.onTap,
              tooltip: act.tooltip,
            );
          },
        ),
      );
    } else {
      final bottomInset = MediaQuery.paddingOf(context).bottom;
      final bottomPad = bottomInset == 0 ? 8.0 : 4.0;

      return Container(
        color: settings.highContrast
            ? const Color(0xFF141414)
            : Colors.transparent,
        padding: EdgeInsets.only(left: 8, right: 8, top: 4, bottom: bottomPad),
        child: SizedBox(
          height: 56,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: actions.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final act = actions[i];
              return _ResponseCardWidget(
                labelAm: act.labelAm,
                labelEn: act.labelEn,
                subAm: act.subAm,
                icon: act.icon,
                bgColor: act.bgColor,
                fgColor: act.fgColor,
                isHighContrast: settings.highContrast,
                onTap: act.onTap,
                tooltip: act.tooltip,
              );
            },
          ),
        ),
      );
    }
  }
}

class _ActionItem {
  const _ActionItem({
    required this.labelAm,
    required this.labelEn,
    this.subAm,
    required this.icon,
    required this.bgColor,
    required this.fgColor,
    required this.onTap,
    this.tooltip,
    this.isEmergency = false,
    this.isPain = false,
  });

  final String labelAm;
  final String labelEn;
  final String? subAm;
  final IconData icon;
  final Color bgColor;
  final Color fgColor;
  final VoidCallback onTap;
  final String? tooltip;
  final bool isEmergency;
  final bool isPain;
}

class _ResponseCardWidget extends StatelessWidget {
  const _ResponseCardWidget({
    required this.labelAm,
    required this.labelEn,
    this.subAm,
    required this.icon,
    required this.bgColor,
    required this.fgColor,
    required this.isHighContrast,
    required this.onTap,
    this.tooltip,
  });

  final String labelAm;
  final String labelEn;
  final String? subAm;
  final IconData icon;
  final Color bgColor;
  final Color fgColor;
  final bool isHighContrast;
  final VoidCallback onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final effectiveBg = isHighContrast ? const Color(0xFF1E1E1E) : bgColor;
    final effectiveFg = isHighContrast ? Colors.white : fgColor;
    final border = Border.all(
      color: isHighContrast ? Colors.white70 : fgColor.withValues(alpha: 0.25),
      width: isHighContrast ? 2.0 : 1.0,
    );

    Widget content = Material(
      color: effectiveBg,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minWidth: 70, minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          decoration: BoxDecoration(
            color: effectiveBg,
            borderRadius: BorderRadius.circular(16),
            border: border,
            boxShadow: const [
              BoxShadow(
                color: Color(0x06000000),
                blurRadius: 6,
                offset: Offset(0, 2),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Icon(icon, color: effectiveFg, size: 24),
              const SizedBox(height: 3),
              Text(
                labelAm,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: effectiveFg,
                ),
              ),
              if (subAm != null) ...[
                Text(
                  subAm!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: effectiveFg,
                  ),
                ),
              ],
              Text(
                labelEn,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: effectiveFg.withValues(alpha: 0.85),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (tooltip != null) {
      content = Tooltip(message: tooltip!, child: content);
    }

    return Semantics(
      button: true,
      label: '$labelAm, $labelEn',
      child: content,
    );
  }
}

/// Dynamically calculates responsive AAC grid column count based on available grid width:
/// - Below 400 px: 2 columns
/// - 400–599 px: 3 columns
/// - 600–799 px: 4 columns
/// - 800–1099 px: 5 columns (Target tablet default!)
/// - 1100–1399 px: 6 columns
/// - 1400 px and above: 7 or more columns
///
/// In Basic Mode:
/// Provides larger tiles, fewer columns, and more space between elements.
int calculateResponsiveColumns({
  required double availableWidth,
  required bool isAdvanced,
}) {
  if (isAdvanced) {
    if (availableWidth < 400) {
      return 2;
    } else if (availableWidth < 600) {
      return 3;
    } else if (availableWidth < 800) {
      return 4;
    } else if (availableWidth < 1100) {
      return 5;
    } else if (availableWidth < 1400) {
      return 6;
    } else {
      // 1400 px and above: 7 or more columns (~180px per tile)
      final cols = (availableWidth / 180).floor();
      return math.max(7, cols);
    }
  } else {
    // Basic Mode: larger tiles, fewer columns
    if (availableWidth < 450) {
      return 2;
    } else if (availableWidth < 750) {
      return 3;
    } else if (availableWidth < 1100) {
      return 4;
    } else if (availableWidth < 1400) {
      return 5;
    } else {
      // 1400 px and above in basic mode (~220px per tile)
      final cols = (availableWidth / 220).floor();
      return math.max(6, cols);
    }
  }
}

class _GridHeader extends ConsumerWidget {
  const _GridHeader({
    required this.category,
    required this.isHome,
  });

  final Category category;
  final bool isHome;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final titleAm = isHome ? 'ፈጣን ቃላት' : category.nameAm;
    final titleEn = isHome ? 'Quick Words' : category.nameEn;

    return Padding(
      padding: const EdgeInsets.only(left: 12, right: 12, top: 4, bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Left: Category Title & Subtitle
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                titleAm,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: settings.highContrast
                      ? Colors.white
                      : const Color(0xFF1E1B4B),
                  letterSpacing: -0.3,
                ),
              ),
              if (titleEn.isNotEmpty) ...[
                const SizedBox(height: 1),
                Text(
                  titleEn,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: settings.highContrast
                        ? Colors.white70
                        : const Color(0xFF6B7280),
                  ),
                ),
              ],
            ],
          ),

          // Right: Pill Search Bar
          Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            elevation: 0,
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () => showVocabularySearchDialog(context, ref),
              child: Container(
                height: 40,
                width: 270,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: settings.highContrast
                      ? const Color(0xFF1E1E1E)
                      : Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: settings.highContrast
                        ? Colors.white54
                        : const Color(0xFFE2E0F5),
                    width: 1.2,
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x06000000),
                      blurRadius: 8,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.search_rounded,
                      size: 20,
                      color: settings.highContrast
                          ? Colors.white70
                          : const Color(0xFF6B7280),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'ቃል ፈልግ... / Search words...',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: settings.highContrast
                              ? Colors.white54
                              : const Color(0xFF9CA3AF),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ItemGrid extends ConsumerWidget {
  const _ItemGrid({
    required this.category,
    required this.isWide,
    this.isHome = false,
  });

  final Category category;
  final bool isWide;
  final bool isHome;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final itemsAsync = ref.watch(itemsProvider(category.id));
    final settings = ref.watch(settingsProvider);
    final editMode = ref.watch(editModeProvider);
    final availableAssets =
        ref.watch(_availableAssetsProvider).valueOrNull ?? const {};

    return itemsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Could not load items: $e')),
      data: (items) {
        if (items.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Text(
                'ምንም ቃላት አልተገኙም\n(No items in this category)',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 18, color: Colors.grey),
              ),
            ),
          );
        }

        return LayoutBuilder(
          builder: (context, constraints) {
            final gridWidth = constraints.maxWidth;
            final isAdvanced = settings.layoutMode == 'advanced';

            final columns = calculateResponsiveColumns(
              availableWidth: gridWidth,
              isAdvanced: isAdvanced,
            );

            final spacing = isAdvanced ? 10.0 : 12.0;
            final padding = EdgeInsets.only(
              left: isAdvanced ? 10.0 : 12.0,
              right: isAdvanced ? 10.0 : 12.0,
              top: 4.0,
              bottom: isAdvanced ? 10.0 : 12.0,
            );

            // Responsive child aspect ratio (width / height)
            final double childAspectRatio;
            if (isAdvanced) {
              childAspectRatio = switch (settings.textSize) {
                1 => 0.88,
                2 => 0.80,
                _ => 0.94,
              };
            } else {
              childAspectRatio = switch (settings.textSize) {
                1 => 0.84,
                2 => 0.76,
                _ => 0.90,
              };
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (isWide) _GridHeader(category: category, isHome: isHome),
                Expanded(
                  child: GridView.builder(
                    padding: padding,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      mainAxisSpacing: spacing,
                      crossAxisSpacing: spacing,
                      childAspectRatio: childAspectRatio,
                    ),
                    itemCount: items.length,
                    itemBuilder: (context, i) {
                      final item = items[i];

                      final tileWidget = _ItemTile(
                        key: ValueKey(item.id),
                        item: item,
                        category: category,
                        availableAssets: availableAssets,
                        delayMs: settings.touchDelayMs,
                        highContrast: settings.highContrast,
                        textSize: settings.textSize,
                        isAdvanced: isAdvanced,
                        editMode: editMode,
                        onSelect: () {
                          if (editMode) {
                            showItemEditScreen(
                              context,
                              ref,
                              category.id,
                              existingItem: item,
                            );
                            return;
                          }
                          ref.read(messageProvider.notifier).add(item);
                          ref.read(audioServiceProvider).speak([item], gapMs: settings.clipGapMs);
                        },
                      );

                      if (!editMode) {
                        return tileWidget;
                      }

                      // In Edit Mode: Drag and drop to reposition & persist
                      return DragTarget<int>(
                        onWillAcceptWithDetails: (details) => details.data != item.id,
                        onAcceptWithDetails: (details) async {
                          HapticFeedback.mediumImpact();
                          final fromId = details.data;
                          final toId = item.id;

                          final fromIndex = items.indexWhere((it) => it.id == fromId);
                          final toIndex = items.indexWhere((it) => it.id == toId);

                          if (fromIndex != -1 && toIndex != -1) {
                            final reordered = List<Item>.from(items);
                            final moved = reordered.removeAt(fromIndex);
                            reordered.insert(toIndex, moved);

                            final positions = <int, int>{};
                            for (int idx = 0; idx < reordered.length; idx++) {
                              positions[reordered[idx].id] = idx;
                            }

                            await ref.read(repositoryProvider).saveUserLayouts(positions);
                            ref.invalidate(itemsProvider(category.id));
                          }
                        },
                        builder: (context, candidateData, rejectedData) {
                          final isHighlighted = candidateData.isNotEmpty;
                          return LongPressDraggable<int>(
                            data: item.id,
                            feedback: Material(
                              elevation: 8,
                              borderRadius: BorderRadius.circular(16),
                              child: SizedBox(
                                width: 100,
                                height: 100,
                                child: tileWidget,
                              ),
                            ),
                            childWhenDragging: Opacity(
                              opacity: 0.35,
                              child: tileWidget,
                            ),
                            child: Container(
                              decoration: isHighlighted
                                  ? BoxDecoration(
                                      border: Border.all(color: Colors.orange, width: 3),
                                      borderRadius: BorderRadius.circular(18),
                                    )
                                  : null,
                              child: tileWidget,
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class _ItemTile extends StatefulWidget {
  const _ItemTile({
    super.key,
    required this.item,
    required this.category,
    required this.availableAssets,
    required this.delayMs,
    required this.highContrast,
    required this.textSize,
    required this.isAdvanced,
    required this.editMode,
    required this.onSelect,
  });

  final Item item;
  final Category category;
  final Set<String> availableAssets;
  final int delayMs;
  final bool highContrast;
  final int textSize;
  final bool isAdvanced;
  final bool editMode;
  final VoidCallback onSelect;

  @override
  State<_ItemTile> createState() => _ItemTileState();
}

class _ItemTileState extends State<_ItemTile> {
  Timer? _timer;
  Offset? _start;
  bool _pressed = false;

  void _down(PointerDownEvent e) {
    _start = e.position;
    setState(() => _pressed = true);
    _timer = Timer(Duration(milliseconds: widget.delayMs), () {
      if (mounted) setState(() => _pressed = false);
      widget.onSelect();
    });
  }

  void _move(PointerMoveEvent e) {
    if (_start != null && (e.position - _start!).distance > 20) _cancel();
  }

  void _cancel([PointerEvent? _]) {
    _timer?.cancel();
    if (mounted && _pressed) setState(() => _pressed = false);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final isHighContrast = widget.highContrast;

    final Color tileColor;
    final Color amharicColor;
    final Color englishColor;
    final ShapeBorder shape;

    if (isHighContrast) {
      tileColor = Colors.black;
      amharicColor = Colors.white;
      englishColor = Colors.white70;
      shape = RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: Colors.white, width: 2.5),
      );
    } else {
      tileColor = _pressed ? const Color(0xFFF0EDFD) : Colors.white;
      amharicColor = const Color(0xFF1E1B4B);
      englishColor = const Color(0xFF6B7280);
      shape = RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: _pressed
            ? const BorderSide(color: Color(0xFF6358DE), width: 1.5)
            : (widget.editMode
                ? const BorderSide(color: Colors.orange, width: 2.5)
                : BorderSide.none),
      );
    }

    final baseFontSize = widget.isAdvanced ? 15.0 : 18.0;
    final amharicFontSize = const [0.0, 3.0, 6.0][widget.textSize] + baseFontSize;
    final englishFontSize = (widget.isAdvanced ? 11.0 : 13.0) + widget.textSize * 1.5;
    final symbolSize = widget.isAdvanced ? 48.0 : 56.0;

    final body = Stack(
      children: [
        Container(
          decoration: BoxDecoration(
            color: tileColor,
            borderRadius: BorderRadius.circular(20),
            boxShadow: isHighContrast
                ? null
                : const [
                    BoxShadow(
                      color: Color(0x0A000000),
                      blurRadius: 10,
                      offset: Offset(0, 3),
                    ),
                  ],
          ),
          padding: EdgeInsets.symmetric(
            horizontal: widget.isAdvanced ? 6 : 8,
            vertical: widget.isAdvanced ? 8 : 10,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Center(
                  child: AacSymbol(
                    path: item.symbolPath,
                    slug: item.slug ?? 'item_${item.id}',
                    wordType: item.wordType,
                    categorySlug: widget.category.slug,
                    size: symbolSize,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  item.labelAm,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: amharicColor,
                    fontSize: amharicFontSize,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'NotoSansEthiopic',
                  ),
                ),
              ),
              if (item.labelEn != null && item.labelEn!.isNotEmpty)
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    item.labelEn!,
                    maxLines: 1,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: englishColor,
                      fontSize: englishFontSize,
                      fontWeight: FontWeight.normal,
                    ),
                  ),
                ),
            ],
          ),
        ),

        // "+" badge for tiles with related forms or inflections
        if (item.hasRelated)
          Positioned(
            top: 6,
            right: 6,
            child: Consumer(
              builder: (context, ref, _) => Semantics(
                button: true,
                label: 'View related forms for ${item.labelAm}',
                child: InkWell(
                  onTap: () {
                    HapticFeedback.lightImpact();
                    showRelatedFormsDialog(context, ref, item);
                  },
                  child: Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.25),
                          blurRadius: 3,
                          offset: const Offset(0, 1),
                        ),
                      ],
                    ),
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.add,
                      size: 18,
                      color: Color(0xFF4F35C7),
                    ),
                  ),
                ),
              ),
            ),
          ),

        // Edit Mode badge indicator
        if (widget.editMode)
          Positioned(
            top: 6,
            left: 6,
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: const BoxDecoration(
                color: Colors.orange,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.drag_indicator,
                size: 14,
                color: Colors.white,
              ),
            ),
          ),
      ],
    );

    return Semantics(
      button: true,
      label: '${item.labelAm}${item.labelEn != null ? ', ${item.labelEn}' : ''}',
      child: widget.delayMs <= 0
          ? Material(
              color: tileColor,
              shape: shape,
              clipBehavior: Clip.antiAlias,
              child: Consumer(
                builder: (context, ref, _) => InkWell(
                  onTap: widget.onSelect,
                  onLongPress: item.hasRelated
                      ? () {
                          HapticFeedback.mediumImpact();
                          showRelatedFormsDialog(context, ref, item);
                        }
                      : null,
                  child: body,
                ),
              ),
            )
          : Listener(
              onPointerDown: _down,
              onPointerMove: _move,
              onPointerUp: _cancel,
              onPointerCancel: _cancel,
              child: AnimatedOpacity(
                opacity: _pressed ? 0.6 : 1,
                duration: const Duration(milliseconds: 120),
                child: Material(
                  color: tileColor,
                  shape: shape,
                  child: body,
                ),
              ),
            ),
    );
  }
}
