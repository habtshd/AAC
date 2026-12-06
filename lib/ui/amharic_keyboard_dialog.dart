import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models.dart';
import '../providers.dart';

/// Complete Ge'ez fidel families for both Amharic and Tigrigna (including ቐ/ቘ/ቈ/ኰ/ዀ/ጐ/ቨ/ኀ/ፀ).
const Map<String, List<String>> kEthiopicFidelMap = <String, List<String>>{
  'ሀ': ['ሀ', 'ሁ', 'ሂ', 'ሃ', 'ሄ', 'ህ', 'ሆ'],
  'ለ': ['ለ', 'ሉ', 'ሊ', 'ላ', 'ሌ', 'ል', 'ሎ', 'ሏ'],
  'ሐ': ['ሐ', 'ሑ', 'ሒ', 'ሓ', 'ሔ', 'ሕ', 'ሖ', 'ሗ'],
  'መ': ['መ', 'ሙ', 'ሚ', 'ማ', 'ሜ', 'ም', 'ሞ', 'ሟ'],
  'ሠ': ['ሠ', 'ሡ', 'ሢ', 'ሣ', 'ሤ', 'ሥ', 'ሦ', 'ሧ'],
  'ረ': ['ረ', 'ሩ', 'ሪ', 'ራ', 'ሬ', 'ር', 'ሮ', 'ሯ'],
  'ሰ': ['ሰ', 'ሱ', 'ሲ', 'ሳ', 'ሴ', 'ስ', 'ሶ', 'ሷ'],
  'ሸ': ['ሸ', 'ሹ', 'ሺ', 'ሻ', 'ሼ', 'ሽ', 'ሾ', 'ሿ'],
  'ቀ': ['ቀ', 'ቁ', 'ቂ', 'ቃ', 'ቄ', 'ቅ', 'ቆ'],
  'ቈ': ['ቈ', 'ቊ', 'ቋ', 'ቌ', 'ቍ'],
  'ቐ': ['ቐ', 'ቑ', 'ቒ', 'ቓ', 'ቔ', 'ቕ', 'ቖ'],
  'ቘ': ['ቘ', 'ቚ', 'ቛ', 'ቜ', 'ቝ'],
  'በ': ['በ', 'ቡ', 'ቢ', 'ባ', 'ቤ', 'ብ', 'ቦ', 'ቧ'],
  'ቨ': ['ቨ', 'ቩ', 'ቪ', 'ቫ', 'ቬ', 'ቭ', 'ቮ', 'ቯ'],
  'ተ': ['ተ', 'ቱ', 'ቲ', 'ታ', 'ቴ', 'ት', 'ቶ', 'ቷ'],
  'ቸ': ['ቸ', 'ቹ', 'ቺ', 'ቻ', 'ቼ', 'ች', 'ቾ', 'ቿ'],
  'ኀ': ['ኀ', 'ኁ', 'ኂ', 'ኃ', 'ኄ', 'ኅ', 'ኆ', 'ኋ'],
  'ነ': ['ነ', 'ኑ', 'ኒ', 'ና', 'ኔ', 'ን', 'ኖ', 'ኗ'],
  'ኘ': ['ኘ', 'ኙ', 'ኚ', 'ኛ', 'ኜ', 'ኝ', 'ኞ', 'ኟ'],
  'አ': ['አ', 'ኡ', 'ኢ', 'ኣ', 'ኤ', 'እ', 'ኦ'],
  'ከ': ['ከ', 'ኩ', 'ኪ', 'ካ', 'ኬ', 'ክ', 'ኮ'],
  'ኰ': ['ኰ', 'ኲ', 'ኳ', 'ኴ', 'ኵ'],
  'ኸ': ['ኸ', 'ኹ', 'ኺ', 'ኻ', 'ኼ', 'ኽ', 'ኾ'],
  'ዀ': ['ዀ', 'ዂ', 'ዃ', 'ዄ', 'ዅ'],
  'ወ': ['ወ', 'ዉ', 'ዊ', 'ዋ', 'ዌ', 'ው', 'ዎ'],
  'ዐ': ['ዐ', 'ዑ', 'ዒ', 'ዓ', 'ዔ', 'ዕ', 'ዖ'],
  'ዘ': ['ዘ', 'ዙ', 'ዚ', 'ዛ', 'ዜ', 'ዝ', 'ዞ', 'ዟ'],
  'ዠ': ['ዠ', 'ዡ', 'ዢ', 'ዣ', 'ዤ', 'ዥ', 'ዦ', 'ዧ'],
  'የ': ['የ', 'ዩ', 'ዪ', 'ያ', 'ዬ', 'ይ', 'ዮ'],
  'ደ': ['ደ', 'ዱ', 'ዲ', 'ዳ', 'ዴ', 'ድ', 'ዶ', 'ዷ'],
  'ጀ': ['ጀ', 'ጁ', 'ጂ', 'ጃ', 'ጄ', 'ጅ', 'ጆ', 'ጇ'],
  'ገ': ['ገ', 'ጉ', 'ጊ', 'ጋ', 'ጌ', 'ግ', 'ጎ'],
  'ጐ': ['ጐ', 'ጒ', 'ጓ', 'ጔ', 'ጕ'],
  'ጠ': ['ጠ', 'ጡ', 'ጢ', 'ጣ', 'ጤ', 'ጥ', 'ጦ', 'ጧ'],
  'ጨ': ['ጨ', 'ጩ', 'ጪ', 'ጫ', 'ጬ', 'ጭ', 'ጮ', 'ጯ'],
  'ጰ': ['ጰ', 'ጱ', 'ጲ', 'ጳ', 'ጴ', 'ጵ', 'ጶ', 'ጷ'],
  'ጸ': ['ጸ', 'ጹ', 'ጺ', 'ጻ', 'ጼ', 'ጽ', 'ጾ', 'ጿ'],
  'ፀ': ['ፀ', 'ፁ', 'ጺ', 'ፃ', 'ፄ', 'ፅ', 'ፆ'],
  'ፈ': ['ፈ', 'ፉ', 'ፊ', 'ፋ', 'ፌ', 'ፍ', 'ፎ', 'ፏ'],
  'ፐ': ['ፐ', 'ፑ', 'ፒ', 'ፓ', 'ፔ', 'ፕ', 'ፖ'],
};

