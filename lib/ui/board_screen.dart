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
import '../services/trial_service.dart';
import 'contrast.dart';
import 'dedicated_mode_dialogs.dart';
import 'dialogs.dart';
import 'message_bar.dart';
import 'pro_subscription_page.dart';
import 'symbol_widget.dart';
import 'update_dialog.dart';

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
  Timer? _unlockHoldTimer;
  bool _isUnlockDialogOpen = false;
  bool _dedicatedActive = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _audioService = ref.read(audioServiceProvider);
    _audioService?.visualFeedbackNotifier.addListener(_onVisualFeedback);

    final initialSettings = ref.read(settingsProvider);
    final initialDedicated = ref.read(dedicatedModeProvider);
    _dedicatedActive = initialDedicated.isActive;
    DeviceControlService.applyOrientationPreference(initialSettings.orientationPreference);
    if (initialDedicated.isActive) {
      DeviceControlService.startKioskMode();
      DeviceControlService.setKeepScreenAwake(initialDedicated.keepScreenAwake);
    } else if (initialSettings.keepScreenAwake) {
      DeviceControlService.setKeepScreenAwake(true);
    }

    // Check for app updates in the background AFTER the home screen loads,
    // and at most once every 24 hours.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkUpdateAfterHomeLoaded();
    });
  }

  Future<void> _checkUpdateAfterHomeLoaded() async {
    if (!mounted) return;
    try {
      // Sync any unsynced registration or daily trial count to Neon PostgreSQL when online.
      unawaited(ref.read(syncServiceProvider).syncIfNeeded());
      final result =
          await ref.read(updateServiceProvider).checkForUpdateInBackground();
      if (!mounted) return;
      if (result.hasUpdate && result.updateInfo != null) {
        await showAppUpdateDialog(context, result.updateInfo!);
      }
    } catch (_) {
      // Safe no-op in minimal widget tests or offline environments.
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
          action: ref.read(dedicatedModeProvider).isActive
              ? null
              : SnackBarAction(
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
      ref.read(trialStateProvider.notifier).refreshTrialCheck();
      ref.read(syncServiceProvider).syncIfNeeded();
    } else if (state == AppLifecycleState.detached) {
      // Exiting application: restore device orientation and release wake lock
      DeviceControlService.restoreDeviceOrientation();
      DeviceControlService.setKeepScreenAwake(false);
    }
  }

  @override
  void dispose() {
    _unlockHoldTimer?.cancel();
    _audioService?.visualFeedbackNotifier.removeListener(_onVisualFeedback);
    WidgetsBinding.instance.removeObserver(this);
    DeviceControlService.restoreDeviceOrientation();
    if (!_dedicatedActive) {
      DeviceControlService.setKeepScreenAwake(false);
    }
    super.dispose();
  }

  void _startUnlockHoldTimer() {
    _unlockHoldTimer?.cancel();
    if (_isUnlockDialogOpen || !ref.read(dedicatedModeProvider).isActive) return;
    _unlockHoldTimer = Timer(const Duration(seconds: 5), () async {
      if (!mounted || _isUnlockDialogOpen || !ref.read(dedicatedModeProvider).isActive) {
        return;
      }
      _isUnlockDialogOpen = true;
      HapticFeedback.heavyImpact();
      try {
        await showDedicatedUnlockDialog(context, ref);
      } finally {
        _isUnlockDialogOpen = false;
      }
    });
  }

  void _cancelUnlockHoldTimer() {
    _unlockHoldTimer?.cancel();
    _unlockHoldTimer = null;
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
    final trialState = ref.watch(trialStateProvider);
    final dedicatedState = ref.watch(dedicatedModeProvider);
    _dedicatedActive = dedicatedState.isActive;
    final mediaQuery = MediaQuery.of(context);

    return PopScope(
      canPop: !dedicatedState.isActive,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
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
          backgroundColor: settings.highContrast
              ? Colors.black
              : const Color(0xFFF8FAFC),
          body: Stack(
            children: [
              SafeArea(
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

                      // Optional dismissible Amharic payment reminder when 3-month trial ends.
                      // Hidden in Dedicated Mode to minimize child distractions.
                      if (!dedicatedState.isActive &&
                          trialState.isTrialExpired &&
                          !trialState.reminderDismissed)
                  Container(
                    key: const Key('trial_expired_reminder_banner'),
                    width: double.infinity,
                    margin: const EdgeInsets.fromLTRB(8, 4, 8, 2),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF8E1),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFFFB300)),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.notifications_active_outlined,
                          color: Color(0xFFE65100),
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'የ2 ወር ነፃ የሙከራ ጊዜዎ አብቅቷል። ወርሃዊ ክፍያ ($kMonthlyFeeBirr ብር) በመፈጸም ይቀጥሉ። መሠረታዊ የመግባቢያ ባህሪያት ግን መስራታቸውን ይቀጥላሉ።',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF3E2723),
                            ),
                          ),
                        ),
                        TextButton(
                          key: const Key('dismiss_trial_reminder_button'),
                          onPressed: () =>
                              ref.read(trialStateProvider.notifier).dismissReminder(),
                          child: const Text(
                            'ዝጋ',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Color(0xFFE65100),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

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
            if (dedicatedState.isActive)
              Positioned(
                top: 0,
                right: 0,
                width: 52,
                height: 52,
                child: Listener(
                  key: const Key('dedicated_unlock_corner'),
                  behavior: HitTestBehavior.translucent,
                  onPointerDown: (_) => _startUnlockHoldTimer(),
                  onPointerUp: (_) => _cancelUnlockHoldTimer(),
                  onPointerCancel: (_) => _cancelUnlockHoldTimer(),
                  child: const SizedBox.expand(),
                ),
              ),
          ],
        ),
        floatingActionButton: (editMode && !dedicatedState.isActive)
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
    const greyColor = Color(0xFF455A64);

    return Semantics(
      button: true,
      label: 'ተመለስ, Back to home',
      child: Material(
        elevation: isHighContrast ? 0.0 : 3.0,
        shadowColor: Colors.black.withValues(alpha: 0.15),
        color: isHighContrast ? Colors.black : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: isHighContrast ? Colors.white : const Color(0xFF90A4AE),
            width: 2.0,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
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
                    fontFamily: 'NotoSansEthiopic',
                    color: isHighContrast ? Colors.white : const Color(0xFF263238),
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

    showMenu<int>(
      context: context,
      position: rect,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      items: subcats.map((sub) {
        final lang = ref.read(settingsProvider).resolvedLanguage;
        final primarySub = sub.primaryName(lang);
        final secondarySub = sub.secondaryName(lang);
        final isCurrent = sub.id == selectedSubId ||
            (selectedSubId == null && sub.slug == 'all');
        return PopupMenuItem<int>(
          value: sub.slug == 'all' ? -1 : sub.id,
          child: Row(
            children: [
              if (isCurrent)
                const Icon(Icons.check, size: 18, color: Color(0xFF1E88E5))
              else
                const SizedBox(width: 18),
              const SizedBox(width: 8),
              Text(
                primarySub,
                style: TextStyle(
                  fontWeight:
                      isCurrent ? FontWeight.bold : FontWeight.normal,
                  color: isCurrent ? const Color(0xFF1E88E5) : null,
                ),
              ),
              if (secondarySub != null) ...[
                const SizedBox(width: 6),
                Text(
                  '($secondarySub)',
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
    final lang = ref.watch(settingsProvider.select((s) => s.resolvedLanguage));
    final color = AccessibleAacColors.ensureAccessible(Color(category.color));
    final subcatsAsync = ref.watch(subcategoriesProvider(category.id));
    final subcats = subcatsAsync.valueOrNull ?? [];
    final selectedSubId = ref.watch(selectedSubcategoryProvider);
    final selectedSubItem =
        subcats.where((s) => s.id == selectedSubId).firstOrNull;
    final subcatText =
        (selectedSubItem != null && selectedSubItem.slug != 'all')
            ? selectedSubItem.primaryName(lang)
            : null;
    final primaryCat = category.primaryName(lang);
    final secondaryCat = category.secondaryName(lang);

    final ShapeBorder shape;
    final Color bgColor;
    final Color textColor;
    final double elevation;
    final Color shadowColor;

    if (isHighContrast) {
      bgColor = Colors.black;
      textColor = Colors.white;
      elevation = 0.0;
      shadowColor = Colors.transparent;
      shape = RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isSelected ? Colors.white : color,
          width: isSelected ? 3.5 : 2.0,
        ),
      );
    } else {
      if (isSelected) {
        bgColor = color;
        textColor = Colors.white;
        elevation = 4.0;
        shadowColor = color.withValues(alpha: 0.45);
        shape = RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: Colors.white.withValues(alpha: 0.5),
            width: 1.5,
          ),
        );
      } else {
        bgColor = Colors.white;
        textColor = color;
        elevation = 2.0;
        shadowColor = Colors.black.withValues(alpha: 0.08);
        shape = RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: color.withValues(alpha: 0.5),
            width: 1.8,
          ),
        );
      }
    }

    return Semantics(
      button: true,
      selected: isSelected,
      label: '$primaryCat${secondaryCat != null ? ', $secondaryCat' : ''}',
      child: Material(
        elevation: elevation,
        shadowColor: shadowColor,
        color: bgColor,
        shape: shape,
        clipBehavior: Clip.antiAlias,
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
                            ? '$primaryCat: $subcatText'
                            : primaryCat,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          fontFamily: 'NotoSansEthiopic',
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
                  if (secondaryCat != null && secondaryCat.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      secondaryCat,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: isHighContrast
                            ? (isSelected ? Colors.white : Colors.white70)
                            : (isSelected ? Colors.white.withValues(alpha: 0.9) : color.withValues(alpha: 0.85)),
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
    {'am': 'አዎ', 'en': 'Yes', 'om': 'Eeyyee', 'ti': 'እወ', 'slug': 'resp_yes', 'icon': Icons.thumb_up},
    {'am': 'አይ', 'en': 'No', 'om': 'Lakki', 'ti': 'ኣይፋል', 'slug': 'resp_no', 'icon': Icons.thumb_down},
    {'am': 'ነው', 'en': 'It is', 'om': 'Dha', 'ti': 'እዩ', 'slug': 'resp_is', 'icon': Icons.check},
    {'am': 'አይደለም', 'en': "It isn't", 'om': 'Miti', 'ti': 'ኣይኮነን', 'slug': 'resp_is_not', 'icon': Icons.close},
    {'am': 'እሺ', 'en': 'OK', 'om': 'Tole', 'ti': 'ሕራይ', 'slug': 'resp_ok', 'icon': Icons.done},
    {'am': 'ለምን', 'en': 'Why', 'om': 'Maaliif', 'ti': 'ስለምንታይ', 'slug': 'resp_why', 'icon': Icons.help_outline},
    {
      'am': 'እርዳኝ!',
      'en': 'Help!',
      'om': 'Na gargaaraa!',
      'ti': 'ሓግዙኒ!',
      'slug': 'emergency_help',
      'icon': Icons.warning_rounded,
      'isEmergency': true,
    },
    {
      'am': 'አመመኝ',
      'en': 'Pain',
      'om': 'Na dhukkube',
      'ti': 'ኣሕሚሙኒ',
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
      labelOm: 'Na gargaaraa!',
      labelTi: 'ሓግዙኒ!',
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
      slug: 'sick',
      labelAm: 'አመመኝ',
      labelEn: "I'm in pain",
      labelOm: 'Na dhukkube',
      labelTi: 'ኣሕሚሙኒ',
      ttsText: 'አመመኝ',
      audioPath: 'audio/am/sick.mp3',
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
    final isDedicated =
        ref.watch(dedicatedModeProvider.select((d) => d.isActive));
    final isPro =
        ref.watch(subscriptionProvider.select((s) => s.isPro));

    if (isVertical) {
      final showProTile = !isDedicated;
      return Container(
        color: settings.highContrast
            ? const Color(0xFF141414)
            : const Color(0xFFF1F5F9),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        child: ListView.separated(
          itemCount: _responses.length + (showProTile ? 1 : 0),
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (_, i) {
            if (showProTile && i == _responses.length) {
              return Material(
                key: const Key('sidebar_pro_button'),
                color: isPro
                    ? const Color(0xFFE8F5E9)
                    : const Color(0xFFF3E5F5),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                    color: isPro
                        ? const Color(0xFF2E7D32)
                        : const Color(0xFF7B1FA2),
                    width: 1.5,
                  ),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const ProSubscriptionPage(),
                      ),
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        vertical: 10, horizontal: 6),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.workspace_premium_rounded,
                          size: 22,
                          color: isPro
                              ? const Color(0xFF2E7D32)
                              : const Color(0xFF7B1FA2),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          isPro ? 'PRO ✓' : 'PRO',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: isPro
                                ? const Color(0xFF2E7D32)
                                : const Color(0xFF7B1FA2),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }
            final resp = _responses[i];
            final isEmergency = resp['isEmergency'] == true;
            final isPain = resp['isPain'] == true;

            return _ResponseTile(
              labelAm: resp['am'] as String,
              labelEn: resp['en'] as String,
              labelOm: resp['om'] as String?,
              labelTi: resp['ti'] as String?,
              language: settings.resolvedLanguage,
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
                    slug: resp['slug'] as String,
                    labelAm: resp['am'] as String,
                    labelEn: resp['en'] as String,
                    labelOm: resp['om'] as String?,
                    labelTi: resp['ti'] as String?,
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
            : const Color(0xFFF1F5F9),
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
              labelOm: resp['om'] as String?,
              labelTi: resp['ti'] as String?,
              language: settings.resolvedLanguage,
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
                    slug: resp['slug'] as String,
                    labelAm: resp['am'] as String,
                    labelEn: resp['en'] as String,
                    labelOm: resp['om'] as String?,
                    labelTi: resp['ti'] as String?,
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

class _ResponseTile extends StatefulWidget {
  const _ResponseTile({
    required this.labelAm,
    required this.labelEn,
    this.labelOm,
    this.labelTi,
    required this.slug,
    required this.icon,
    required this.isHighContrast,
    required this.onTap,
    this.language = 'am',
    this.isEmergency = false,
    this.isPain = false,
  });

  final String labelAm;
  final String labelEn;
  final String? labelOm;
  final String? labelTi;
  final String language;
  final String slug;
  final IconData icon;
  final bool isHighContrast;
  final VoidCallback onTap;
  final bool isEmergency;
  final bool isPain;

  @override
  State<_ResponseTile> createState() => _ResponseTileState();
}

class _ResponseTileState extends State<_ResponseTile> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final isHighContrast = widget.isHighContrast;
    final isEmergency = widget.isEmergency;
    final isPain = widget.isPain;
    final slug = widget.slug;

    final Color tileColor;
    final Color contentColor;
    final BorderSide borderSide;
    final double elevation;
    final Color shadowColor;

    if (isEmergency) {
      tileColor = isHighContrast ? const Color(0xFFB71C1C) : const Color(0xFFD32F2F);
      contentColor = Colors.white;
      borderSide = const BorderSide(color: Colors.white, width: 2.5);
      elevation = isHighContrast ? 0.0 : (_pressed ? 1.5 : 4.5);
      shadowColor = const Color(0xFFD32F2F).withValues(alpha: 0.5);
    } else if (isPain) {
      tileColor = isHighContrast ? const Color(0xFFE65100) : AccessibleAacColors.coreOrange;
      contentColor = Colors.white;
      borderSide = const BorderSide(color: Colors.white, width: 2.5);
      elevation = isHighContrast ? 0.0 : (_pressed ? 1.5 : 4.0);
      shadowColor = AccessibleAacColors.coreOrange.withValues(alpha: 0.5);
    } else if (isHighContrast) {
      tileColor = Colors.black;
      contentColor = Colors.white;
      borderSide = const BorderSide(color: Colors.white, width: 2.0);
      elevation = 0.0;
      shadowColor = Colors.transparent;
    } else {
      tileColor = Colors.white;
      elevation = _pressed ? 1.0 : 3.0;
      shadowColor = Colors.black.withValues(alpha: 0.12);

      final accentColor = switch (slug) {
        'resp_yes' => const Color(0xFF2E7D32),
        'resp_no' => const Color(0xFFC62828),
        'resp_is' => const Color(0xFF00897B),
        'resp_is_not' => const Color(0xFFEF6C00),
        'resp_ok' => const Color(0xFF1976D2),
        'resp_why' => const Color(0xFF7B1FA2),
        _ => const Color(0xFF455A64),
      };

      contentColor = accentColor;
      borderSide = BorderSide(color: accentColor, width: 2.0);
    }

    return Semantics(
      button: true,
      label: '${widget.labelAm}, ${widget.labelEn}',
      child: Material(
        elevation: elevation,
        shadowColor: shadowColor,
        color: tileColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: borderSide,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: widget.onTap,
          child: Container(
            constraints: const BoxConstraints(minWidth: 58, minHeight: 48),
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
                    width: 24,
                    height: 24,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => Icon(
                      widget.icon,
                      size: 22,
                      color: contentColor,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    switch (widget.language) {
                      'en' when widget.labelEn.isNotEmpty => widget.labelEn,
                      'om' when (widget.labelOm?.isNotEmpty ?? false) => widget.labelOm!,
                      'ti' when (widget.labelTi?.isNotEmpty ?? false) => widget.labelTi!,
                      _ => widget.labelAm,
                    },
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'NotoSansEthiopic',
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
                  language: settings.resolvedLanguage,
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
    this.language = 'am',
  });

  final Item item;
  final Category category;
  final Set<String> availableAssets;
  final int delayMs;
  final bool highContrast;
  final int textSize;
  final bool isAdvanced;
  final bool editMode;
  final String language;
  final VoidCallback onSelect;

  @override
  State<_ItemTile> createState() => _ItemTileState();
}

class _ItemTileState extends State<_ItemTile> {
  Timer? _timer;
  Offset? _start;
  bool _pressed = false;
  // ignore: unused_field
  int? _tapAnimId;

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
    final categoryColor = AccessibleAacColors.ensureAccessible(Color(widget.category.color));
    final isDark = widget.highContrast;

    final Color cardBg = isDark ? Colors.black : Colors.white;
    final ShapeBorder shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: isDark
          ? const BorderSide(color: Colors.white, width: 3.0)
          : (widget.editMode
              ? const BorderSide(color: Colors.orange, width: 2.8)
              : BorderSide(color: categoryColor, width: 2.2)),
    );

    final double elevation = isDark ? 0.0 : (_pressed ? 1.0 : 3.5);
    final Color shadowColor = isDark
        ? Colors.transparent
        : categoryColor.withValues(alpha: 0.22);

    final baseFontSize = widget.isAdvanced ? 16.0 : 20.0;
    final amharicFontSize = const [0.0, 3.5, 7.0][widget.textSize] + baseFontSize;
    final englishFontSize = (widget.isAdvanced ? 10.5 : 12.5) + widget.textSize * 1.5;

    final amharicColor = isDark ? Colors.white : const Color(0xFF1E293B);
    final englishColor = isDark ? Colors.white70 : const Color(0xFF64748B);

    final primaryLabel = item.primaryLabel(widget.language);
    final secondaryLabel = item.secondaryLabel(widget.language);

    final body = Stack(
      children: [
        Padding(
          padding: EdgeInsets.symmetric(
            horizontal: widget.isAdvanced ? 6 : 8,
            vertical: widget.isAdvanced ? 6 : 8,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Center(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final available = math.min(constraints.maxWidth, constraints.maxHeight);
                      final size = available.isFinite && available > 0
                          ? available
                          : (widget.isAdvanced ? 56.0 : 72.0);
                      return AacSymbol(
                        path: item.symbolPath,
                        slug: item.slug ?? 'item_${item.id}',
                        wordType: item.wordType,
                        categorySlug: widget.category.slug,
                        size: size,
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  primaryLabel,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: amharicColor,
                    fontSize: amharicFontSize,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'NotoSansEthiopic',
                  ),
                ),
              ),
              if (secondaryLabel != null && secondaryLabel.isNotEmpty) ...[
                const SizedBox(height: 1),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    secondaryLabel,
                    maxLines: 1,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: englishColor,
                      fontSize: englishFontSize,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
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
                label: 'View related forms for $primaryLabel',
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
            child: Material(
              elevation: 2.0,
              shape: const CircleBorder(),
              color: Colors.orange,
              child: Container(
                padding: const EdgeInsets.all(4),
                child: const Icon(
                  Icons.drag_indicator,
                  size: 14,
                  color: Colors.white,
                ),
              ),
            ),
          ),
      ],
    );

    return Semantics(
      button: true,
      label: '$primaryLabel${secondaryLabel != null ? ', $secondaryLabel' : ''}',
      child: widget.delayMs <= 0
          ? Material(
              elevation: elevation,
              shadowColor: shadowColor,
              color: cardBg,
              shape: shape,
              clipBehavior: Clip.antiAlias,
              child: Consumer(
                builder: (context, ref, _) => InkWell(
                  onTapDown: (_) => setState(() => _pressed = true),
                  onTapUp: (_) => setState(() => _pressed = false),
                  onTapCancel: () => setState(() => _pressed = false),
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
                opacity: _pressed ? 0.7 : 1.0,
                duration: const Duration(milliseconds: 100),
                child: Material(
                  elevation: elevation,
                  shadowColor: shadowColor,
                  color: cardBg,
                  shape: shape,
                  clipBehavior: Clip.antiAlias,
                  child: body,
                ),
              ),
            ),
    );
  }
}
