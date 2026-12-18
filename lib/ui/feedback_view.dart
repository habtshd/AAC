import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../services/account_api.dart';
import 'admin_ui.dart';
import 'admin_widgets.dart';
import 'clinic_common.dart';

/// What the sender is writing about. The ids are what the server stores.
const feedbackCategories = [
  FeedbackCategory('suggestion', 'Suggestion', Icons.lightbulb_outline),
  FeedbackCategory('problem', 'Problem', Icons.bug_report_outlined),
  FeedbackCategory('question', 'Question', Icons.help_outline),
  FeedbackCategory('praise', 'Praise', Icons.favorite_border),
];

class FeedbackCategory {
  const FeedbackCategory(this.id, this.label, this.icon);
  final String id;
  final String label;
  final IconData icon;
}

String feedbackCategoryLabel(String id) =>
    feedbackCategories.where((c) => c.id == id).map((c) => c.label).firstOrNull ?? id;

IconData feedbackCategoryIcon(String id) =>
    feedbackCategories.where((c) => c.id == id).map((c) => c.icon).firstOrNull ??
    Icons.chat_bubble_outline;

const int kFeedbackMaxLength = 2000;
const int kFeedbackMinLength = 5;

/// "Send Feedback" page shared by the caregiver and clinic portals. The owner
/// reads what is sent here in Admin portal -> Feedback.
///
/// Nothing is stored on the device: the message goes to the server when the
/// person taps Send, and fails with a clear message when offline.
class FeedbackView extends StatefulWidget {
  const FeedbackView({super.key, required this.api});
  final AccountApi api;

  @override
  State<FeedbackView> createState() => _FeedbackViewState();
}

class _FeedbackViewState extends State<FeedbackView> {
  final _message = TextEditingController();
  String _category = 'suggestion';
  int _rating = 0; // 0 = not rated
  bool _busy = false;
  String? _error;
  bool _sent = false;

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
    final text = _message.text.trim();
    if (text.length < kFeedbackMinLength) {
      setState(() => _error = 'Please write at least $kFeedbackMinLength characters.');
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
      if (!mounted) return;
      setState(() {
        _sent = true;
        _message.clear();
        _rating = 0;
      });
    } on AccountApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _categoryChips() {
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final c in feedbackCategories)
        ChoiceChip(
          key: Key('feedback_category_${c.id}'),
          avatar: Icon(c.icon, size: 18),
          label: Text(c.label),
          selected: _category == c.id,
          onSelected: _busy ? null : (_) => setState(() => _category = c.id),
        ),
    ]);
  }

  Widget _stars() {
    return Row(children: [
      for (var i = 1; i <= 5; i++)
        IconButton(
          key: Key('feedback_rating_$i'),
          tooltip: '$i star${i == 1 ? '' : 's'}',
          iconSize: 30,
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          onPressed: _busy ? null : () => setState(() => _rating = _rating == i ? 0 : i),
          icon: Icon(i <= _rating ? Icons.star_rounded : Icons.star_outline_rounded,
              color: i <= _rating ? const Color(0xFFF5A524) : AdminColors.muted),
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.only(bottom: 40), children: [
      const PageHeader(
        title: 'Send Feedback',
        subtitle: 'Tell us what works, what does not, and what you would like to see.',
      ),
      if (_sent)
        const ClinicNotice('Thank you! Your feedback was sent.',
            isError: false, noticeKey: Key('feedback_sent')),
      if (_error != null) ClinicNotice(_error!, noticeKey: const Key('feedback_error')),
      Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('What is it about?', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          _categoryChips(),
          const SizedBox(height: 22),
          const Text('How would you rate the app? (optional)',
              style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          _stars(),
          const SizedBox(height: 18),
          TextField(
            key: const Key('feedback_message'),
            controller: _message,
            enabled: !_busy,
            minLines: 5,
            maxLines: 10,
            maxLength: kFeedbackMaxLength,
            textInputAction: TextInputAction.newline,
            keyboardType: TextInputType.multiline,
            onChanged: (_) {
              if (_sent || _error != null) {
                setState(() {
                  _sent = false;
                  _error = null;
                });
              }
            },
            decoration: InputDecoration(
              labelText: 'Your message',
              alignLabelWithHint: true,
              filled: true,
              fillColor: const Color(0xFFF1F4F8),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: AdminColors.brand, width: 1.6),
              ),
            ),
          ),
          const SizedBox(height: 14),
          ClinicButton(
            key: const Key('feedback_send'),
            label: 'Send feedback',
            icon: Icons.send_rounded,
            busy: _busy,
            onPressed: _send,
          ),
        ]),
      ),
    ]);
  }
}
