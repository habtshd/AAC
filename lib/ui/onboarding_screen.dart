import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models.dart';
import '../providers.dart';

/// Primary Brand Colors matching the reference design
class _OnboardingColors {
  static const Color primaryPurple = Color(0xFF5A32CB);
  static const Color primaryPurpleDark = Color(0xFF43229E);
  static const Color selectedBg = Color(0xFFF3EFFF);
  static const Color unselectedCardBorder = Color(0xFFECE9F6);
  static const Color progressTrack = Color(0xFFE4DCF9);
  static const Color textDark = Color(0xFF161033);
  static const Color textMuted = Color(0xFF6B6785);
  static const Color badgeBg = Color(0xFFF0EFF5);
  static const Color badgeSelectedBg = Color(0xFFE8E3FA);
  static const Color pageBg = Color(0xFFFAF9FD);
  static const Color waveAccent = Color(0xFFEDE9F9);
}

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentStep = 0;

  // Selected values during onboarding
  String _selectedProfileId = 'general';
  String _selectedLayoutMode = 'advanced';
  int _selectedTextSize = 0;
  bool _selectedHighContrast = false;
  int _selectedTouchDelayMs = 0;

  @override
  void initState() {
    super.initState();
    final currentSettings = ref.read(settingsProvider);
    _selectedProfileId = currentSettings.activeProfile;
    _selectedLayoutMode = currentSettings.layoutMode;
    _selectedTextSize = currentSettings.textSize;
    _selectedHighContrast = currentSettings.highContrast;
    _selectedTouchDelayMs = currentSettings.touchDelayMs;
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _applyPresetDefaults(String profileId) {
    final preset = ProfilePreset.fromId(profileId);
    setState(() {
      _selectedProfileId = preset.id;
      _selectedLayoutMode = preset.defaultLayoutMode;
      _selectedTextSize = preset.defaultTextSize;
      _selectedHighContrast = preset.defaultHighContrast;
      _selectedTouchDelayMs = preset.defaultTouchDelayMs;
    });
  }

  Future<void> _finishOnboarding({bool skipToGeneral = false}) async {
    HapticFeedback.mediumImpact();
    final notifier = ref.read(settingsProvider.notifier);

    if (skipToGeneral) {
      await notifier.setActiveProfile('general');
      await notifier.setOnboardingCompleted(true);
    } else {
      await notifier.setActiveProfile(_selectedProfileId);
      await notifier.setLayoutMode(_selectedLayoutMode);
      await notifier.setTextSize(_selectedTextSize);
      await notifier.setHighContrast(_selectedHighContrast);
      await notifier.setTouchDelay(_selectedTouchDelayMs);
      await notifier.setOnboardingCompleted(true);
    }
  }

  void _goToNext() {
    if (_currentStep < 3) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    } else {
      _finishOnboarding();
    }
  }

  void _goToPrevious() {
    if (_currentStep > 0) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark || _selectedHighContrast;
    final size = MediaQuery.sizeOf(context);
    final isLandscape = size.width > size.height;

    return Scaffold(
      backgroundColor: isDark ? Colors.black : _OnboardingColors.pageBg,
      body: Stack(
        children: [
          // Decorative background wave at bottom-left
          if (!isDark)
            Positioned(
              left: 0,
              bottom: 0,
              child: CustomPaint(
                size: Size(size.width * 0.45, size.height * 0.28),
                painter: const _BottomLeftWavePainter(),
              ),
            ),

          SafeArea(
            child: Column(
              children: [
                // Top Header Bar
                _buildHeader(isDark, isLandscape),

                // Rounded Pill Progress Indicator
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(100),
                    child: Container(
                      height: 6.5,
                      color: isDark ? Colors.grey.shade900 : _OnboardingColors.progressTrack,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(
                          widthFactor: (_currentStep + 1) / 4,
                          child: Container(
                            decoration: BoxDecoration(
                              color: isDark ? Colors.white : _OnboardingColors.primaryPurple,
                              borderRadius: BorderRadius.circular(100),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                // Wizard Steps Content
                Expanded(
                  child: PageView(
                    controller: _pageController,
                    physics: const NeverScrollableScrollPhysics(),
                    onPageChanged: (page) => setState(() => _currentStep = page),
                    children: [
                      _buildStep1WhoWillUse(isDark, isLandscape),
                      _buildStep2CommunicationLevel(isDark),
                      _buildStep3Accessibility(isDark),
                      _buildStep4ReviewAndStart(isDark),
                    ],
                  ),
                ),

                // Bottom Navigation Bar
                _buildBottomNavigation(isDark),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(bool isDark, bool isLandscape) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 6),
      child: Row(
        children: [
          // App Logo / Purple Badge
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: isDark ? Colors.white24 : _OnboardingColors.primaryPurple,
              borderRadius: BorderRadius.circular(11),
            ),
            child: const Center(
              child: _AccessibilityIcon(size: 22, color: Colors.white),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            'አማርኛ AAC ማተግበሪያ',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: isDark ? Colors.white : _OnboardingColors.textDark,
              letterSpacing: 0.2,
            ),
          ),
          const Spacer(),
          // Skip Link / Button
          Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => _finishOnboarding(skipToGeneral: true),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.keyboard_double_arrow_right_rounded,
                      size: 20,
                      color: isDark ? Colors.amberAccent : _OnboardingColors.primaryPurple,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      'ተሻገር: አጠቃላይ ሰሌዳ ተጠቀም (Skip)',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: isDark ? Colors.amberAccent : _OnboardingColors.primaryPurple,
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

  // STEP 1: Who will use this? (Exact match to reference design)
  Widget _buildStep1WhoWillUse(bool isDark, bool isLandscape) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Section: Title & Subtitle + Tablet Illustration
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ደረጃ 1፡ ማን ይጠቀምበታል?',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: isDark ? Colors.white : _OnboardingColors.textDark,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'በዚህ የAAC ሰሌዳ የሚጠቀመውን ተጠቃሚ ይምረጡ፡ (Choose who will use this AAC board):',
                      style: TextStyle(
                        fontSize: 13.5,
                        color: isDark ? Colors.grey.shade400 : _OnboardingColors.textMuted,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              // Decorative Tablet Illustration
              const _AacTabletIllustration(width: 175, height: 105),
            ],
          ),
          const SizedBox(height: 14),

          // Presets Cards List
          ...ProfilePreset.allPresets.map((preset) {
            final isSelected = _selectedProfileId == preset.id;
            return Padding(
              padding: const EdgeInsets.only(bottom: 11),
              child: _ProfileSelectionCard(
                preset: preset,
                isSelected: isSelected,
                isDark: isDark,
                onTap: () => _applyPresetDefaults(preset.id),
              ),
            );
          }),
        ],
      ),
    );
  }

  // STEP 2: Communication Level
  Widget _buildStep2CommunicationLevel(bool isDark) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'ደረጃ 2፡ የመግባቢያ ደረጃ',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: isDark ? Colors.white : _OnboardingColors.textDark,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'የሰሌዳውን የአዝራር ብዛትና የቃላት አደረጃጀት ይምረጡ (Select communication density):',
            style: TextStyle(
              fontSize: 13.5,
              color: isDark ? Colors.grey.shade400 : _OnboardingColors.textMuted,
            ),
          ),
          const SizedBox(height: 20),
          _GenericOptionCard(
            isSelected: _selectedLayoutMode == 'basic',
            isDark: isDark,
            icon: Icons.dashboard_rounded,
            title: 'መሠረታዊ ደረጃ (Basic Board)',
            subtitle: 'ትላልቅ አዝራሮች፣ አነስተኛ የንጣፍ ብዛት፤ ለጀማሪዎችና ለቀላል ንክኪ ተስማሚ',
            badge: '3-4 Columns / Larger Tiles',
            onTap: () => setState(() => _selectedLayoutMode = 'basic'),
          ),
          const SizedBox(height: 12),
          _GenericOptionCard(
            isSelected: _selectedLayoutMode == 'advanced',
            isDark: isDark,
            icon: Icons.grid_view_rounded,
            title: 'ከፍተኛ ደረጃ (Advanced Board)',
            subtitle: 'ሙሉ የቃላት ሰሌዳ፣ ዓረፍተ ነገር መገንቢያና የተሟላ የቃላት ዝርዝር',
            badge: '5-6 Columns / Full Core',
            onTap: () => setState(() => _selectedLayoutMode = 'advanced'),
          ),
        ],
      ),
    );
  }

  // STEP 3: Accessibility & Motor Settings
  Widget _buildStep3Accessibility(bool isDark) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'ደረጃ 3፡ የማሳያና የንክኪ ተደራሽነት',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: isDark ? Colors.white : _OnboardingColors.textDark,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'ለተጠቃሚው ምቹ የሆነ የፊደል መጠንና የንክኪ ፍጥነት ያዘጋጁ (Accessibility and Motor settings):',
            style: TextStyle(
              fontSize: 13.5,
              color: isDark ? Colors.grey.shade400 : _OnboardingColors.textMuted,
            ),
          ),
          const SizedBox(height: 20),

          // Text Size Options
          Text(
            'የፊደል መጠን (Text Size):',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 16,
              color: isDark ? Colors.white : _OnboardingColors.textDark,
            ),
          ),
          const SizedBox(height: 10),
          SegmentedButton<int>(
            style: SegmentedButton.styleFrom(
              selectedBackgroundColor:
                  isDark ? Colors.white24 : _OnboardingColors.primaryPurple,
              selectedForegroundColor: Colors.white,
              backgroundColor: isDark ? const Color(0xFF1F1D2B) : Colors.white,
              side: BorderSide(
                color: isDark ? Colors.white24 : _OnboardingColors.unselectedCardBorder,
              ),
            ),
            segments: const [
              ButtonSegment(value: 0, label: Text('መደበኛ\n(Normal)')),
              ButtonSegment(value: 1, label: Text('ትልቅ\n(Large)')),
              ButtonSegment(value: 2, label: Text('በጣም ትልቅ\n(X-Large)')),
            ],
            selected: {_selectedTextSize},
            onSelectionChanged: (val) {
              setState(() => _selectedTextSize = val.first);
            },
          ),
          const SizedBox(height: 20),

          // High Contrast Option
          Material(
            color: isDark ? const Color(0xFF1F1D2B) : Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: isDark ? Colors.white24 : _OnboardingColors.unselectedCardBorder,
                width: 1.5,
              ),
            ),
            child: SwitchListTile(
              activeTrackColor: _OnboardingColors.primaryPurple,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              title: const Text(
                'ከፍተኛ ንፅፅር (High Contrast Mode)',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: const Text(
                'ጥቁር ጀርባና ደማቅ ድንበሮች ለእይታ ድጋፍ (Black background with prominent colored borders)',
              ),
              value: _selectedHighContrast,
              onChanged: (v) => setState(() => _selectedHighContrast = v),
            ),
          ),
          const SizedBox(height: 14),

          // Touch Delay Option
          Material(
            color: isDark ? const Color(0xFF1F1D2B) : Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: isDark ? Colors.white24 : _OnboardingColors.unselectedCardBorder,
                width: 1.5,
              ),
            ),
            child: SwitchListTile(
              activeTrackColor: _OnboardingColors.primaryPurple,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              title: const Text(
                'የጣት መንቀጥቀጥ መከላከያ (Hold-to-Select)',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: const Text(
                'ያለፈቃድ የሚነኩ ንክኪዎችን ለመከላከል ለ200 ሚሊሰከንድ ተጭኖ መቆየት (200ms hold delay)',
              ),
              value: _selectedTouchDelayMs > 0,
              onChanged: (v) => setState(() => _selectedTouchDelayMs = v ? 200 : 0),
            ),
          ),
        ],
      ),
    );
  }

  // STEP 4: Review & Start
  Widget _buildStep4ReviewAndStart(bool isDark) {
    final preset = ProfilePreset.fromId(_selectedProfileId);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'ደረጃ 4፡ ዝግጁ ነው!',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: isDark ? Colors.white : _OnboardingColors.textDark,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'የተመረጡት ቅንብሮች ማጠቃለያ (Summary of your communication profile):',
            style: TextStyle(
              fontSize: 13.5,
              color: isDark ? Colors.grey.shade400 : _OnboardingColors.textMuted,
            ),
          ),
          const SizedBox(height: 18),

          // Summary Card
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1F1D2B) : Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: isDark ? Colors.white38 : _OnboardingColors.primaryPurple,
                width: 2,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    _ProfileAvatar(
                      type: preset.type,
                      isSelected: true,
                      isDark: isDark,
                      size: 52,
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            preset.nameAm,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            preset.descriptionAm,
                            style: TextStyle(
                              fontSize: 13,
                              color: isDark ? Colors.grey.shade400 : _OnboardingColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const Divider(height: 28),
                _buildSummaryRow(
                  'የሰሌዳ አቀማመጥ',
                  _selectedLayoutMode == 'basic'
                      ? 'መሠረታዊ (Basic)'
                      : 'ከፍተኛ (Advanced)',
                  isDark,
                ),
                const SizedBox(height: 10),
                _buildSummaryRow(
                  'የፊደል መጠን',
                  _selectedTextSize == 0
                      ? 'መደበኛ (Normal)'
                      : _selectedTextSize == 1
                          ? 'ትልቅ (Large)'
                          : 'በጣም ትልቅ (Extra Large)',
                  isDark,
                ),
                const SizedBox(height: 10),
                _buildSummaryRow(
                  'ከፍተኛ ንፅፅር',
                  _selectedHighContrast ? 'በርቷል (On)' : 'ጠፍቷል (Off)',
                  isDark,
                ),
                const SizedBox(height: 10),
                _buildSummaryRow(
                  'የንክኪ መዘግየት',
                  _selectedTouchDelayMs > 0
                      ? '$_selectedTouchDelayMs ms'
                      : 'ፈጣን (Immediate)',
                  isDark,
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const Center(
            child: Text(
              'እነዚህን ቅንብሮች በማንኛውም ጊዜ በቅንብሮች (Settings) ገጽ መቀየር ይችላሉ።',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: Colors.grey),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryRow(String label, String value, bool isDark) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 14,
            color: isDark ? Colors.grey.shade400 : _OnboardingColors.textMuted,
          ),
        ),
        Text(
          value,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
        ),
      ],
    );
  }

  // Bottom Navigation Bar
  Widget _buildBottomNavigation(bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF181622) : Colors.transparent,
      ),
      child: Row(
        children: [
          if (_currentStep > 0)
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(124, 48),
                shape: const StadiumBorder(),
                side: BorderSide(
                  color: isDark ? Colors.white38 : const Color(0xFFD6D0EE),
                  width: 1.5,
                ),
                foregroundColor: isDark ? Colors.white : _OnboardingColors.primaryPurple,
              ),
              icon: const Icon(Icons.arrow_back_rounded, size: 18),
              label: const Text(
                'ተመለስ (Back)',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              onPressed: _goToPrevious,
            )
          else
            const SizedBox(width: 120),
          const Spacer(),
          // Next / Start Button (prominent purple pill)
          Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(28),
            child: InkWell(
              borderRadius: BorderRadius.circular(28),
              onTap: _goToNext,
              child: Ink(
                decoration: BoxDecoration(
                  color: isDark ? Colors.white : _OnboardingColors.primaryPurple,
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: [
                    BoxShadow(
                      color: _OnboardingColors.primaryPurple.withValues(alpha: 0.35),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 13),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _currentStep == 3
                            ? Icons.check_circle_rounded
                            : Icons.arrow_forward_rounded,
                        color: isDark ? Colors.black : Colors.white,
                        size: 19,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _currentStep == 3
                            ? 'ጀምር (Start Communicating)'
                            : 'ቀጣይ (Next)',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.black : Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// PROFILE SELECTION CARD (Step 1)
// ============================================================================
class _ProfileSelectionCard extends StatelessWidget {
  const _ProfileSelectionCard({
    required this.preset,
    required this.isSelected,
    required this.isDark,
    required this.onTap,
  });

  final ProfilePreset preset;
  final bool isSelected;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final borderColor = isSelected
        ? (isDark ? Colors.white : _OnboardingColors.primaryPurple)
        : (isDark ? Colors.white24 : _OnboardingColors.unselectedCardBorder);

    final cardBg = isSelected
        ? (isDark ? const Color(0xFF262338) : _OnboardingColors.selectedBg)
        : (isDark ? const Color(0xFF1F1D2B) : Colors.white);

    return Material(
      color: cardBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: borderColor,
          width: isSelected ? 2.0 : 1.4,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              // Avatar / Icon
              _ProfileAvatar(
                type: preset.type,
                isSelected: isSelected,
                isDark: isDark,
                size: 46,
              ),
              const SizedBox(width: 14),

              // Title and Subtitle
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      preset.nameAm,
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: isDark ? Colors.white : _OnboardingColors.textDark,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      preset.descriptionAm,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: isDark ? Colors.grey.shade400 : _OnboardingColors.textMuted,
                        height: 1.25,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),

              // English Badge Pill
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: isSelected
                      ? (isDark ? Colors.white12 : _OnboardingColors.badgeSelectedBg)
                      : (isDark ? Colors.white10 : _OnboardingColors.badgeBg),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  preset.nameEn,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: isSelected
                        ? (isDark ? Colors.white : _OnboardingColors.primaryPurpleDark)
                        : (isDark ? Colors.grey.shade300 : _OnboardingColors.textMuted),
                  ),
                ),
              ),

              // Checkmark Circle Indicator (visible on selected)
              if (isSelected) ...[
                const SizedBox(width: 10),
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white : _OnboardingColors.primaryPurple,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.check_rounded,
                    size: 16,
                    color: isDark ? Colors.black : Colors.white,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// GENERIC SELECTION CARD (Steps 2-3)
// ============================================================================
class _GenericOptionCard extends StatelessWidget {
  const _GenericOptionCard({
    required this.isSelected,
    required this.isDark,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.badge,
    required this.onTap,
  });

  final bool isSelected;
  final bool isDark;
  final IconData icon;
  final String title;
  final String subtitle;
  final String badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final borderColor = isSelected
        ? (isDark ? Colors.white : _OnboardingColors.primaryPurple)
        : (isDark ? Colors.white24 : _OnboardingColors.unselectedCardBorder);

    final cardBg = isSelected
        ? (isDark ? const Color(0xFF262338) : _OnboardingColors.selectedBg)
        : (isDark ? const Color(0xFF1F1D2B) : Colors.white);

    return Material(
      color: cardBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: borderColor,
          width: isSelected ? 2.0 : 1.4,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: isSelected
                      ? (isDark ? Colors.white : _OnboardingColors.primaryPurple)
                      : (isDark ? Colors.white12 : const Color(0xFFEDE9F9)),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  icon,
                  size: 24,
                  color: isSelected
                      ? (isDark ? Colors.black : Colors.white)
                      : (isDark ? Colors.white70 : _OnboardingColors.primaryPurple),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: isDark ? Colors.white : _OnboardingColors.textDark,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: isDark ? Colors.grey.shade400 : _OnboardingColors.textMuted,
                        height: 1.25,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: isSelected
                      ? (isDark ? Colors.white12 : _OnboardingColors.badgeSelectedBg)
                      : (isDark ? Colors.white10 : _OnboardingColors.badgeBg),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  badge,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: isSelected
                        ? (isDark ? Colors.white : _OnboardingColors.primaryPurpleDark)
                        : (isDark ? Colors.grey.shade300 : _OnboardingColors.textMuted),
                  ),
                ),
              ),
              if (isSelected) ...[
                const SizedBox(width: 10),
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white : _OnboardingColors.primaryPurple,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.check_rounded,
                    size: 16,
                    color: isDark ? Colors.black : Colors.white,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// PROFILE AVATARS (Matching Exact Screenshot)
// ============================================================================
class _ProfileAvatar extends StatelessWidget {
  const _ProfileAvatar({
    required this.type,
    required this.isSelected,
    required this.isDark,
    this.size = 46,
  });

  final ProfileType type;
  final bool isSelected;
  final bool isDark;
  final double size;

  @override
  Widget build(BuildContext context) {
    switch (type) {
      case ProfileType.general:
        return Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: isDark ? Colors.white24 : _OnboardingColors.primaryPurple,
            borderRadius: BorderRadius.circular(13),
          ),
          child: const Center(
            child: Icon(
              Icons.grid_view_rounded,
              color: Colors.white,
              size: 26,
            ),
          ),
        );

      case ProfileType.child:
        return Container(
          width: size,
          height: size,
          decoration: const BoxDecoration(
            color: Color(0xFFFEF3E2),
            shape: BoxShape.circle,
          ),
          clipBehavior: Clip.antiAlias,
          child: CustomPaint(
            size: Size(size, size),
            painter: const _ChildAvatarPainter(),
          ),
        );

      case ProfileType.adult:
        return Container(
          width: size,
          height: size,
          decoration: const BoxDecoration(
            color: Color(0xFFE8EEF8),
            shape: BoxShape.circle,
          ),
          clipBehavior: Clip.antiAlias,
          child: CustomPaint(
            size: Size(size, size),
            painter: const _AdultAvatarPainter(),
          ),
        );

      case ProfileType.olderAdult:
        return Container(
          width: size,
          height: size,
          decoration: const BoxDecoration(
            color: Color(0xFFE3F2FD),
            shape: BoxShape.circle,
          ),
          clipBehavior: Clip.antiAlias,
          child: CustomPaint(
            size: Size(size, size),
            painter: const _OlderAdultAvatarPainter(),
          ),
        );
    }
  }
}

// ----------------------------------------------------------------------------
// VECTOR PAINTERS FOR AVATARS (Exact Illustration Matches)
// ----------------------------------------------------------------------------

/// Smiling boy with curly hair and yellow shirt
class _ChildAvatarPainter extends CustomPainter {
  const _ChildAvatarPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w * 0.5;

    // Yellow shirt collar / shoulders
    final shirtPaint = Paint()..color = const Color(0xFFFFC107);
    final shirtPath = Path()
      ..moveTo(cx - w * 0.42, h)
      ..quadraticBezierTo(cx - w * 0.25, h * 0.72, cx, h * 0.75)
      ..quadraticBezierTo(cx + w * 0.25, h * 0.72, cx + w * 0.42, h)
      ..close();
    canvas.drawPath(shirtPath, shirtPaint);

    // Neck
    final skinPaint = Paint()..color = const Color(0xFFB57C58);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx, h * 0.70), width: w * 0.22, height: h * 0.18),
        const Radius.circular(4),
      ),
      skinPaint,
    );

    // Ears
    canvas.drawCircle(Offset(cx - w * 0.25, h * 0.50), w * 0.08, skinPaint);
    canvas.drawCircle(Offset(cx + w * 0.25, h * 0.50), w * 0.08, skinPaint);

    // Head / Face
    canvas.drawCircle(Offset(cx, h * 0.48), w * 0.25, skinPaint);

    // Rosy Cheeks
    final cheekPaint = Paint()..color = const Color(0x33FF5722);
    canvas.drawCircle(Offset(cx - w * 0.14, h * 0.53), w * 0.06, cheekPaint);
    canvas.drawCircle(Offset(cx + w * 0.14, h * 0.53), w * 0.06, cheekPaint);

    // Eyes
    final eyePaint = Paint()..color = const Color(0xFF261911);
    canvas.drawCircle(Offset(cx - w * 0.09, h * 0.46), w * 0.038, eyePaint);
    canvas.drawCircle(Offset(cx + w * 0.09, h * 0.46), w * 0.038, eyePaint);

    // Cheerful Smile
    final smilePaint = Paint()
      ..color = const Color(0xFF261911)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    final smilePath = Path()
      ..moveTo(cx - w * 0.09, h * 0.55)
      ..quadraticBezierTo(cx, h * 0.63, cx + w * 0.09, h * 0.55);
    canvas.drawPath(smilePath, smilePaint);

    // Curly Hair puffs on top
    final hairPaint = Paint()..color = const Color(0xFF2A1B12);
    final hairOffsets = [
      Offset(cx - w * 0.20, h * 0.36),
      Offset(cx - w * 0.12, h * 0.27),
      Offset(cx, h * 0.23),
      Offset(cx + w * 0.12, h * 0.27),
      Offset(cx + w * 0.20, h * 0.36),
      Offset(cx - w * 0.06, h * 0.24),
      Offset(cx + w * 0.06, h * 0.24),
    ];
    for (final off in hairOffsets) {
      canvas.drawCircle(off, w * 0.11, hairPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Smiling young adult woman with dark hair and blue top
class _AdultAvatarPainter extends CustomPainter {
  const _AdultAvatarPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w * 0.5;

    // Dark hair background mass
    final hairPaint = Paint()..color = const Color(0xFF211D25);
    canvas.drawCircle(Offset(cx, h * 0.46), w * 0.32, hairPaint);

    // Blue scoop top
    final shirtPaint = Paint()..color = const Color(0xFF3F51B5);
    final shirtPath = Path()
      ..moveTo(cx - w * 0.44, h)
      ..quadraticBezierTo(cx - w * 0.22, h * 0.74, cx, h * 0.77)
      ..quadraticBezierTo(cx + w * 0.22, h * 0.74, cx + w * 0.44, h)
      ..close();
    canvas.drawPath(shirtPath, shirtPaint);

    // Neck
    final skinPaint = Paint()..color = const Color(0xFF9E6543);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx, h * 0.68), width: w * 0.20, height: h * 0.18),
        const Radius.circular(4),
      ),
      skinPaint,
    );

    // Head / Oval face
    final faceRect = Rect.fromCenter(
      center: Offset(cx, h * 0.48),
      width: w * 0.44,
      height: h * 0.48,
    );
    canvas.drawOval(faceRect, skinPaint);

    // Hair framing forehead & sides
    final bangsPath = Path()
      ..moveTo(cx - w * 0.22, h * 0.44)
      ..quadraticBezierTo(cx - w * 0.08, h * 0.32, cx, h * 0.36)
      ..quadraticBezierTo(cx + w * 0.16, h * 0.30, cx + w * 0.22, h * 0.44)
      ..quadraticBezierTo(cx + w * 0.18, h * 0.20, cx, h * 0.22)
      ..quadraticBezierTo(cx - w * 0.18, h * 0.20, cx - w * 0.22, h * 0.44)
      ..close();
    canvas.drawPath(bangsPath, hairPaint);

    // Eyes
    final eyePaint = Paint()..color = const Color(0xFF211D25);
    canvas.drawCircle(Offset(cx - w * 0.09, h * 0.48), w * 0.034, eyePaint);
    canvas.drawCircle(Offset(cx + w * 0.09, h * 0.48), w * 0.034, eyePaint);

    // Soft smile
    final smilePaint = Paint()
      ..color = const Color(0xFF211D25)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    final smilePath = Path()
      ..moveTo(cx - w * 0.08, h * 0.58)
      ..quadraticBezierTo(cx, h * 0.65, cx + w * 0.08, h * 0.58);
    canvas.drawPath(smilePath, smilePaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Elderly man with white curly hair, glasses, beard, brown sweater
class _OlderAdultAvatarPainter extends CustomPainter {
  const _OlderAdultAvatarPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w * 0.5;

    // Brown sweater / top
    final sweaterPaint = Paint()..color = const Color(0xFF8D6E63);
    final sweaterPath = Path()
      ..moveTo(cx - w * 0.44, h)
      ..quadraticBezierTo(cx - w * 0.25, h * 0.74, cx, h * 0.77)
      ..quadraticBezierTo(cx + w * 0.25, h * 0.74, cx + w * 0.44, h)
      ..close();
    canvas.drawPath(sweaterPath, sweaterPaint);

    // White shirt collar peek
    final collarPaint = Paint()..color = const Color(0xFFF5F5F5);
    final collarPath = Path()
      ..moveTo(cx - w * 0.12, h * 0.77)
      ..lineTo(cx, h * 0.84)
      ..lineTo(cx + w * 0.12, h * 0.77)
      ..close();
    canvas.drawPath(collarPath, collarPaint);

    // Head / Face
    final skinPaint = Paint()..color = const Color(0xFFA6714E);
    canvas.drawCircle(Offset(cx, h * 0.48), w * 0.24, skinPaint);

    // White curly hair puffs
    final hairPaint = Paint()..color = const Color(0xFFF0F0F2);
    final hairOffsets = [
      Offset(cx - w * 0.22, h * 0.40),
      Offset(cx - w * 0.18, h * 0.30),
      Offset(cx - w * 0.09, h * 0.24),
      Offset(cx, h * 0.22),
      Offset(cx + w * 0.09, h * 0.24),
      Offset(cx + w * 0.18, h * 0.30),
      Offset(cx + w * 0.22, h * 0.40),
    ];
    for (final off in hairOffsets) {
      canvas.drawCircle(off, w * 0.095, hairPaint);
    }

    // Glasses
    final glassesPaint = Paint()
      ..color = const Color(0xFF4E342E)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    canvas.drawCircle(Offset(cx - w * 0.10, h * 0.47), w * 0.075, glassesPaint);
    canvas.drawCircle(Offset(cx + w * 0.10, h * 0.47), w * 0.075, glassesPaint);
    // Bridge
    canvas.drawLine(
      Offset(cx - w * 0.025, h * 0.47),
      Offset(cx + w * 0.025, h * 0.47),
      glassesPaint,
    );

    // Eyes inside glasses
    final eyePaint = Paint()..color = const Color(0xFF261911);
    canvas.drawCircle(Offset(cx - w * 0.10, h * 0.47), w * 0.026, eyePaint);
    canvas.drawCircle(Offset(cx + w * 0.10, h * 0.47), w * 0.026, eyePaint);

    // White mustache & beard
    final beardPath = Path()
      ..moveTo(cx - w * 0.16, h * 0.56)
      ..quadraticBezierTo(cx, h * 0.52, cx + w * 0.16, h * 0.56)
      ..quadraticBezierTo(cx + w * 0.18, h * 0.68, cx, h * 0.74)
      ..quadraticBezierTo(cx - w * 0.18, h * 0.68, cx - w * 0.16, h * 0.56)
      ..close();
    canvas.drawPath(beardPath, hairPaint);

    // Smile inside beard
    final mouthPaint = Paint()
      ..color = const Color(0xFF5D4037)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(cx - w * 0.05, h * 0.62), Offset(cx + w * 0.05, h * 0.62), mouthPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ============================================================================
// DECORATIVE TABLET ILLUSTRATION (Exact match to reference UI)
// ============================================================================
class _AacTabletIllustration extends StatelessWidget {
  const _AacTabletIllustration({
    this.width = 175,
    this.height = 105,
  });

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Background soft lavender cloud blob
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: width * 0.90,
              height: height * 0.85,
              decoration: BoxDecoration(
                color: const Color(0xFFECE7FA),
                borderRadius: BorderRadius.circular(40),
              ),
            ),
          ),

          // Sparkle burst ticks (top-left)
          Positioned(
            left: width * 0.10,
            top: 2,
            child: const CustomPaint(
              size: Size(28, 28),
              painter: _SparklePainter(),
            ),
          ),

          // Decorative botanical leaves behind tablet (right)
          Positioned(
            right: 4,
            top: height * 0.14,
            child: const CustomPaint(
              size: Size(36, 44),
              painter: _BotanicalLeavesPainter(),
            ),
          ),

          // Tilted Tablet Stand & Device
          Positioned(
            left: width * 0.18,
            top: height * 0.08,
            child: Container(
              width: width * 0.66,
              height: height * 0.84,
              decoration: BoxDecoration(
                color: const Color(0xFF2E2752),
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF2E2752).withValues(alpha: 0.25),
                    blurRadius: 10,
                    offset: const Offset(3, 6),
                  ),
                ],
              ),
              padding: const EdgeInsets.all(5.5),
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(11),
                ),
                padding: const EdgeInsets.all(4.5),
                child: Column(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          // Tile 1: Photo / Mountains
                          Expanded(
                            child: Container(
                              margin: const EdgeInsets.all(2.5),
                              decoration: BoxDecoration(
                                color: const Color(0xFFBAE3FF),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Icon(
                                Icons.landscape_rounded,
                                size: 18,
                                color: Color(0xFF1E88E5),
                              ),
                            ),
                          ),
                          // Tile 2: Speech Bubble
                          Expanded(
                            child: Container(
                              margin: const EdgeInsets.all(2.5),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFB300),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Icon(
                                Icons.chat_bubble_rounded,
                                size: 17,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Row(
                        children: [
                          // Tile 3: Apple
                          Expanded(
                            child: Container(
                              margin: const EdgeInsets.all(2.5),
                              decoration: BoxDecoration(
                                color: const Color(0xFFC7EDC6),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Center(
                                child: _RedAppleVector(size: 17),
                              ),
                            ),
                          ),
                          // Tile 4: Play Button
                          Expanded(
                            child: Container(
                              margin: const EdgeInsets.all(2.5),
                              decoration: BoxDecoration(
                                color: const Color(0xFF90CAF9),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Icon(
                                Icons.play_arrow_rounded,
                                size: 20,
                                color: Colors.white,
                              ),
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
        ],
      ),
    );
  }
}

/// 3 radiating sparkle lines
class _SparklePainter extends CustomPainter {
  const _SparklePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF90CAF9)
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(const Offset(4, 20), const Offset(12, 14), paint);
    canvas.drawLine(const Offset(14, 4), const Offset(16, 12), paint);
    canvas.drawLine(const Offset(24, 8), const Offset(18, 16), paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Botanical leaves behind tablet
class _BotanicalLeavesPainter extends CustomPainter {
  const _BotanicalLeavesPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final leafPaint = Paint()..color = const Color(0xFFB5AAEA);
    final w = size.width;
    final h = size.height;

    // Leaf 1
    final path1 = Path()
      ..moveTo(0, h * 0.7)
      ..quadraticBezierTo(w * 0.4, h * 0.2, w, h * 0.1)
      ..quadraticBezierTo(w * 0.6, h * 0.7, 0, h * 0.7)
      ..close();
    canvas.drawPath(path1, leafPaint);

    // Leaf 2
    final path2 = Path()
      ..moveTo(0, h * 0.8)
      ..quadraticBezierTo(w * 0.7, h * 0.5, w * 0.9, h * 0.9)
      ..quadraticBezierTo(w * 0.4, h, 0, h * 0.8)
      ..close();
    canvas.drawPath(path2, leafPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Red Apple Vector icon for the bottom-left tile
class _RedAppleVector extends StatelessWidget {
  const _RedAppleVector({required this.size});
  final double size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size, size),
      painter: const _ApplePainter(),
    );
  }
}

class _ApplePainter extends CustomPainter {
  const _ApplePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w * 0.5;

    // Red Apple body
    final applePaint = Paint()..color = const Color(0xFFE53935);
    canvas.drawCircle(Offset(cx - w * 0.18, h * 0.55), w * 0.32, applePaint);
    canvas.drawCircle(Offset(cx + w * 0.18, h * 0.55), w * 0.32, applePaint);

    // Green leaf on top
    final leafPaint = Paint()..color = const Color(0xFF43A047);
    final leafPath = Path()
      ..moveTo(cx, h * 0.25)
      ..quadraticBezierTo(cx + w * 0.3, h * 0.12, cx + w * 0.25, h * 0.30)
      ..quadraticBezierTo(cx + w * 0.1, h * 0.35, cx, h * 0.25)
      ..close();
    canvas.drawPath(leafPath, leafPaint);

    // Stem
    final stemPaint = Paint()
      ..color = const Color(0xFF5D4037)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(cx, h * 0.32), Offset(cx - w * 0.08, h * 0.18), stemPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Accessibility icon matching the purple header badge
class _AccessibilityIcon extends StatelessWidget {
  const _AccessibilityIcon({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size, size),
      painter: _AccessibilityIconPainter(color),
    );
  }
}

class _AccessibilityIconPainter extends CustomPainter {
  _AccessibilityIconPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w * 0.5;

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    // Head
    canvas.drawCircle(Offset(cx, h * 0.28), w * 0.18, paint);

    // Arched Body with spread arms
    final bodyPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.18
      ..strokeCap = StrokeCap.round;

    final bodyPath = Path()
      ..moveTo(w * 0.18, h * 0.78)
      ..quadraticBezierTo(cx, h * 0.44, w * 0.82, h * 0.78);
    canvas.drawPath(bodyPath, bodyPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Bottom-left subtle decorative wave
class _BottomLeftWavePainter extends CustomPainter {
  const _BottomLeftWavePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = _OnboardingColors.waveAccent.withValues(alpha: 0.6);
    final w = size.width;
    final h = size.height;

    final path = Path()
      ..moveTo(0, h)
      ..lineTo(0, h * 0.4)
      ..cubicTo(w * 0.35, h * 0.3, w * 0.6, h * 0.8, w, h)
      ..close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
