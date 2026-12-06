import 'package:flutter/material.dart';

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