const List<String> kEthiopicPunctuation = <String>[
  '።',
  '፣',
  '፤',
  '፥',
  '?',
  '!',
];

/// Opens an icon-free Ethiopic keyboard modal supporting both Amharic and
/// Tigrigna characters and returns the composed text, or `null` if cancelled.
Future<String?> showEthiopicKeyboardModal(
  BuildContext context, {
  String initialText = '',
  String title = 'Ethiopic Keyboard (Amharic / Tigrigna)',
  bool highContrast = false,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _EthiopicInputModal(
      initialText: initialText,
      title: title,
      highContrast: highContrast,
    ),
  );
}

class _EthiopicInputModal extends StatefulWidget {
  const _EthiopicInputModal({
    required this.initialText,
    required this.title,
    required this.highContrast,
  });

  final String initialText;
  final String title;
  final bool highContrast;

  @override
  State<_EthiopicInputModal> createState() => _EthiopicInputModalState();
}

class _EthiopicInputModalState extends State<_EthiopicInputModal> {
  late final TextEditingController _controller;
  String? _selectedBase;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialText);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _appendChar(String char) {
    setState(() {
      _controller.text = _controller.text + char;
      _selectedBase = null;
    });
  }

  void _backspace() {
    final text = _controller.text;
    if (text.isEmpty) return;
    setState(() {
      _controller.text = text.characters.skipLast(1).toString();
      _selectedBase = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final hc = widget.highContrast;
    final bg = hc ? Colors.black : Colors.white;
    final cardBg = hc ? const Color(0xFF1A1A1A) : const Color(0xFFF3F4F6);
    final textColor = hc ? Colors.white : const Color(0xFF111827);
    final borderColor = hc ? Colors.white70 : const Color(0xFFD1D5DB);
    final maxH = MediaQuery.sizeOf(context).height * 0.86;

    return SafeArea(
      child: Container(
        key: const Key('ethiopic_keyboard_modal'),
        constraints: BoxConstraints(maxHeight: maxH),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          border: Border.all(color: borderColor, width: hc ? 2 : 1),
        ),
        padding: EdgeInsets.fromLTRB(
          16,
          12,
          16,
          MediaQuery.viewInsetsOf(context).bottom + 14,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.title,
                    style: TextStyle(
                      fontFamily: 'Menbere',
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: textColor,
                    ),
                  ),
                ),
                TextButton(
                  key: const Key('ethiopic_kb_cancel'),
                  onPressed: () => Navigator.pop(context),
                  child: Text(
                    'Cancel',
                    style: TextStyle(fontFamily: 'Menbere', color: textColor),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: borderColor),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _controller.text.isEmpty ? '...' : _controller.text,
                      key: const Key('ethiopic_kb_preview_text'),
                      style: TextStyle(
                        fontFamily: 'Menbere',
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: textColor,
                      ),
                    ),
                  ),
                  if (_controller.text.isNotEmpty)
                    OutlinedButton(
                      key: const Key('ethiopic_kb_clear'),
                      onPressed: () => setState(() {
                        _controller.clear();
                        _selectedBase = null;
                      }),
                      child: Text(
                        'Clear',
                        style: TextStyle(fontFamily: 'Menbere', color: textColor),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            if (_selectedBase != null) ...[
              Container(
                key: const Key('ethiopic_kb_vowel_strip'),
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: hc ? const Color(0xFF262626) : const Color(0xFFEDE9FE),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: hc ? Colors.white : const Color(0xFF6A1B9A),
                    width: 1.5,
                  ),
                ),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final ch in kEthiopicFidelMap[_selectedBase]!)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: FilledButton(
                            key: Key('ethiopic_vowel_$ch'),
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(48, 48),
                              backgroundColor: hc
                                  ? Colors.white
                                  : const Color(0xFF6A1B9A),
                              foregroundColor:
                                  hc ? Colors.black : Colors.white,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 10),
                            ),
                            onPressed: () => _appendChar(ch),
                            child: Text(
                              ch,
                              style: const TextStyle(
                                fontFamily: 'Menbere',
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
            Flexible(
              child: SingleChildScrollView(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final base in kEthiopicFidelMap.keys)
                      OutlinedButton(
                        key: Key('ethiopic_base_$base'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(48, 48),
                          padding: EdgeInsets.zero,
                          backgroundColor: _selectedBase == base
                              ? const Color(0xFF6A1B9A)
                              : (hc ? const Color(0xFF1F1F1F) : Colors.white),
                          foregroundColor: _selectedBase == base
                              ? Colors.white
                              : textColor,
                          side: BorderSide(color: borderColor),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: () => setState(() {
                          _selectedBase = _selectedBase == base ? null : base;
                        }),
                        child: Text(
                          base,
                          style: const TextStyle(
                            fontFamily: 'Menbere',
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    for (final punct in kEthiopicPunctuation)
                      OutlinedButton(
                        key: Key('ethiopic_punct_$punct'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(44, 48),
                          padding: EdgeInsets.zero,
                          foregroundColor: textColor,
                          side: BorderSide(color: borderColor),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: () => _appendChar(punct),
                        child: Text(
                          punct,
                          style: const TextStyle(
                            fontFamily: 'Menbere',
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: const Key('ethiopic_kb_space'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 48),
                      foregroundColor: textColor,
                      side: BorderSide(color: borderColor),
                    ),
                    onPressed: () => _appendChar(' '),
                    child: const Text(
                      'Space',
                      style: TextStyle(fontFamily: 'Menbere'),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  key: const Key('ethiopic_kb_backspace'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(76, 48),
                    foregroundColor: textColor,
                    side: BorderSide(color: borderColor),
                  ),
                  onPressed: _backspace,
                  child: const Text(
                    'Back',
                    style: TextStyle(fontFamily: 'Menbere'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    key: const Key('ethiopic_kb_done'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 48),
                      backgroundColor:
                          hc ? Colors.white : const Color(0xFF111827),
                      foregroundColor: hc ? Colors.black : Colors.white,
                    ),
                    onPressed: () => Navigator.pop(context, _controller.text),
                    child: const Text(
                      'Done',
                      style: TextStyle(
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
    );
  }
}

void showAmharicKeyboardDialog(BuildContext context, WidgetRef ref) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _AmharicKeyboardSheet(),
  );
}

class _AmharicKeyboardSheet extends ConsumerStatefulWidget {
  const _AmharicKeyboardSheet();

  @override
  ConsumerState<_AmharicKeyboardSheet> createState() =>
      _AmharicKeyboardSheetState();
}

class _AmharicKeyboardSheetState extends ConsumerState<_AmharicKeyboardSheet> {
  final TextEditingController _textController = TextEditingController();
  String? _selectedBaseConsonant;

  // Complete Ge'ez fidel families shared across Amharic and Tigrigna
  static const Map<String, List<String>> _fidelMap = kEthiopicFidelMap;

  static final List<String> _consonants = _fidelMap.keys.toList();

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  void _appendChar(String char) {
    HapticFeedback.lightImpact();
    setState(() {
      _textController.text = _textController.text + char;
      _selectedBaseConsonant = null; // hide vowel popup once chosen
    });
  }

  void _backspace() {
    HapticFeedback.lightImpact();
    final text = _textController.text;
    if (text.isNotEmpty) {
      // Support Amharic multi-byte/surrogate rune removal safely
      final characters = text.characters;
      setState(() {
        _textController.text = characters.skipLast(1).toString();
        _selectedBaseConsonant = null;
      });
    }
  }

  void _clear() {
    HapticFeedback.lightImpact();
    setState(() {
      _textController.clear();
      _selectedBaseConsonant = null;
    });
  }

  void _speakTypedText() {
    final text = _textController.text.trim();
    if (text.isEmpty) return;
    HapticFeedback.mediumImpact();

    final item = Item(
      id: -100 - DateTime.now().millisecondsSinceEpoch % 1000,
      categoryId: 1,
      labelAm: text,
      labelEn: text,
      ttsText: text,
      wordType: 'typed',
    );
    ref.read(audioServiceProvider).speak([item]);
  }

  void _addAndClose() {
    final text = _textController.text.trim();
    if (text.isEmpty) {
      Navigator.pop(context);
      return;
    }
    HapticFeedback.mediumImpact();

    final item = Item(
      id: -100 - DateTime.now().millisecondsSinceEpoch % 1000,
      categoryId: 1,
      labelAm: text,
      labelEn: text,
      ttsText: text,
      wordType: 'typed',
    );

    ref.read(messageProvider.notifier).add(item);
    ref.read(audioServiceProvider).speak([item]);
    Navigator.pop(context);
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
        mainAxisSize: MainAxisSize.min,
        children: [
          // 1. Text display box and Speak / Clear actions
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isHighContrast ? Colors.white70 : Colors.grey.shade400,
                width: 1.5,
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _textController.text.isEmpty
                        ? 'እዚህ ይጻፉ... (Type here...)'
                        : _textController.text,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: _textController.text.isEmpty
                          ? Colors.grey
                          : textColor,
                    ),
                  ),
                ),
                if (_textController.text.isNotEmpty) ...[
                  IconButton(
                    icon: const Icon(Icons.volume_up, color: Color(0xFF1976D2)),
                    tooltip: 'ተናገር (Speak)',
                    onPressed: _speakTypedText,
                  ),
                  IconButton(
                    icon: const Icon(Icons.clear, color: Colors.red),
                    tooltip: 'አጽዳ (Clear)',
                    onPressed: _clear,
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 10),

          // 2. Vowel order selection strip (appears when a consonant is selected)
          if (_selectedBaseConsonant != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFEDE7F6),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF673AB7), width: 2),
              ),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: _fidelMap[_selectedBaseConsonant]!.map((char) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(48, 48),
                          backgroundColor: const Color(0xFF673AB7),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                        ),
                        onPressed: () => _appendChar(char),
                        child: Text(
                          char,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],

          // 3. Consonants keyboard grid
          Flexible(
            child: SingleChildScrollView(
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: _consonants.map((consonant) {
                  final isSelected = _selectedBaseConsonant == consonant;

                  return Material(
                    color: isSelected
                        ? const Color(0xFF673AB7)
                        : (isHighContrast ? const Color(0xFF262626) : Colors.white),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: BorderSide(
                        color: isSelected
                            ? Colors.white
                            : (isHighContrast
                                ? Colors.white54
                                : Colors.grey.shade400),
                        width: isSelected ? 2 : 1,
                      ),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() {
                          _selectedBaseConsonant =
                              isSelected ? null : consonant;
                        });
                      },
                      child: Container(
                        width: 48,
                        height: 48,
                        alignment: Alignment.center,
                        child: Text(
                          consonant,
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: isSelected
                                ? Colors.white
                                : (isHighContrast ? Colors.white : Colors.black87),
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),

          const SizedBox(height: 12),

          // 4. Bottom control row (Space, Backspace, Add to Sentence)
          Row(
            children: [
              // Space button
              Expanded(
                flex: 2,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    side: BorderSide(
                      color: isHighContrast ? Colors.white70 : Colors.grey.shade400,
                    ),
                    foregroundColor: textColor,
                  ),
                  icon: const Icon(Icons.space_bar),
                  label: const Text('ክፍተት (Space)'),
                  onPressed: () => _appendChar(' '),
                ),
              ),
              const SizedBox(width: 8),

              // Backspace button
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(54, 48),
                  side: BorderSide(
                    color: isHighContrast ? Colors.white70 : Colors.grey.shade400,
                  ),
                  foregroundColor: textColor,
                ),
                onPressed: _backspace,
                child: const Icon(Icons.backspace_outlined),
              ),
              const SizedBox(width: 8),

              // Add to sentence primary action
              Expanded(
                flex: 3,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    backgroundColor: const Color(0xFF2E7D32),
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.send_rounded),
                  label: const Text(
                    'ወደ ዓረፍተ ነገር ጨምር',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  onPressed: _addAndClose,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

