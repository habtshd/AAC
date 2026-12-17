import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import '../services/account_api.dart';
import 'account_profile_screen.dart';
import 'admin_ui.dart';
import 'admin_widgets.dart';
import 'clinic_common.dart';
import 'pro_subscription_page.dart';

/// Pages of the caregiver portal (independent and clinical caregivers).

// ---------------------------------------------------------------- overview --

class CaregiverOverviewView extends ConsumerWidget {
  const CaregiverOverviewView({
    super.key,
    required this.account,
    required this.clinic,
    this.blockedMessage,
    required this.onWords,
    required this.onCategories,
    required this.onPreviewChild,
    required this.onGo,
  });

  final AccountInfo? account;
  final Map<String, dynamic>? clinic;
  final String? blockedMessage;
  final VoidCallback onWords;
  final VoidCallback onCategories;
  final VoidCallback onPreviewChild;
  final ValueChanged<String> onGo;

  Widget _toolCard({
    required Key key,
    required IconData icon,
    required String title,
    required String body,
    required List<String> tags,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: key,
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AdminColors.brand.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: AdminColors.brand),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title,
                      style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800)),
                  Text(body, style: const TextStyle(color: AdminColors.muted, fontSize: 13)),
                ]),
              ),
              const Icon(Icons.chevron_right, color: AdminColors.muted),
            ]),
            const SizedBox(height: 12),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final t in tags) Pill(t, color: AdminColors.brand),
            ]),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(allItemsProvider);
    final cats = ref.watch(categoriesProvider);
    final sentences = ref.watch(savedSentencesProvider);
    final sub = ref.watch(subscriptionProvider);
    final org = clinic == null ? null : asMap(clinic!['organization']);
    final access = clinic == null ? null : asMap(clinic!['access']);
    final blocked = access != null && access['allowed'] == false;

    final itemList = items.valueOrNull;
    final hidden = itemList?.where((i) => i.isHidden).length;
    final name = account?.displayName ?? '';

    final planValue = sub.isTrial
        ? 'Free trial'
        : sub.isPro
            ? 'PRO'
            : 'Free';
    final planHint = sub.isPro
        ? '${sub.daysRemaining} days left'
        : sub.isExpired
            ? 'Expired'
            : 'Upgrade for more tools';

    return ListView(
      padding: const EdgeInsets.only(bottom: 40),
      children: [
        PageHeader(
          title: name.isEmpty ? 'Caregiver dashboard' : 'Welcome, $name',
          subtitle: org != null
              ? 'Clinical caregiver at ${org['name']}'
              : 'Manage the words, pictures and sounds your child uses.',
          actions: [
            FilledButton.icon(
              key: const Key('caregiver_card_preview_child'),
              onPressed: onPreviewChild,
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF059669)),
              icon: const Icon(Icons.child_care_outlined, size: 18),
              label: const Text('Preview child mode'),
            ),
          ],
        ),
        if (blockedMessage != null)
          ClinicNotice(blockedMessage!, noticeKey: const Key('caregiver_access_notice'))
        else if (blocked)
          ClinicNotice(
            (access['message'] ?? 'Your clinic subscription is not active.').toString(),
            noticeKey: const Key('caregiver_access_notice'),
          ),
                _toolCard(
          key: const Key('caregiver_card_items'),
          icon: Icons.dashboard_customize_outlined,
          title: 'Words & Items',
          body: 'Everything about the words your child uses, in one place.',
          tags: const ['Add & edit', 'Pictures', 'Sounds', 'Amharic text', 'Hide / delete'],
          onTap: onWords,
        ),
        const SizedBox(height: 12),
        _toolCard(
          key: const Key('caregiver_card_categories'),
          icon: Icons.category_outlined,
          title: 'Categories & Folders',
          body: 'Decide where words appear and keep them organized.',
          tags: const ['Create', 'Reorder', 'Show / hide', 'Folders'],
          onTap: onCategories,
        ),
        const SectionLabel('At a glance'),
        CardGrid(children: [
          StatCard(
              label: 'Words & items',
              value: itemList == null ? '…' : '${itemList.length - (hidden ?? 0)}',
              icon: Icons.dashboard_customize_outlined,
              hint: 'Shown on the board',
              onTap: onWords),
          StatCard(
              label: 'Hidden items',
              value: hidden == null ? '…' : '$hidden',
              icon: Icons.visibility_off_outlined,
              color: AdminColors.free,
              hint: 'Not shown to your child',
              onTap: onWords),
          StatCard(
              label: 'Categories',
              value: cats.valueOrNull == null ? '…' : '${cats.valueOrNull!.length}',
              icon: Icons.category_outlined,
              color: AdminColors.pro,
              onTap: onCategories),
          StatCard(
              label: 'Saved sentences',
              value: sentences.valueOrNull == null ? '…' : '${sentences.valueOrNull!.length}',
              icon: Icons.chat_bubble_outline,
              color: AdminColors.warn),
          if (org != null)
            StatCard(
                label: 'Clinic',
                value: orgStatusLabel((org['status'] ?? '').toString()),
                icon: Icons.local_hospital_outlined,
                color: orgStatusColor((org['status'] ?? '').toString()),
                hint: (org['name'] ?? '').toString(),
                onTap: () => onGo('clinic'))
          else
            StatCard(
                label: 'Plan',
                value: planValue,
                icon: Icons.workspace_premium_outlined,
                color: sub.isPro ? AdminColors.good : AdminColors.free,
                hint: planHint,
                onTap: () => onGo('plan')),
        ]),
      ],
    );
  }
}

