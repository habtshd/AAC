import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../services/account_api.dart';
import 'feedback_view.dart'
    show feedbackCategories, kFeedbackMaxLength, kFeedbackMinLength;

/// Opens the "Send feedback" bottom sheet from the communicator Settings.
///
/// The message goes straight to `/api/auth/feedback` (the owner reads it in
/// Admin portal -> Feedback). Nothing is queued on the device: offline, the
/// [AccountApi] error is shown and the typed text is kept.
Future<void> showFeedbackSheet(
  BuildContext context, {
  required String language,
  required bool highContrast,
  AccountApi? api,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    elevation: highContrast ? 0 : null,
    builder: (_) => FeedbackSheet(
      language: language,
      highContrast: highContrast,
      api: api ?? AccountApi(),
    ),
  );
}

class FeedbackSheet extends StatefulWidget {
  const FeedbackSheet({
    super.key,
    required this.language,
    required this.highContrast,
    required this.api,
  });

  final String language;
  final bool highContrast;
  final AccountApi api;

  @override
  State<FeedbackSheet> createState() => _FeedbackSheetState();
}

class _FeedbackSheetState extends State<FeedbackSheet> {
  final _message = TextEditingController();
  String _category = 'suggestion';
  int _rating = 0; // 0 = not rated
  bool _busy = false;
  bool _sent = false;
  String? _error;

  bool get _hc => widget.highContrast;
  Color get _surface => _hc ? Colors.black : Colors.white;
  Color get _text => _hc ? Colors.white : const Color(0xFF0F172A);
  Color get _muted => _hc ? Colors.white70 : const Color(0xFF64748B);
  Color get _accent => _hc ? Colors.white : const Color(0xFF2563EB);
  Color get _onAccent => _hc ? Colors.black : Colors.white;
  Color get _border => _hc ? Colors.white54 : const Color(0xFFE2E8F0);
  Color get _fieldBg => _hc ? Colors.black : const Color(0xFFF1F5F9);
  static const _danger = Color(0xFFDC2626);

  String t(String en, String am, String om, String ti) =>
      switch (widget.language) {
        'en' => en,
        'om' => om,
        'ti' => ti,
        _ => am,
      };

  String _categoryLabel(String id) => switch (id) {
        // TODO: native review (om, ti)
        'suggestion' => t('Suggestion', 'ሀሳብ', 'Yaada', 'ሓሳብ'),
        'problem' => t('Problem', 'ችግር', 'Rakkoo', 'ፀገም'),
        'question' => t('Question', 'ጥያቄ', 'Gaaffii', 'ሕቶ'),
        'praise' => t('Praise', 'ምስጋና', 'Galata', 'ምስጋና'),
        _ => id,
      };

  TextStyle _style(double size, {FontWeight weight = FontWeight.w500, Color? color}) =>
      TextStyle(
        fontFamily: 'Menbere',
        fontSize: size,
        fontWeight: weight,
        color: color ?? _text,
      );

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<String> _version() async {
    try {
      final info = await PackageInfo.fromPlatform().timeout(const Duration(seconds: 2));
      return info.version;
    } catch (_) {
      return '';
    }
  }

