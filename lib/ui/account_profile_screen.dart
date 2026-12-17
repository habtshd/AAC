import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../services/web_user_identity.dart';

/// Profile & account page: shows the account ID, a display name, and the
/// account type (caregiver, clinical or admin). Saved to the server per user.
class AccountProfileScreen extends StatefulWidget {
  const AccountProfileScreen({super.key, this.lang = 'en'});

  /// Active app language (`en`, `am`, `om`, `ti`).
  final String lang;

  @override
  State<AccountProfileScreen> createState() => _AccountProfileScreenState();
}

class _AccountProfileScreenState extends State<AccountProfileScreen> {
  static const List<String> _accountTypes = ['caregiver', 'clinical', 'admin'];

  final TextEditingController _nameController = TextEditingController();
  String _accountType = 'caregiver';
  String _userId = '';
  String? _createdAt;
  bool _loading = true;
  bool _saving = false;
  String? _error;
  String? _status;

  late final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 6),
      receiveTimeout: const Duration(seconds: 12),
      headers: <String, dynamic>{'X-AAC-User-Id': getWebUserId()},
    ),
  );

  String t(String en, String am, String om, String ti) => switch (widget.lang) {
        'en' => en,
        'om' => om,
        'ti' => ti,
        _ => am,
      };

  String _typeLabel(String type) => switch (type) {
        'clinical' => t('Clinical', 'ክሊኒካዊ', 'Kiliinikaa', 'ክሊኒካዊ'),
        'admin' => t('Admin', 'አስተዳዳሪ', 'Bulchaa', 'ኣመሓዳሪ'),
        _ => t('Caregiver', 'አሳዳጊ', 'Kunuunsaa', 'ኣላዪ'),
      };

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final resp = await _dio.get<dynamic>('/api/account');
      final data = resp.data;
      if (data is Map) {
        setState(() {
          _userId = (data['id'] ?? '').toString();
          final type = (data['account_type'] ?? 'caregiver').toString();
          _accountType = _accountTypes.contains(type) ? type : 'caregiver';
          _nameController.text = (data['display_name'] ?? '').toString();
          final created = data['created_at'];
          _createdAt = created == null
              ? null
              : DateTime.fromMillisecondsSinceEpoch(
                      (created as num).toInt())
                  .toLocal()
                  .toString()
                  .split(' ')
                  .first;
          _loading = false;
        });
      } else {
        throw const FormatException('unexpected response');
      }
    } catch (_) {
      setState(() {
        _loading = false;
        _error = t(
          'Could not load your account. Connect to the internet and try again.',
          'መለያዎን መጫን አልተቻለም። ኢንተርኔት ያገናኙና ደግመው ይሞክሩ።',
          'Akkaawuntii kee fe\'uu hin danda\'amne. Interneetii qabsiisi, irra deebi\'i yaali.',
          'ኣካውንትካ ምጽዓን ኣይከኣለን። ኢንተርነት ኣራኽብ፣ ደጊምካ ፈትን።',
        );
      });
    }
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _status = null;
      _error = null;
    });
    try {
      await _dio.post<dynamic>(
        '/api/account',
        data: <String, dynamic>{
          'account_type': _accountType,
          'display_name': _nameController.text.trim(),
        },
      );
      setState(() {
        _saving = false;
        _status = t('Saved.', 'ተቀምጧል።', 'Kuufameera.', 'ተቐሚጡ።');
      });
    } catch (_) {
      setState(() {
        _saving = false;
        _error = t(
          'Could not save. Check your connection and try again.',
          'ማስቀመጥ አልተቻለም። ግንኙነትዎን ያረጋግጡና ደግመው ይሞክሩ።',
          'Kuufachuu hin danda\'amne. Quunnamtii keessan mirkaneeffadhaa, irra deebi\'aa yaali.',
          'ምቕማጥ ኣይከኣለን። ርክብካ ኣረጋግጽ፣ ደጊምካ ፈትን።',
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(t('Profile & Account', 'መገለጫ እና መለያ',
            'Ibsa fi Akkaawuntii', 'መግለጺን ኣካውንትን')),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      _error!,
                      key: const Key('account_error'),
                      style: const TextStyle(color: Colors.red),
                    ),
                  ),
                Text(
                  t('Account ID', 'የመለያ ቁጥር', 'Lakkoofsa akkaawuntii',
                      'ቁጽሪ ኣካውንት'),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                Text(
                  _userId.isEmpty ? '—' : _userId,
                  key: const Key('account_user_id'),
                ),
                if (_createdAt != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    t('Created: $_createdAt', 'የተፈጠረበት: $_createdAt',
                        'Uumame: $_createdAt', 'ዝተፈጠረሉ: $_createdAt'),
                  ),
                ],
                const SizedBox(height: 20),
                TextField(
                  key: const Key('account_display_name'),
                  controller: _nameController,
                  maxLength: 60,
                  decoration: InputDecoration(
                    labelText: t('Display name', 'የሚታየው ስም',
                        'Maqaa agarsiifamu', 'ዝረኤ ስም'),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  t('Account type', 'የመለያ ዓይነት', 'Gosa akkaawuntii',
                      'ዓይነት ኣካውንት'),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final type in _accountTypes)
                      ChoiceChip(
                        key: Key('account_type_$type'),
                        label: Text(_typeLabel(type)),
                        selected: _accountType == type,
                        onSelected: (_) => setState(() {
                          _accountType = type;
                          _status = null;
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 24),
                FilledButton(
                  key: const Key('account_save_btn'),
                  onPressed: _saving ? null : _save,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(56),
                  ),
                  child: Text(_saving
                      ? t('Saving…', 'በማስቀመጥ ላይ…', 'Kuufachaa jira…',
                          'ኣብ ምቕማጥ…')
                      : t('Save', 'አስቀምጥ', 'Kuusi', 'ቐምጥ')),
                ),
                if (_status != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(_status!, key: const Key('account_status')),
                  ),
              ],
            ),
    );
  }
}
