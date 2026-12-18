import 'device_key_store_stub.dart'
    if (dart.library.js_interop) 'device_key_store_web.dart'
    if (dart.library.io) 'device_key_store_io.dart';

/// Small private key/value store that lives on THIS device only (browser
/// `localStorage` on web, an app-private file on mobile/desktop). It holds the
/// random installation key and the server-assigned device id. It is deliberately
/// not part of the synced settings, exports or backups.
Future<String?> readDeviceValue(String name) => readDeviceValueImpl(name);

Future<void> writeDeviceValue(String name, String? value) =>
    writeDeviceValueImpl(name, value);
