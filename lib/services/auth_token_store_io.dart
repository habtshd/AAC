import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

// Android / desktop: the sign-in is kept in one small file in the app's support
// folder, so it survives closing the app. Reading is synchronous, so the file
// is loaded once at start-up by [initAuthTokenStoreImpl].

String? _token;
bool _ready = false;
File? _file;
Future<void> _writes = Future<void>.value();

Future<void> initAuthTokenStoreImpl() async {
  try {
    final dir = await getApplicationSupportDirectory();
    await dir.create(recursive: true);
    final file = File('${dir.path}/account_session.json');
    _file = file;
    if (await file.exists()) {
      final saved = jsonDecode(await file.readAsString()) as Map;
      final token = saved['token']?.toString() ?? '';
      _token = token.isEmpty ? null : token;
      _ready = saved['ready'] == true;
    }
  } catch (_) {
    // Unreadable: the person signs in again.
  }
}

void _save() {
  final file = _file;
  if (file == null) return;
  final data = jsonEncode({'token': _token ?? '', 'ready': _ready});
  // One after another, so an older value never overwrites a newer one.
  _writes = _writes.then((_) async {
    try {
      await file.writeAsString(data, flush: true);
    } catch (_) {}
  });
}

String? readAuthTokenImpl() => _token;

void writeAuthTokenImpl(String? token) {
  _token = (token == null || token.isEmpty) ? null : token;
  _save();
}

bool readAccountReadyImpl() => _ready;

void setAccountReadyImpl(bool ready) {
  _ready = ready;
  _save();
}
