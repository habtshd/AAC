import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';

import '../app_config.dart';

// Native (Android, desktop) equivalent of the web identity. The user ID and
// installation ID live in one small JSON file in the app's support folder, so
// they survive restarts. The server needs both to serve per-device features
// such as the male voice.

String? _userId;
String? _installId;

String _randomHex(int bytes) {
  final rng = Random.secure();
  return List<int>.generate(bytes, (_) => rng.nextInt(256))
      .map((b) => b.toRadixString(16).padLeft(2, '0'))
      .join();
}

Future<File> _identityFile() async {
  final dir = await getApplicationSupportDirectory();
  await dir.create(recursive: true);
  return File('${dir.path}/device_identity.json');
}

String getInstallIdImpl() => _installId ??= _randomHex(16);

String getWebUserIdImpl() => _userId ?? 'local_user';

void setWebUserIdImpl(String id) {
  final clean = id.trim();
  if (clean.isEmpty) return;
  _userId = clean;
  // Persist in the background; the caller reloads the app right after.
  _identityFile().then((f) => f.writeAsString(
      jsonEncode({'userId': clean, 'installId': getInstallIdImpl()})));
}

void reloadAppImpl() {
  // Native apps have no page to reload; the new ID is used on next request.
}

/// Loads (or creates) this device's identity and binds its installation on the
/// server. Called once at startup from main().
Future<void> ensureWebUserIdImpl() async {
  try {
    final file = await _identityFile();
    var userId = '';
    var installId = '';
    if (await file.exists()) {
      final saved = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      userId = (saved['userId'] ?? '').toString();
      installId = (saved['installId'] ?? '').toString();
    }
    if (!RegExp(r'^[a-f0-9]{32}$').hasMatch(installId)) {
      installId = _randomHex(16);
    }
    _installId = installId;
    // Saved before going online: a new ID at every offline start would look
    // like a new device each time.
    await file.writeAsString(
        jsonEncode({'userId': userId, 'installId': installId}));

    final isLegacy = userId.startsWith('u_');
    if (userId.isEmpty || isLegacy) {
      final resp = await _dio().post<dynamic>(
        '/api/user/new',
        data: <String, dynamic>{
          if (isLegacy) 'legacy_id': userId,
          'client_device_id': installId,
        },
        options: Options(headers: {'X-AAC-Install-Id': installId}),
      );
      final data = resp.data;
      final id = data is Map ? data['id'] : null;
      if (id is String && id.trim().isNotEmpty) userId = id.trim();
    }
    if (userId.isNotEmpty) _userId = userId;

    // An empty sync request makes the server bind this installation to the
    // device, so later per-device requests (male voice) are recognised.
    if (_userId != null) {
      await _dio().post<dynamic>(
        '/api/sync/ops',
        data: <String, dynamic>{'ops': <dynamic>[]},
        options: Options(headers: {
          'X-AAC-User-Id': _userId,
          'X-AAC-Install-Id': installId,
        }),
      );
    }
    await file.writeAsString(
        jsonEncode({'userId': _userId ?? userId, 'installId': installId}));
  } catch (_) {
    // Offline or server error: the app keeps working with a local identity.
  }
}

Dio _dio() => Dio(BaseOptions(
      baseUrl: aacWorkerBase(),
      connectTimeout: const Duration(seconds: 3),
      receiveTimeout: const Duration(seconds: 3),
    ));

// The automatic-account prompt is web only.
bool _promptShown = false;

bool wasAccountPromptShownImpl() => _promptShown;

void markAccountPromptShownImpl() => _promptShown = true;