// ------------------------------------------------------------------ clinic --

class CaregiverClinicView extends StatelessWidget {
  const CaregiverClinicView({super.key, this.clinic, this.error, required this.onRefresh});

  final Map<String, dynamic>? clinic;
  final String? error;
  final Future<void> Function() onRefresh;

  Widget _row(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(children: [
          SizedBox(width: 130, child: Text(k, style: const TextStyle(color: AdminColors.muted))),
          Expanded(child: Text(v, style: const TextStyle(fontWeight: FontWeight.w600))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    if (clinic == null) {
      return error != null
          ? ErrorState(error!, onRetry: onRefresh)
          : const Center(child: CircularProgressIndicator());
    }
    final org = asMap(clinic!['organization']);
    final access = asMap(clinic!['access']);
    final member = clinic!['member'] is Map ? asMap(clinic!['member']) : null;
    final allowed = access['allowed'] == true;
    return ListView(
      padding: const EdgeInsets.only(bottom: 40),
      children: [
        const PageHeader(
            title: 'My clinic',
            subtitle: 'Your access is provided and paid for by your clinical organization.'),
        if (!allowed)
          ClinicNotice((access['message'] ?? 'Access is paused.').toString(),
              noticeKey: const Key('caregiver_clinic_blocked')),
        Panel(
          title: (org['name'] ?? '').toString(),
          trailing: OrgStatusPill((org['status'] ?? '').toString()),
          child: Column(children: [
            _row('Your access', allowed ? 'Active' : 'Paused'),
            _row('Account status', (member?['status'] ?? 'active').toString()),
            if (member?['joined_at'] != null)
              _row('Joined', fmtDate(asIntOrNull(member!['joined_at']))),
            _row('Billing', 'Handled by your clinic. You are never charged.'),
          ]),
        ),
        const SizedBox(height: 12),
        const Panel(
          title: 'Need help?',
          child: Text(
              'Ask your Clinical Administrator to suspend, reactivate or reset your access, or to move you to another seat. They can also issue a one-time reset code if you forget your password.'),
        ),
      ],
    );
  }
}

// -------------------------------------------------------------------- plan --

/// Placeholder entry to the PRO page; replaced by the full billing view in the
/// payments phase.
class CaregiverPlanView extends ConsumerWidget {
  const CaregiverPlanView({super.key, required this.api, required this.account});

  final AccountApi api;
  final AccountInfo? account;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sub = ref.watch(subscriptionProvider);
    return ListView(
      padding: const EdgeInsets.only(bottom: 40),
      children: [
        const PageHeader(title: 'Subscription & billing', subtitle: 'Your PRO plan.'),
        Panel(
          title: sub.isPro ? (sub.isTrial ? 'Free trial' : 'PRO') : 'Free plan',
          trailing: Pill(sub.isPro ? 'Active' : (sub.isExpired ? 'Expired' : 'Free'),
              color: sub.isPro ? AdminColors.good : AdminColors.free, dot: true),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(sub.isPro
                ? '${sub.daysRemaining} days remaining.'
                : 'Upgrade to unlock every caregiver tool.'),
            const SizedBox(height: 14),
            FilledButton.icon(
              key: const Key('caregiver_open_pro'),
              onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const ProSubscriptionPage())),
              icon: const Icon(Icons.workspace_premium_outlined),
              label: const Text('Manage subscription'),
            ),
          ]),
        ),
      ],
    );
  }
}

