import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models.dart';
import '../providers.dart';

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

    return Scaffold(
      backgroundColor: isDark ? Colors.black : const Color(0xFFF9F9FB),
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        elevation: 1,
        title: const Text(
          'የአማርኛ AAC ማስተካከያ',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        actions: [
          // Always visible Skip button
          Padding(
            padding: const EdgeInsets.only(right: 8.0),
            child: TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: isDark ? Colors.amberAccent : const Color(0xFF1565C0),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              ),
              icon: const Icon(Icons.fast_forward_rounded, size: 20),
              label: const Text(
                'ዝለል: አጠቃላይ ሰሌዳ ተጠቀም (Skip)',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
              onPressed: () => _finishOnboarding(skipToGeneral: true),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Progress Indicator
            LinearProgressIndicator(
              value: (_currentStep + 1) / 4,
              backgroundColor: isDark ? Colors.grey.shade900 : Colors.grey.shade200,
              valueColor: AlwaysStoppedAnimation<Color>(
                isDark ? Colors.white : const Color(0xFF1E88E5),
              ),
              minHeight: 6,
            ),

            Expanded(
              child: PageView(
                controller: _pageController,
                physics: const NeverScrollableScrollPhysics(),
                onPageChanged: (page) => setState(() => _currentStep = page),
                children: [
                  _buildStep1WhoWillUse(isDark),
                  _buildStep2CommunicationLevel(isDark),
                  _buildStep3Accessibility(isDark),
                  _buildStep4ReviewAndStart(isDark),
                ],
              ),
            ),

            // Navigation Bottom Bar
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1A1A1A) : Colors.white,
                border: Border(
                  top: BorderSide(
                    color: isDark ? Colors.white24 : Colors.grey.shade300,
                  ),
                ),
              ),
              child: Row(
                children: [
                  if (_currentStep > 0)
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(120, 50),
                        side: BorderSide(
                          color: isDark ? Colors.white70 : Colors.grey.shade400,
                        ),
                        foregroundColor: isDark ? Colors.white : Colors.black87,
                      ),
                      icon: const Icon(Icons.arrow_back),
                      label: const Text('ተመለስ (Back)'),
                      onPressed: _goToPrevious,
                    )
                  else
                    const SizedBox(width: 120),
                  const Spacer(),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(160, 52),
                      backgroundColor:
                          isDark ? Colors.white : const Color(0xFF1E88E5),
                      foregroundColor: isDark ? Colors.black : Colors.white,
                      elevation: 2,
                    ),
                    icon: Icon(
                      _currentStep == 3
                          ? Icons.check_circle_outline
                          : Icons.arrow_forward,
                    ),
                    label: Text(
                      _currentStep == 3
                          ? 'ጀምር (Start Communicating)'
                          : 'ቀጣይ (Next)',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    onPressed: _goToNext,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // STEP 1: Who will use this?
  Widget _buildStep1WhoWillUse(bool isDark) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'ደረጃ 1፡ ማን ይጠቀምበታል?',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          Text(
            'ተጠቃሚውን በመምረጥ የተመቻቸ የቃላት ዝርዝርና የአዝራር መጠን ያግኙ (Choose who will use this AAC board):',
            style: TextStyle(
              fontSize: 14,
              color: isDark ? Colors.grey.shade400 : Colors.grey.shade700,
            ),
          ),
          const SizedBox(height: 20),
          ...ProfilePreset.allPresets.map((preset) {
            final isSelected = _selectedProfileId == preset.id;
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _SelectionCard(
                isSelected: isSelected,
                isDark: isDark,
                icon: _getPresetIcon(preset.type),
                title: preset.nameAm,
                subtitle: preset.descriptionAm,
                badge: preset.nameEn,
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
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'ደረጃ 2፡ የመግባቢያ ደረጃ',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          Text(
            'የሰሌዳውን የአዝራር ብዛትና የቃላት አደረጃጀት ይምረጡ (Select communication density):',
            style: TextStyle(
              fontSize: 14,
              color: isDark ? Colors.grey.shade400 : Colors.grey.shade700,
            ),
          ),
          const SizedBox(height: 20),
          _SelectionCard(
            isSelected: _selectedLayoutMode == 'basic',
            isDark: isDark,
            icon: Icons.dashboard_outlined,
            title: 'መሠረታዊ ደረጃ (Basic Board)',
            subtitle:
                'ትላልቅ አዝራሮች፣ አነስተኛ የንጣፍ ብዛት፤ ለጀማሪዎችና ለቀላል ንክኪ ተስማሚ',
            badge: '3-4 Columns / Larger Tiles',
            onTap: () => setState(() => _selectedLayoutMode = 'basic'),
          ),
          const SizedBox(height: 12),
          _SelectionCard(
            isSelected: _selectedLayoutMode == 'advanced',
            isDark: isDark,
            icon: Icons.grid_view_rounded,
            title: 'ከፍተኛ ደረጃ (Advanced Board)',
            subtitle:
                'ሙሉ የቃላት ሰሌዳ፣ ዓረፍተ ነገር መገንቢያና የተሟላ የቃላት ዝርዝር',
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
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'ደረጃ 3፡ የማሳያና የንክኪ ተደራሽነት',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          Text(
            'ለተጠቃሚው ምቹ የሆነ የፊደል መጠንና የንክኪ ፍጥነት ያዘጋጁ (Accessibility and Motor settings):',
            style: TextStyle(
              fontSize: 14,
              color: isDark ? Colors.grey.shade400 : Colors.grey.shade700,
            ),
          ),
          const SizedBox(height: 20),

          // Text Size Options
          Text(
            'የፊደል መጠን (Text Size):',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 16,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
          const SizedBox(height: 8),
          SegmentedButton<int>(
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
          const SizedBox(height: 24),

          // High Contrast Option
          Material(
            color: isDark ? const Color(0xFF262626) : Colors.grey.shade100,
            borderRadius: BorderRadius.circular(12),
            child: SwitchListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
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
          const SizedBox(height: 16),

          // Touch Delay Option
          Material(
            color: isDark ? const Color(0xFF262626) : Colors.grey.shade100,
            borderRadius: BorderRadius.circular(12),
            child: SwitchListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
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
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'ደረጃ 4፡ ዝግጁ ነው!',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          Text(
            'የተመረጡት ቅንብሮች ማጠቃለያ (Summary of your communication profile):',
            style: TextStyle(
              fontSize: 14,
              color: isDark ? Colors.grey.shade400 : Colors.grey.shade700,
            ),
          ),
          const SizedBox(height: 20),

          // Summary Card
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF222222) : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark ? Colors.white38 : const Color(0xFF1E88E5),
                width: 2,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 28,
                      backgroundColor:
                          isDark ? Colors.white24 : const Color(0xFFE3F2FD),
                      child: Icon(
                        _getPresetIcon(preset.type),
                        size: 32,
                        color: isDark ? Colors.white : const Color(0xFF1565C0),
                      ),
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
                              color: isDark
                                  ? Colors.grey.shade400
                                  : Colors.grey.shade700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const Divider(height: 32),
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
          const SizedBox(height: 30),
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
            color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
          ),
        ),
        Text(
          value,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
        ),
      ],
    );
  }

  IconData _getPresetIcon(ProfileType type) {
    switch (type) {
      case ProfileType.child:
        return Icons.child_care;
      case ProfileType.adult:
        return Icons.person;
      case ProfileType.olderAdult:
        return Icons.elderly;
      case ProfileType.general:
        return Icons.grid_view_rounded;
    }
  }
}

class _SelectionCard extends StatelessWidget {
  const _SelectionCard({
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
        ? (isDark ? Colors.white : const Color(0xFF1E88E5))
        : (isDark ? Colors.white24 : Colors.grey.shade300);

    final cardBg = isSelected
        ? (isDark
            ? const Color(0xFF2B2B2B)
            : const Color(0xFF1E88E5).withValues(alpha: 0.08))
        : (isDark ? const Color(0xFF1A1A1A) : Colors.white);

    return Material(
      color: cardBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: borderColor,
          width: isSelected ? 2.5 : 1.0,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: isSelected
                    ? (isDark ? Colors.white : const Color(0xFF1E88E5))
                    : (isDark ? Colors.white12 : Colors.grey.shade200),
                foregroundColor: isSelected
                    ? (isDark ? Colors.black : Colors.white)
                    : (isDark ? Colors.white70 : Colors.black87),
                child: Icon(icon, size: 28),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : Colors.black87,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.white12
                                : Colors.grey.shade100,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: isDark ? Colors.white24 : Colors.grey.shade300,
                            ),
                          ),
                          child: Text(
                            badge,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: isDark
                                  ? Colors.grey.shade300
                                  : Colors.grey.shade700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark
                            ? Colors.grey.shade400
                            : Colors.grey.shade600,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              if (isSelected) ...[
                const SizedBox(width: 8),
                Icon(
                  Icons.check_circle,
                  color: isDark ? Colors.white : const Color(0xFF1E88E5),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