  Future<void> _send() async {
    if (_busy) return;
    final text = _message.text.trim();
    if (text.length < kFeedbackMinLength) {
      setState(() => _error = t(
            'Please write at least $kFeedbackMinLength characters.',
            'እባክዎ ቢያንስ $kFeedbackMinLength ፊደላት ይፃፉ።',
            // TODO: native review
            'Maaloo yoo xiqqaate qubee $kFeedbackMinLength barreessi.',
            // TODO: native review
            'በጃኹም እንተወሓደ $kFeedbackMinLength ፊደላት ፅሓፉ።',
          ));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.api.sendFeedback(
        category: _category,
        message: text,
        rating: _rating == 0 ? null : _rating,
        appVersion: await _version(),
      );
      if (mounted) setState(() => _sent = true);
    } on AccountApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _handle() => Center(
        child: Container(
          width: 44,
          height: 5,
          margin: const EdgeInsets.only(bottom: 16),
          decoration: BoxDecoration(
            color: _hc ? Colors.white70 : const Color(0xFFCBD5E1),
            borderRadius: BorderRadius.circular(3),
          ),
        ),
      );

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text, style: _style(14, weight: FontWeight.w700)),
      );

  Widget _stars() {
    return Wrap(children: [
      for (var i = 1; i <= 5; i++)
        Semantics(
          button: true,
          selected: i <= _rating,
          label: t(
            '$i of 5 stars',
            '$i ከ5 ኮከብ',
            // TODO: native review
            'Urjii $i kan 5 keessaa',
            // TODO: native review
            '$i ካብ 5 ኮኾብ',
          ),
          excludeSemantics: true,
          child: IconButton(
            key: Key('feedback_sheet_rating_$i'),
            tooltip: t(
              '$i of 5 stars',
              '$i ከ5 ኮከብ',
              // TODO: native review
              'Urjii $i kan 5 keessaa',
              // TODO: native review
              '$i ካብ 5 ኮኾብ',
            ),
            iconSize: 34,
            constraints: const BoxConstraints(minWidth: 52, minHeight: 52),
            onPressed: _busy ? null : () => setState(() => _rating = _rating == i ? 0 : i),
            icon: Icon(
              i <= _rating ? Icons.star_rounded : Icons.star_outline_rounded,
              color: i <= _rating
                  ? (_hc ? Colors.white : const Color(0xFFF5A524))
                  : _muted,
            ),
          ),
        ),
    ]);
  }

  Widget _categories() {
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final c in feedbackCategories)
        ChoiceChip(
          key: Key('feedback_sheet_category_${c.id}'),
          label: Text(
            _categoryLabel(c.id),
            style: _style(14,
                weight: FontWeight.w700,
                color: _category == c.id ? _onAccent : _text),
          ),
          showCheckmark: false,
          selected: _category == c.id,
          selectedColor: _accent,
          backgroundColor: _hc ? Colors.black : const Color(0xFFF1F5F9),
          side: BorderSide(color: _category == c.id ? _accent : _border, width: _hc ? 1.5 : 1),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          materialTapTargetSize: MaterialTapTargetSize.padded,
          onSelected: _busy ? null : (_) => setState(() => _category = c.id),
        ),
    ]);
  }

  Widget _field() {
    OutlineInputBorder border(Color c, double w) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: c, width: w),
        );
    return TextField(
      key: const Key('feedback_sheet_message'),
      controller: _message,
      enabled: !_busy,
      minLines: 4,
      maxLines: 8,
      maxLength: kFeedbackMaxLength,
      keyboardType: TextInputType.multiline,
      textInputAction: TextInputAction.newline,
      cursorColor: _accent,
      style: _style(15),
      onChanged: (_) {
        if (_error != null) setState(() => _error = null);
      },
      decoration: InputDecoration(
        hintText: t(
          'Write your message here…',
          'መልእክትዎን እዚህ ይፃፉ…',
          // TODO: native review
          'Ergaa kee as barreessi…',
          // TODO: native review
          'መልእኽትኹም ኣብዚ ፅሓፉ…',
        ),
        hintStyle: _style(15, color: _muted),
        counterStyle: _style(12, color: _muted),
        filled: true,
        fillColor: _fieldBg,
        enabledBorder: border(_hc ? Colors.white : Colors.transparent, _hc ? 1.5 : 0),
        disabledBorder: border(_hc ? Colors.white54 : Colors.transparent, _hc ? 1.5 : 0),
        focusedBorder: border(_accent, 2),
      ),
    );
  }

  Widget _primaryButton({required Key key, required String label, required VoidCallback? onPressed}) {
    return SizedBox(
      width: double.infinity,
      height: 54,
      child: FilledButton(
        key: key,
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: _accent,
          foregroundColor: _onAccent,
          disabledBackgroundColor: _accent.withValues(alpha: 0.6),
          disabledForegroundColor: _onAccent,
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        child: _busy
            ? SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.5, color: _onAccent),
              )
            : Text(label, style: _style(16, weight: FontWeight.w700, color: _onAccent)),
      ),
    );
  }

  List<Widget> _form() => [
        Text(
          t('Send feedback', 'አስተያየት ይላኩ', 'Yaada ergi', 'ርእይቶ ስደድ'), // TODO: native review (om, ti)
          style: _style(22, weight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text(
          t(
            'Tell us what works and what to improve.',
            'የሚሰራውን እና መሻሻል ያለበትን ይንገሩን።',
            // TODO: native review
            'Maal akka hojjetuu fi maal fooyya\'uu akka qabu nutti himi.',
            // TODO: native review
            'እንታይ ከም ዝሰርሕን እንታይ ክመሓየሽ ከም ዘለዎን ንገሩና።',
          ),
          style: _style(14, color: _muted),
        ),
        const SizedBox(height: 20),
        _label(t(
          'How would you rate the app? (optional)',
          'መተግበሪያውን እንዴት ይገመግሙታል? (አማራጭ)',
          // TODO: native review
          'Appicha akkamitti madaalta? (filannoo)',
          // TODO: native review
          'ነዚ መተግበሪ ብኸመይ ትግምግሞ? (ኣማራጺ)',
        )),
        _stars(),
        const SizedBox(height: 16),
        _label(t('What is it about?', 'ስለ ምንድን ነው?', 'Waa\'ee maalii?', 'ብዛዕባ እንታይ እዩ?')), // TODO: native review (om, ti)
        _categories(),
        const SizedBox(height: 20),
        _field(),
        const SizedBox(height: 12),
        _primaryButton(
          key: const Key('feedback_sheet_send'),
          label: t('Send', 'ላክ', 'Ergi', 'ስደድ'), // TODO: native review (om, ti)
          onPressed: _busy ? null : _send,
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Semantics(
              liveRegion: true,
              child: Text(
                _error!,
                key: const Key('feedback_sheet_error'),
                style: _style(14,
                    weight: FontWeight.w600, color: _hc ? Colors.white : _danger),
              ),
            ),
          ),
      ];

  List<Widget> _thanks() => [
        const SizedBox(height: 8),
        Center(
          child: Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _hc ? Colors.black : const Color(0xFFDCFCE7),
              border: _hc ? Border.all(color: Colors.white, width: 2) : null,
            ),
            child: Icon(Icons.check_rounded,
                size: 42, color: _hc ? Colors.white : const Color(0xFF16A34A)),
          ),
        ),
        const SizedBox(height: 16),
        Semantics(
          liveRegion: true,
          child: Text(
            t('Thank you!', 'እናመሰግናለን!', 'Galatoomi!', 'የቐንየልና!'), // TODO: native review (om, ti)
            key: const Key('feedback_sheet_thanks'),
            textAlign: TextAlign.center,
            style: _style(22, weight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          t(
            'Your feedback was sent.',
            'አስተያየትዎ ተልኳል።',
            // TODO: native review
            'Yaadni kee ergameera.',
            // TODO: native review
            'ርእይቶኹም ተላኢኹ ኣሎ።',
          ),
          textAlign: TextAlign.center,
          style: _style(14, color: _muted),
        ),
        const SizedBox(height: 24),
        _primaryButton(
          key: const Key('feedback_sheet_done'),
          label: t('Done', 'ጨርሻለሁ', 'Xumurameera', 'ተወዲኡ'), // TODO: native review (om, ti)
          onPressed: () => Navigator.of(context).pop(),
        ),
      ];

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: insets),
      child: Container(
        key: const Key('feedback_sheet'),
        decoration: BoxDecoration(
          color: _surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: _hc ? const Border(top: BorderSide(color: Colors.white, width: 2)) : null,
          boxShadow: _hc
              ? null
              : [
                  BoxShadow(
                    color: const Color(0xFF0F172A).withValues(alpha: 0.12),
                    blurRadius: 24,
                  ),
                ],
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [_handle(), ...(_sent ? _thanks() : _form())],
            ),
          ),
        ),
      ),
    );
  }
}
