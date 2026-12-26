import 'package:flutter/material.dart';

import '../services/account_api.dart';

/// "My devices": the devices using this PRO account, with a way to free a
/// place. Returns true when a device was removed.
Future<bool> showAccountDevicesDialog(
  BuildContext context,
  AccountApi api,
  String Function(String en, String am, String om, String ti) t,
) async {
  var changed = false;
  await showDialog<void>(
    context: context,
    builder: (_) =>
        _AccountDevicesDialog(api: api, t: t, onRemoved: () => changed = true),
  );
  return changed;
}

class _AccountDevicesDialog extends StatefulWidget {
  const _AccountDevicesDialog(
      {required this.api, required this.t, required this.onRemoved});

  final AccountApi api;
  final String Function(String en, String am, String om, String ti) t;
  final VoidCallback onRemoved;

  @override
  State<_AccountDevicesDialog> createState() => _AccountDevicesDialogState();
}

class _AccountDevicesDialogState extends State<_AccountDevicesDialog> {
  Map<dynamic, dynamic>? _data;
  String? _error;
  int? _confirming;
  bool _busy = true;

  @override
  void initState() {
    super.initState();
    _run(widget.api.accountDevices);
  }

  Future<bool> _run(Future<Map<dynamic, dynamic>> Function() call) async {
    if (!_busy) {
      setState(() {
        _busy = true;
        _error = null;
      });
    }
    var ok = false;
    try {
      _data = await call();
      _confirming = null;
      ok = true;
    } on AccountApiException catch (e) {
      _error = e.message;
    }
    if (mounted) setState(() => _busy = false);
    return ok;
  }

  Future<void> _remove(int id) async {
    if (await _run(() => widget.api.removeAccountDevice(id))) {
      widget.onRemoved();
    }
  }

  String _date(Object? ms) => ms is num
      ? DateTime.fromMillisecondsSinceEpoch(ms.toInt())
          .toString()
          .split(' ')
          .first
      : '';

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final scheme = Theme.of(context).colorScheme;
    final data = _data;
    final devices = [
      for (final d in (data?['devices'] as List? ?? const []))
        if (d is Map) d,
    ];
    final limit = (data?['limit'] as num?)?.toInt() ?? 2;
    return AlertDialog(
      title: Text(t('My devices', 'የእኔ መሣሪያዎች', 'Meeshaalee koo', 'መሳርሒታተይ')),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (data != null)
                Text(t(
                    'PRO works on $limit devices. In use: ${devices.length} of $limit.',
                    'PRO በ$limit መሣሪያዎች ላይ ይሰራል። በጥቅም ላይ፦ ${devices.length} ከ$limit።',
                    'PRO meeshaalee $limit irratti hojjeta. Itti fayyadamaa jiru: ${devices.length} / $limit.',
                    'PRO ኣብ $limit መሳርሒታት ይሰርሕ። ኣብ ጥቕሚ ዘሎ፦ ${devices.length} ካብ $limit።')),
              for (final d in devices) ...[
                const Divider(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${d['name']}',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700)),
                          Text(
                            d['current'] == true
                                ? t('This device', 'ይህ መሣሪያ', 'Meeshaa kana',
                                    'እዚ መሳርሒ')
                                : '${t('Last used', 'መጨረሻ የተጠቀሙበት', 'Dhuma kan fayyadame', 'ንመወዳእታ ዝተጠቕመ')}: ${_date(d['last_seen_at'])}',
                            style: TextStyle(color: scheme.outline),
                          ),
                        ],
                      ),
                    ),
                    if (d['current'] != true && _confirming != d['id'])
                      OutlinedButton(
                        key: Key('device_remove_${d['id']}'),
                        style: OutlinedButton.styleFrom(
                            minimumSize: const Size(88, 48)),
                        onPressed: _busy
                            ? null
                            : () => setState(
                                () => _confirming = (d['id'] as num).toInt()),
                        child: Text(t('Remove', 'አስወግድ', 'Haqi', 'ኣውጽእ')),
                      ),
                  ],
                ),
                if (_confirming == d['id']) ...[
                  const SizedBox(height: 8),
                  Text(t(
                      'That device will be signed out and lose PRO. Talking still works on it. Removals left this month: ${data?['removals_left']}.',
                      'ያ መሣሪያ ይወጣል፣ PROንም ያጣል። መናገር ግን ይሰራል። በዚህ ወር የቀሩ ማስወገጃዎች፦ ${data?['removals_left']}።',
                      'Meeshaan sun ni ba\'a, PRO ni dhaba. Dubbachuun garuu ni hojjeta. Ji\'a kana kan hafe: ${data?['removals_left']}.',
                      'እቲ መሳርሒ ክወጽእ እዩ፣ PRO ድማ ይስእን። ምዝራብ ግን ይሰርሕ። ኣብዚ ወርሒ ዝተረፈ፦ ${data?['removals_left']}።')),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    FilledButton(
                      key: const Key('device_remove_confirm'),
                      style: FilledButton.styleFrom(
                          backgroundColor: scheme.error,
                          minimumSize: const Size(120, 48)),
                      onPressed: _busy
                          ? null
                          : () => _remove((d['id'] as num).toInt()),
                      child: Text(t('Yes, remove', 'አዎ፣ አስወግድ', 'Eeyyee, haqi',
                          'እወ፣ ኣውጽእ')),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                          minimumSize: const Size(88, 48)),
                      onPressed: _busy
                          ? null
                          : () => setState(() => _confirming = null),
                      child: Text(t('Cancel', 'ሰርዝ', 'Dhiisi', 'ሰርዝ')),
                    ),
                  ]),
                ],
              ],
              if (_busy)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(child: CircularProgressIndicator()),
                ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(_error!, style: TextStyle(color: scheme.error)),
                ),
            ],
          ),
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(t('Done', 'ተጠናቋል', 'Xumurame', 'ተወዲኡ')),
        ),
      ],
    );
  }
}
