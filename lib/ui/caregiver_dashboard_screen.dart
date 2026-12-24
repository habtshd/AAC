import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import '../services/account_api.dart';
import 'admin_widgets.dart';
import 'caregiver_billing_view.dart';
import 'caregiver_portal_views.dart';
import 'category_management_screen.dart';
import 'feedback_view.dart';
import 'item_management_screen.dart';
import 'portal_shell.dart';

/// Caregiver portal. One layout for two kinds of caregiver:
///
///  * Independent caregiver (phone + PIN, or no account yet): Overview, Words &
///    Items, Categories & Folders, Subscription & Billing, Profile & Security.
///  * Clinical caregiver (signed in with a clinic access code): the same tools,
///    but billing is the clinic's, so My Clinic replaces it.
///
/// What a person may do is decided by the server (their role, their clinic's
/// subscription). This screen only chooses which entries to show.
class CaregiverDashboardScreen extends ConsumerStatefulWidget {
  const CaregiverDashboardScreen(
      {super.key, this.api, this.initialSection = 'overview'});

  final String initialSection;

  /// Test hook; the app uses the default client.
  final AccountApi? api;

  @override
  ConsumerState<CaregiverDashboardScreen> createState() => _CaregiverDashboardScreenState();
}

class _CaregiverDashboardScreenState extends ConsumerState<CaregiverDashboardScreen> {
  late final AccountApi _api = widget.api ?? AccountApi();
  late String _section = widget.initialSection;
  AccountInfo? _account;
  Map<String, dynamic>? _clinic; // /api/org/me for clinical caregivers
  String? _clinicError;
  String? _blocked; // why a clinical caregiver's access is paused (server text)

  bool get _isClinical => _account?.isOrgCaregiver == true;

  @override
  void initState() {
    super.initState();
    _loadAccount();
  }

  /// Only asks the server when there is a session, so a signed-out device (and
  /// every offline test) makes no request.
  Future<void> _loadAccount() async {
    if (!_api.hasToken) return;
    try {
      final me = await _api.me();
      if (!mounted || me == null) return;
      setState(() => _account = me);
      if (me.isOrgCaregiver) await _loadClinic();
    } on AccountApiException catch (e) {
      // 403 = signed in, but the clinic access is paused; anything else is
      // just offline, and the local tools keep working.
      if (mounted && e.statusCode == 403) setState(() => _blocked = e.message);
    }
  }

  Future<void> _loadClinic() async {
    try {
      final res = asMap(await _api.orgMe());
      if (!mounted) return;
      setState(() {
        _clinic = res;
        _clinicError = null;
      });
    } on AccountApiException catch (e) {
      if (mounted) setState(() => _clinicError = e.message);
    }
  }

  List<PortalSection> get _sections => [
        const PortalSection('overview', 'Overview', Icons.space_dashboard_outlined),
        const PortalSection('words', 'Words & Items', Icons.dashboard_customize_outlined),
        const PortalSection('categories', 'Categories & Folders', Icons.category_outlined),
        if (_isClinical)
          const PortalSection('clinic', 'My Clinic', Icons.local_hospital_outlined)
        else
          const PortalSection('plan', 'Subscription & Billing', Icons.credit_card_outlined),
        const PortalSection('feedback', 'Send Feedback', Icons.feedback_outlined),
        const PortalSection('account', 'Profile & Security', Icons.person_outline),
      ];

  void _openWords() => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const ItemManagementScreen()),
      );

  void _openCategories() => Navigator.of(context).push(
        MaterialPageRoute<void>(
            builder: (_) => const CategoryManagementScreen(initialTab: 'categories')),
      );

  void _select(String id) {
    // The two editors are full screens of their own; the rest stay in the portal.
    if (id == 'words') return _openWords();
    if (id == 'categories') return _openCategories();
    setState(() => _section = id);
  }

  Future<void> _exitToChild() async {
    await ref.read(settingsProvider.notifier).setEditMode(false);
    if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
  }

  Widget _content() {
    final key = ValueKey(_section);
    return switch (_section) {
      'clinic' => CaregiverClinicView(
          key: key, clinic: _clinic, error: _clinicError, onRefresh: _loadClinic),
      'plan' => CaregiverPlanView(key: key, api: _api, account: _account),
      'feedback' => FeedbackView(key: key, api: _api),
      'account' => CaregiverAccountView(
          key: key,
          api: _api,
          account: _account,
          onChanged: _loadAccount,
          onSignedOut: () => setState(() {
            _account = null;
            _clinic = null;
            _section = 'overview';
          })),
      _ => CaregiverOverviewView(
          key: key,
          account: _account,
          clinic: _clinic,
          blockedMessage: _blocked,
          onWords: _openWords,
          onCategories: _openCategories,
          onPreviewChild: _exitToChild,
          onGo: _select,
        ),
    };
  }

  @override
  Widget build(BuildContext context) {
    return PortalShell(
      key: const Key('caregiver_dashboard_screen'),
      keyPrefix: 'caregiver',
      sections: _sections,
      current: _section,
      onSelect: _select,
      content: _content(),
      brandTitle: 'Caregiver',
      brandSubtitle: _isClinical
          ? ((_clinic?['organization'] as Map?)?['name']?.toString() ?? 'Clinical caregiver')
          : 'Ethiopian AAC',
      brandIcon: Icons.tune_rounded,
      footerLabel: 'Preview child mode',
      footerIcon: Icons.child_care_outlined,
      onFooter: _exitToChild,
      maxContentWidth: 1000,
    );
  }
}
