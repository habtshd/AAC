import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models.dart';
import '../providers.dart';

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

  // Complete Ge'ez fidel families for common Amharic consonants
  static const Map<String, List<String>> _fidelMap = {
    'ሀ': ['ሀ', 'ሁ', 'ሂ', 'ሃ', 'ሄ', 'ህ', 'ሆ'],
    'ለ': ['ለ', 'ሉ', 'ሊ', 'ላ', 'ሌ', 'ል', 'ሎ'],
    'ሐ': ['ሐ', 'ሑ', 'ሒ', 'ሓ', 'ሔ', 'ሕ', 'ሖ'],
    'መ': ['መ', 'ሙ', 'ሚ', 'ማ', 'ሜ', 'ም', 'ሞ'],
    'ሠ': ['ሠ', 'ሡ', 'ሢ', 'ሣ', 'ሤ', 'ሥ', 'ሦ'],
    'ረ': ['ረ', 'ሩ', 'ሪ', 'ራ', 'ሬ', 'ር', 'ሮ'],
    'ሰ': ['ሰ', 'ሱ', 'ሲ', 'ሳ', 'ሴ', 'ስ', 'ሶ'],
    'ሸ': ['ሸ', 'ሹ', 'ሺ', 'ሻ', 'ሼ', 'ሽ', 'ሾ'],
    'ቀ': ['ቀ', 'ቁ', 'ቂ', 'ቃ', 'ቄ', 'ቅ', 'ቆ'],
    'በ': ['በ', 'ቡ', 'ቢ', 'ባ', 'ቤ', 'ብ', 'ቦ'],
    'ተ': ['ተ', 'ቱ', 'ቲ', 'ታ', 'ቴ', 'ት', 'ቶ'],
    'ቸ': ['ቸ', 'ቹ', 'ቺ', 'ቻ', 'ቼ', 'ች', 'ቾ'],
    'ነ': ['ነ', 'ኑ', 'ኒ', 'ና', 'ኔ', 'ን', 'ኖ'],
    'ኘ': ['ኘ', 'ኙ', 'ኚ', 'ኛ', 'ኜ', 'ኝ', 'ኞ'],
    'አ': ['አ', 'ኡ', 'ኢ', 'ኣ', 'ኤ', 'እ', 'ኦ'],
    'ከ': ['ከ', 'ኩ', 'ኪ', 'ካ', 'ኬ', 'ክ', 'ኮ'],
    'ኸ': ['ኸ', 'ኹ', 'ኺ', 'ኻ', 'ኼ', 'ኽ', 'ኾ'],
    'ወ': ['ወ', 'ዉ', 'ዊ', 'ዋ', 'ዌ', 'ው', 'ዎ'],
    'ዐ': ['ዐ', 'ዑ', 'ዒ', 'ዓ', 'ዔ', 'ዕ', 'ዖ'],
    'ዘ': ['ዘ', 'ዙ', 'ዚ', 'ዛ', 'ዜ', 'ዝ', 'ዞ'],
    'ዠ': ['ዠ', 'ዡ', 'ዢ', 'ዣ', 'ዤ', 'ዥ', 'ዦ'],
    'የ': ['የ', 'ዩ', 'ዪ', 'ያ', 'ዬ', 'ይ', 'ዮ'],
    'ደ': ['ደ', 'ዱ', 'ዲ', 'ዳ', 'ዴ', 'ድ', 'ዶ'],
    'ጀ': ['ጀ', 'ጁ', 'ጂ', 'ጃ', 'ጄ', 'ጅ', 'ጆ'],
    'ገ': ['ገ', 'ጉ', 'ጊ', 'ጋ', 'ጌ', 'ግ', 'ጎ'],
    'ጠ': ['ጠ', 'ጡ', 'ጢ', 'ጣ', 'ጤ', 'ጥ', 'ጦ'],
    'ጨ': ['ጨ', 'ጩ', 'ጪ', 'ጫ', 'ጬ', 'ጭ', 'ጮ'],
    'ጰ': ['ጰ', 'ጱ', 'ጲ', 'ጳ', 'ጴ', 'ጵ', 'ጶ'],
    'ጸ': ['ጸ', 'ጹ', 'ጺ', 'ጻ', 'ጼ', 'ጽ', 'ጾ'],
    'ፈ': ['ፈ', 'ፉ', 'ፊ', 'ፋ', 'ፌ', 'ፍ', 'ፎ'],
    'ፐ': ['ፐ', 'ፑ', 'ፒ', 'ፓ', 'ፔ', 'ፕ', 'ፖ'],
  };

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