// ----------------------------------------------------------------- account --

class CaregiverAccountView extends ConsumerStatefulWidget {
  const CaregiverAccountView({
    super.key,
    required this.api,
    required this.account,
    required this.onChanged,
    required this.onSignedOut,
  });

  final AccountApi api;
  final AccountInfo? account;
  final Future<void> Function() onChanged;
  final VoidCallback onSignedOut;

  @override
  ConsumerState<CaregiverAccountView> createState() => _CaregiverAccountViewState();
}

class _CaregiverAccountViewState extends ConsumerState<CaregiverAccountView> {
  final _old = TextEditingController();
  final _new = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _done;

  @override
  void dispose() {
    _old.dispose();
    _new.dispose();
    super.dispose();
  }

  Future<void> _change(bool clinical) async {
    setState(() {
      _busy = true;
      _error = null;
      _done = null;
    });
    try {
      if (clinical) {
        await widget.api.changeOrgPassword(_old.text, _new.text);
      } else {
        await widget.api.changePin(_old.text, _new.text);
      }
      if (!mounted) return;
      _old.clear();
      _new.clear();
      setState(() => _done = clinical ? 'Password changed.' : 'PIN changed.');
    } on AccountApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _row(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(children: [
          SizedBox(width: 120, child: Text(k, style: const TextStyle(color: AdminColors.muted))),
          Expanded(child: Text(v, style: const TextStyle(fontWeight: FontWeight.w600))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final a = widget.account;
    final lang = ref.watch(settingsProvider).resolvedLanguage;
    if (a == null) {
      return ListView(children: [
        const PageHeader(title: 'Profile & security'),
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('You are not signed in on this device. Sign in to sync your words and manage your subscription.'),
            const SizedBox(height: 14),
            FilledButton(
              key: const Key('caregiver_open_account'),
              onPressed: () async {
                await Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => AccountProfileScreen(lang: lang)));
                await widget.onChanged();
              },
              child: const Text('Sign in or create an account'),
            ),
          ]),
        ),
      ]);
    }
    final clinical = a.isOrgCaregiver;
    return ListView(
      padding: const EdgeInsets.only(bottom: 40),
      children: [
        const PageHeader(title: 'Profile & security'),
        Panel(
          title: 'Account',
          child: Column(children: [
            _row('Name', a.displayName),
            _row(clinical ? 'Username' : 'Phone', clinical ? (a.username ?? '—') : a.phone),
            _row('Role', clinical ? 'Clinical caregiver' : 'Independent caregiver'),
            _row('Status', a.status),
          ]),
        ),
        const SizedBox(height: 12),
        Panel(
          title: clinical ? 'Change password' : 'Change PIN',
          child: Column(children: [
            if (_error != null) ClinicNotice(_error!, noticeKey: const Key('caregiver_pw_error')),
            if (_done != null)
              ClinicNotice(_done!, isError: false, noticeKey: const Key('caregiver_pw_done')),
            ClinicField(
                controller: _old,
                label: clinical ? 'Current password' : 'Current PIN',
                icon: Icons.lock_outline,
                obscure: true),
            ClinicField(
                controller: _new,
                label: clinical ? 'New password (8+ characters)' : 'New PIN (6+ characters)',
                icon: Icons.lock_reset,
                obscure: true),
            ClinicButton(
                label: clinical ? 'Change password' : 'Change PIN',
                busy: _busy,
                onPressed: () => _change(clinical)),
          ]),
        ),
        const SizedBox(height: 12),
        ClinicButton(
          key: const Key('caregiver_sign_out'),
          label: 'Sign out',
          icon: Icons.logout,
          outlined: true,
          onPressed: () {
            widget.api.signOut();
            widget.onSignedOut();
          },
        ),
      ],
    );
  }
}
