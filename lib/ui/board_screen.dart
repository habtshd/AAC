import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show AssetManifest, HapticFeedback, rootBundle, SystemUiOverlayStyle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models.dart';
import '../providers.dart';
import '../services/audio_service.dart';
import '../services/device_control_service.dart';
import 'contrast.dart';
import 'dialogs.dart';
import 'message_bar.dart';
import 'symbol_widget.dart';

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
          child: Padding(
            padding: EdgeInsets.only(
              top: mediaQuery.padding.top == 0 ? 12.0 : 4.0,
              bottom: mediaQuery.padding.bottom == 0 ? 8.0 : 4.0,
            ),
            child: Column(
              children: [
                // 1. Top Bar & Wide Sentence Bar with Toolbar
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
          // Left sidebar rail -> EXACTLY ONE VerticalDivider -> Center Area -> Right Response Panel (bordered)
          return Row(
            children: [
              // 5. Left Sidebar (Category rail, scrollable, 6 rounded colored buttons)
              // 8. Back button: grey ተመለስ button at top inside any category replacing Home
              SizedBox(
                width: 168,
                child: _CategoryRail(
                  categories: categories,
                  homeCategory: homeCat,
                  selectedCategory: selected,
                  isHome: isHome,
                ),
              ),

              const VerticalDivider(width: 1),

              // Center Area: Scrollable tile grid
              Expanded(
                child: _ItemGrid(
                  category: selected,
                  isWide: true,
                ),
              ),

              // 4. Response Panel (grey tiles, always visible on the right in landscape)
              Container(
                width: 104,
                decoration: const BoxDecoration(
                  border: Border(
                    left: BorderSide(color: Colors.black12, width: 1),
                  ),
                ),
                child: const _ResponsePanel(isVertical: true),
              ),
            ],
          );
        } else {
          // Phone / Portrait layout
          return Column(
            children: [
              // Top Category Bar
              SizedBox(
                height: 58,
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
                ),
              ),

              // Bottom Response Panel
              const Divider(height: 1),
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
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      itemCount: categories.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) {
        if (i == 0 && !isHome) {
          // 8. Grey ተመለስ (Back) button at the top inside any category replacing Home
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
    const greyColor = Color(0xFF616161);

    return Semantics(
      button: true,
      label: 'ተመለስ, Back to home',
      child: Material(
        color: isHighContrast ? Colors.black : const Color(0xFFEEEEEE),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: isHighContrast ? Colors.white : greyColor,
            width: 2,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minWidth: 88, minHeight: 56),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            alignment: Alignment.center,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.arrow_back,
                  color: isHighContrast ? Colors.white : greyColor,
                  size: 22,
                ),
                const SizedBox(width: 6),
                Text(
                  'ተመለስ',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: isHighContrast ? Colors.white : greyColor,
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

    showMenu<int?>(
      context: context,
      position: rect,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      items: subcats.map((sub) {
        final isCurrent = sub.id == selectedSubId ||
            (selectedSubId == null && sub.slug == 'all');
        return PopupMenuItem<int?>(
          value: sub.slug == 'all' ? null : sub.id,
          child: Row(
            children: [
              if (isCurrent)
                const Icon(Icons.check, size: 18, color: Color(0xFF1E88E5))
              else
                const SizedBox(width: 18),
              const SizedBox(width: 8),
              Text(
                sub.nameAm,
                style: TextStyle(
                  fontWeight:
                      isCurrent ? FontWeight.bold : FontWeight.normal,
                  color: isCurrent ? const Color(0xFF1E88E5) : null,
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
      if (chosenSubId != null || selectedSubId != null) {
        HapticFeedback.lightImpact();
        ref.read(selectedSubcategoryProvider.notifier).state = chosenSubId;
      }
    });
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final color = AccessibleAacColors.ensureAccessible(Color(category.color));
    final subcatsAsync = ref.watch(subcategoriesProvider(category.id));
    final subcats = subcatsAsync.valueOrNull ?? [];
    final selectedSubId = ref.watch(selectedSubcategoryProvider);
    final selectedSubItem =
        subcats.where((s) => s.id == selectedSubId).firstOrNull;
    final subcatText =
        (selectedSubItem != null && selectedSubItem.slug != 'all')
            ? selectedSubItem.nameAm
            : null;

    final ShapeBorder shape;
    final Color bgColor;
    final Color textColor;

    if (isHighContrast) {
      bgColor = Colors.black;
      textColor = Colors.white;
      shape = RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: isSelected ? Colors.white : color,
          width: isSelected ? 3.5 : 2.0,
        ),
      );
    } else {
      bgColor = isSelected ? color : color.withValues(alpha: 0.16);
      textColor = isSelected ? Colors.white : color;
      shape = RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: isSelected ? BorderSide(color: color, width: 2) : BorderSide.none,
      );
    }

    return Semantics(
      button: true,
      selected: isSelected,
      label: '${category.nameAm}, ${category.nameEn}',
      child: Material(
        color: bgColor,
        shape: shape,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () {
            HapticFeedback.lightImpact();
            if (!isSelected) {
              onTap();
            } else if (subcats.length > 1) {
              _showSubcategoriesMenu(context, ref, subcats, selectedSubId);
            }
          },
          child: Container(
            constraints: const BoxConstraints(minWidth: 88, minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            alignment: Alignment.center,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        subcatText != null
                            ? '${category.nameAm}: $subcatText'
                            : category.nameAm,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: textColor,
                        ),
                      ),
                      if (subcats.length > 1) ...[
                        const SizedBox(width: 2),
                        InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () {
                            HapticFeedback.lightImpact();
                            if (!isSelected) {
                              onTap();
                            }
                            _showSubcategoriesMenu(
                                context, ref, subcats, selectedSubId);
                          },
                          child: Icon(
                            Icons.arrow_drop_down,
                            size: 20,
                            color: textColor,
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (category.nameEn.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      category.nameEn,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11,
                        color: isHighContrast
                            ? (isSelected ? Colors.white : Colors.white70)
                            : (isSelected ? Colors.white70 : color),
                      ),
                    ),
                  ],
                ],
              ),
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

  static const _responses = [
    {'am': 'አዎ', 'en': 'Yes', 'slug': 'resp_yes', 'icon': Icons.thumb_up},
    {'am': 'አይ', 'en': 'No', 'slug': 'resp_no', 'icon': Icons.thumb_down},
    {'am': 'ነው', 'en': 'It is', 'slug': 'resp_is', 'icon': Icons.check},
    {'am': 'አይደለም', 'en': "It isn't", 'slug': 'resp_is_not', 'icon': Icons.close},
    {'am': 'እሺ', 'en': 'OK', 'slug': 'resp_ok', 'icon': Icons.done},
    {'am': 'ለምን', 'en': 'Why', 'slug': 'resp_why', 'icon': Icons.help_outline},
    {
      'am': 'እርዳኝ!',
      'en': 'Help!',
      'slug': 'emergency_help',
      'icon': Icons.warning_rounded,
      'isEmergency': true,
    },
    {
      'am': 'አመመኝ',
      'en': 'Pain',
      'slug': 'pain_shortcut',
      'icon': Icons.medical_services_outlined,
      'isPain': true,
    },
  ];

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

    if (isVertical) {
      return Container(
        color: settings.highContrast
            ? const Color(0xFF141414)
            : const Color(0xFFF5F5F5),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        child: ListView.separated(
          itemCount: _responses.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (_, i) {
            final resp = _responses[i];
            final isEmergency = resp['isEmergency'] == true;
            final isPain = resp['isPain'] == true;

            return _ResponseTile(
              labelAm: resp['am'] as String,
              labelEn: resp['en'] as String,
              slug: resp['slug'] as String,
              icon: resp['icon'] as IconData,
              isHighContrast: settings.highContrast,
              isEmergency: isEmergency,
              isPain: isPain,
              onTap: () {
                if (isEmergency) {
                  triggerEmergency(context, ref);
                } else if (isPain) {
                  triggerPain(context, ref);
                } else {
                  HapticFeedback.lightImpact();
                  final item = Item(
                    id: -(i + 1),
                    categoryId: 1,
                    labelAm: resp['am'] as String,
                    labelEn: resp['en'] as String,
                    symbolPath: 'symbols/${resp['slug']}.png',
                    audioPath: 'audio/am/${resp['slug']}.mp3',
                    wordType: 'response',
                  );
                  ref.read(messageProvider.notifier).add(item);
                  ref.read(audioServiceProvider).speak([item]);
                }
              },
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
            : const Color(0xFFF5F5F5),
        padding: EdgeInsets.only(left: 8, right: 8, top: 4, bottom: bottomPad),
        child: SizedBox(
          height: 48,
          child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: _responses.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (_, i) {
            final resp = _responses[i];
            final isEmergency = resp['isEmergency'] == true;
            final isPain = resp['isPain'] == true;

            return _ResponseTile(
              labelAm: resp['am'] as String,
              labelEn: resp['en'] as String,
              slug: resp['slug'] as String,
              icon: resp['icon'] as IconData,
              isHighContrast: settings.highContrast,
              isEmergency: isEmergency,
              isPain: isPain,
              onTap: () {
                if (isEmergency) {
                  triggerEmergency(context, ref);
                } else if (isPain) {
                  triggerPain(context, ref);
                } else {
                  HapticFeedback.lightImpact();
                  final item = Item(
                    id: -(i + 1),
                    categoryId: 1,
                    labelAm: resp['am'] as String,
                    labelEn: resp['en'] as String,
                    symbolPath: 'symbols/${resp['slug']}.png',
                    audioPath: 'audio/am/${resp['slug']}.mp3',
                    wordType: 'response',
                  );
                  ref.read(messageProvider.notifier).add(item);
                  ref.read(audioServiceProvider).speak([item]);
                }
              },
            );
          },
        ),
      ),
    );
    }
  }
}

class _ResponseTile extends StatelessWidget {
  const _ResponseTile({
    required this.labelAm,
    required this.labelEn,
    required this.slug,
    required this.icon,
    required this.isHighContrast,
    required this.onTap,
    this.isEmergency = false,
    this.isPain = false,
  });

  final String labelAm;
  final String labelEn;
  final String slug;
  final IconData icon;
  final bool isHighContrast;
  final VoidCallback onTap;
  final bool isEmergency;
  final bool isPain;

  @override
  Widget build(BuildContext context) {
    const greyTileBg = Color(0xFFE0E0E0);
    const darkTileBg = Color(0xFF262626);

    final Color tileColor;
    final Color contentColor;
    final BorderSide borderSide;

    if (isEmergency) {
      tileColor = isHighContrast ? const Color(0xFFB71C1C) : const Color(0xFFD32F2F);
      contentColor = Colors.white;
      borderSide = const BorderSide(color: Colors.white, width: 2.0);
    } else if (isPain) {
      tileColor = isHighContrast ? const Color(0xFFE65100) : AccessibleAacColors.coreOrange;
      contentColor = Colors.white;
      borderSide = const BorderSide(color: Colors.white, width: 2.0);
    } else {
      tileColor = isHighContrast ? darkTileBg : greyTileBg;
      contentColor = isHighContrast ? Colors.white : Colors.black87;
      borderSide = BorderSide(
        color: isHighContrast ? Colors.white70 : Colors.grey.shade400,
        width: 1.5,
      );
    }

    return Semantics(
      button: true,
      label: '$labelAm, $labelEn',
      child: Material(
        color: tileColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: borderSide,
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minWidth: 58, minHeight: 46),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            alignment: Alignment.center,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Image.asset(
                    'assets/symbols/${switch (slug) {
                      'resp_yes' => 'yes',
                      'resp_no' => 'no',
                      'pain_shortcut' => 'pain',
                      'emergency' => 'emergency_help',
                      _ => slug,
                    }}.png',
                    width: 22,
                    height: 22,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => Icon(
                      icon,
                      size: 20,
                      color: contentColor,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    labelAm,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: contentColor,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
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

class _ItemGrid extends ConsumerWidget {
  const _ItemGrid({
    required this.category,
    required this.isWide,
  });

  final Category category;
  final bool isWide;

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

            final spacing = isAdvanced ? 10.0 : 14.0;
            final padding = EdgeInsets.all(isAdvanced ? 10.0 : 14.0);

            // Responsive child aspect ratio (width / height)
            // Accommodates larger text sizes by increasing tile height:
            final double childAspectRatio;
            if (isAdvanced) {
              childAspectRatio = switch (settings.textSize) {
                1 => 0.88,
                2 => 0.80,
                _ => 0.95,
              };
            } else {
              childAspectRatio = switch (settings.textSize) {
                1 => 0.84,
                2 => 0.76,
                _ => 0.90,
              };
            }

            return GridView.builder(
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
  int? _tapAnimId;

  void _triggerSelect(bool animateSymbols) {
    final isVerbOrAction =
        widget.item.wordType == 'verb' || widget.item.wordType == 'action';
    if (animateSymbols && isVerbOrAction && mounted) {
      setState(() {
        _tapAnimId = (_tapAnimId ?? 0) + 1;
      });
    }
    widget.onSelect();
  }

  void _down(PointerDownEvent e, bool animateSymbols) {
    _start = e.position;
    setState(() => _pressed = true);
    _timer = Timer(Duration(milliseconds: widget.delayMs), () {
      if (mounted) setState(() => _pressed = false);
      _triggerSelect(animateSymbols);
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

  Color _getTileColor(Item item, Category category, bool highContrast) {
    if (highContrast) return Colors.black;
    final wt = item.wordType;
    if (wt == 'question' || wt == 'core') return const Color(0xFF7B1FA2);
    if (wt == 'verb') return const Color(0xFF673AB7);
    if (wt == 'feeling') return const Color(0xFF388E3C);
    if (wt == 'time') return const Color(0xFF8E24AA);
    if (wt == 'food') return const Color(0xFF1976D2);
    if (wt == 'object') return const Color(0xFFC2185B);
    if (wt == 'people') return const Color(0xFF558B2F);
    if (wt == 'greeting') return const Color(0xFF546E7A);
    return AccessibleAacColors.ensureAccessible(Color(category.color));
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final tileColor = _getTileColor(item, widget.category, widget.highContrast);
    final computedTextColor = widget.highContrast
        ? Colors.white
        : accessibleTextColor(tileColor);

    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: widget.highContrast
          ? BorderSide(color: tileColor == Colors.black ? Colors.white : tileColor, width: 3)
          : (widget.editMode
              ? const BorderSide(color: Colors.orange, width: 2.5)
              : BorderSide.none),
    );

    final baseFontSize = widget.isAdvanced ? 16.0 : 20.0;
    final amharicFontSize = const [0.0, 3.5, 7.0][widget.textSize] + baseFontSize;
    final englishFontSize = (widget.isAdvanced ? 10.5 : 12.5) + widget.textSize * 1.5;
    final symbolSize = widget.isAdvanced ? 42.0 : 52.0;

    final body = Stack(
      children: [
        Padding(
          padding: EdgeInsets.all(widget.isAdvanced ? 6 : 8),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Center(
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(widget.isAdvanced ? 10 : 12),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.10),
                            blurRadius: 3,
                            offset: const Offset(0, 1.5),
                          ),
                        ],
                      ),
                      padding: const EdgeInsets.all(4),
                      child: Consumer(
                        builder: (context, ref, _) {
                          final animateSymbols = ref.watch(
                                  settingsProvider
                                      .select((s) => s.animateSymbols)) ??
                              true;
                          final animId = _tapAnimId ?? 0;
                          if (!animateSymbols || animId == 0) {
                            return AacSymbol(
                              path: item.symbolPath,
                              slug: item.slug ?? 'item_${item.id}',
                              wordType: item.wordType,
                              categorySlug: widget.category.slug,
                              size: symbolSize,
                              animate: false,
                            );
                          }
                          return TweenAnimationBuilder<double>(
                            key: ValueKey<int>(animId),
                            tween: Tween<double>(begin: 0.0, end: 1.0),
                            duration: const Duration(milliseconds: 900),
                            builder: (context, t, _) {
                              final isPlaying = t < 1.0;
                              final scale = isPlaying
                                  ? 1.0 + 0.14 * math.sin(t * math.pi * 2)
                                  : 1.0;
                              return Transform.scale(
                                scale: scale,
                                child: AacSymbol(
                                  path: item.symbolPath,
                                  slug: item.slug ?? 'item_${item.id}',
                                  wordType: item.wordType,
                                  categorySlug: widget.category.slug,
                                  size: symbolSize,
                                  animate: isPlaying,
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  item.labelAm,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: computedTextColor,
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
                      color: computedTextColor.withValues(alpha: 0.90),
                      fontSize: englishFontSize,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
            ],
          ),
        ),

        // "+" badge for tiles with related forms or inflections
        if (item.hasRelated)
          Positioned(
            top: 4,
            right: 4,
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
                      color: Color(0xFF673AB7),
                    ),
                  ),
                ),
              ),
            ),
          ),

        // Edit Mode badge indicator
        if (widget.editMode)
          Positioned(
            top: 4,
            left: 4,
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

    return Consumer(
      builder: (context, ref, _) {
        final animateSymbols =
            ref.watch(settingsProvider.select((s) => s.animateSymbols)) ?? true;
        return Semantics(
          button: true,
          label:
              '${item.labelAm}${item.labelEn != null ? ', ${item.labelEn}' : ''}',
          child: widget.delayMs <= 0
              ? Material(
                  color: tileColor,
                  shape: shape,
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => _triggerSelect(animateSymbols),
                    onLongPress: item.hasRelated
                        ? () {
                            HapticFeedback.mediumImpact();
                            showRelatedFormsDialog(context, ref, item);
                          }
                        : null,
                    child: body,
                  ),
                )
              : Listener(
                  onPointerDown: (e) => _down(e, animateSymbols),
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
      },
    );
  }
}
