import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import '../services/auth_security.dart';
import '../services/dedicated_mode_service.dart';

/// Caregiver settings & activation dialog for Dedicated Speech-Assistance Mode.
Future<void> showDedicatedModeSettingsDialog(
  BuildContext context,
  WidgetRef ref,
) async {
  await ref.read(dedicatedModeProvider.notifier).refresh();
  if (!context.mounted) return;

  await showDialog<void>(
    context: context,
    builder: (ctx) => const _DedicatedModeSettingsDialog(),
  );
}

class _DedicatedModeSettingsDialog extends ConsumerWidget {
  const _DedicatedModeSettingsDialog();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dedicated = ref.watch(dedicatedModeProvider);
    final caps = dedicated.capabilities;

    final String statusTitle;
    final String statusSubtitle;
    final Color statusColor;
    if (caps.isDeviceOwner) {
      statusTitle = 'Managed Device Owner (Full Kiosk)';
      statusSubtitle =
          'Lock Task Mode blocks Home, Recents, Notifications, and Keyguard.';
      statusColor = const Color(0xFF2E7D32);
    } else if (caps.isLockTaskSupported) {
      statusTitle = 'Standard Android (Screen Pinning)';
      statusSubtitle =
          'Uses Android Screen Pinning (startLockTask). On unmanaged devices, Android still allows the OS unpinning gesture/power menu unless provisioned as Device Owner.';
      statusColor = const Color(0xFF1565C0);
    } else {
      statusTitle = 'App-Level Child Lock Only';
      statusSubtitle =
          'Native Android Lock Task Mode is not available on this platform/browser. Child UI lock and Caregiver PIN protection will still be active.';
      statusColor = const Color(0xFFE65100);
    }

    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.lock_person_rounded, color: Color(0xFF1565C0)),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Dedicated Device Mode (Kiosk)',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Capability & distinction banner
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: statusColor.withValues(alpha: 0.35)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      statusTitle,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: statusColor,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      statusSubtitle,
                      style: const TextStyle(fontSize: 12.5, height: 1.4),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Keep Screen Awake setting
              SwitchListTile(
                key: const Key('dedicated_settings_keep_awake'),
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Keep Screen Awake',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: const Text(
                  'Prevent display sleep during dedicated child sessions.',
                ),
                value: dedicated.keepScreenAwake,
                onChanged: (v) =>
                    ref.read(dedicatedModeProvider.notifier).setKeepScreenAwake(v),
              ),
              const Divider(),

              // Caregiver PIN setup / change
              ListTile(
                key: const Key('dedicated_settings_pin_button'),
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.password_rounded,
                    color: Color(0xFF0288D1)),
                title: Text(
                  dedicated.hasPin
                      ? 'Change Caregiver Unlock PIN'
                      : 'Set Caregiver Unlock PIN (Required)',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  dedicated.hasPin
                      ? 'Hold the top-right corner for 5 seconds to unlock.'
                      : 'Required before activating Dedicated Mode.',
                ),
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: () => _showSetPinDialog(context, ref, dedicated.hasPin),
              ),
              const Divider(),

              // Device Owner provisioning instructions
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text(
                  'Full Kiosk Provisioning (Device Owner)',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
                children: [
                  const Text(
                    'To restrict Home, Recent Apps, Notifications, and Settings completely on a dedicated Android tablet, provision this app as Device Owner on a factory-reset device with no accounts:',
                    style: TextStyle(fontSize: 12.5, height: 1.4),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0F172A),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const SelectableText(
                      DedicatedModeService.deviceOwnerAdbCommand,
                      style: TextStyle(
                        color: Colors.white,
                        fontFamily: 'monospace',
                        fontSize: 11.5,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      icon: const Icon(Icons.copy, size: 16),
                      label: const Text('Copy ADB Command'),
                      onPressed: () {
                        Clipboard.setData(const ClipboardData(
                          text: DedicatedModeService.deviceOwnerAdbCommand,
                        ));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('ADB command copied')),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
        if (!dedicated.isActive)
          FilledButton.icon(
            key: const Key('activate_dedicated_mode_button'),
            icon: const Icon(Icons.lock_rounded),
            label: const Text('Activate Dedicated Mode'),
            onPressed: () async {
              String? newPin;
              if (!dedicated.hasPin) {
                newPin = await _showSetPinDialog(context, ref, false,
                    returnPinOnly: true);
                if (newPin == null) return;
              }
              await ref
                  .read(dedicatedModeProvider.notifier)
                  .activate(newPin: newPin);
              if (!context.mounted) return;
              Navigator.of(context).pop();
              // Also pop SettingsScreen if currently open on top of BoardScreen.
              if (Navigator.of(context).canPop()) {
                Navigator.of(context).pop();
              }
            },
          ),
      ],
    );
  }
}

Future<String?> _showSetPinDialog(
  BuildContext context,
  WidgetRef ref,
  bool verifyExisting, {
  bool returnPinOnly = false,
}) async {
  final oldController = TextEditingController();
  final newController = TextEditingController();
  String? errorText;

  final result = await showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocalState) => AlertDialog(
        title: Text(
          verifyExisting
              ? 'Change Caregiver PIN'
              : 'Set Caregiver Unlock PIN',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (verifyExisting) ...[
              TextField(
                key: const Key('dedicated_old_pin_field'),
                controller: oldController,
                obscureText: true,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Current PIN',
                ),
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              key: const Key('dedicated_new_pin_field'),
              controller: newController,
              obscureText: true,
              autofocus: !verifyExisting,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'New PIN (min 4 characters)',
                errorText: errorText,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('dedicated_save_pin_button'),
            onPressed: () async {
              if (verifyExisting) {
                final ok = await ref
                    .read(dedicatedModeProvider.notifier)
                    .verifyPin(oldController.text);
                if (!ok) {
                  setLocalState(() => errorText = 'Current PIN is incorrect.');
                  return;
                }
              }
              final nextPin = newController.text.trim();
              if (!AuthSecurity.isValidPinOrPassword(nextPin)) {
                setLocalState(
                  () => errorText =
                      'PIN must be at least ${AuthSecurity.minPinLength} characters.',
                );
                return;
              }
              if (ctx.mounted) {
                Navigator.of(ctx).pop(nextPin);
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );

  if (result != null && !returnPinOnly) {
    await ref.read(dedicatedModeProvider.notifier).setPin(result);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Caregiver PIN saved')),
      );
    }
  }
  return result;
}

/// Hidden caregiver unlock dialog triggered by holding the top-right corner
/// for 5 continuous seconds. Requires Caregiver PIN before exposing Exit controls.
Future<void> showDedicatedUnlockDialog(
  BuildContext context,
  WidgetRef ref,
) async {
  final pinController = TextEditingController();
  bool authenticated = false;
  String? errorText;

  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => Consumer(
      builder: (ctx, dialogRef, _) {
        final dedicated = dialogRef.watch(dedicatedModeProvider);
        return StatefulBuilder(
          builder: (ctx, setLocalState) {
            if (!authenticated) {
              return AlertDialog(
                title: const Row(
                  children: [
                    Icon(Icons.shield_outlined, color: Color(0xFF1565C0)),
                    SizedBox(width: 8),
                    Text('Caregiver Unlock'),
                  ],
                ),
                content: TextField(
                  key: const Key('dedicated_unlock_pin_field'),
                  controller: pinController,
                  obscureText: true,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Enter Caregiver PIN',
                    errorText: errorText,
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('Cancel'),
                  ),
                  FilledButton(
                    key: const Key('dedicated_unlock_verify_button'),
                    onPressed: () async {
                      final ok = await dialogRef
                          .read(dedicatedModeProvider.notifier)
                          .verifyPin(pinController.text);
                      if (!ok) {
                        setLocalState(
                            () => errorText = 'Incorrect PIN. Try again.');
                        return;
                      }
                      setLocalState(() {
                        authenticated = true;
                        errorText = null;
                      });
                    },
                    child: const Text('Unlock'),
                  ),
                ],
              );
            }

            return AlertDialog(
              title: const Row(
                children: [
                  Icon(Icons.lock_open_rounded, color: Color(0xFF2E7D32)),
                  SizedBox(width: 8),
                  Text('Caregiver Controls'),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SwitchListTile(
                    key: const Key('dedicated_keep_awake_switch'),
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Keep Screen Awake'),
                    subtitle: const Text('Disable to allow screen sleep.'),
                    value: dedicated.keepScreenAwake,
                    onChanged: (v) => dialogRef
                        .read(dedicatedModeProvider.notifier)
                        .setKeepScreenAwake(v),
                  ),
                  const Divider(),
                  ListTile(
                    key: const Key('dedicated_change_pin_button'),
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.password_rounded),
                    title: const Text('Change Caregiver PIN'),
                    onTap: () => _showSetPinDialog(ctx, dialogRef, true),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Resume Child Mode'),
                ),
                FilledButton.icon(
                  key: const Key('exit_dedicated_mode_button'),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.red.shade700,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.exit_to_app_rounded),
                  label: const Text('Exit Dedicated Mode'),
                  onPressed: () async {
                    await dialogRef
                        .read(dedicatedModeProvider.notifier)
                        .deactivate();
                    if (ctx.mounted) {
                      Navigator.of(ctx).pop();
                    }
                  },
                ),
              ],
            );
          },
        );
      },
    ),
  );
}
