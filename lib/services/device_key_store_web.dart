import 'package:web/web.dart' as web;

Future<String?> readDeviceValueImpl(String name) async {
  try {
    final v = web.window.localStorage.getItem('aac_$name');
    return (v == null || v.isEmpty) ? null : v;
  } catch (_) {
    return null;
  }
}

Future<void> writeDeviceValueImpl(String name, String? value) async {
  try {
    if (value == null || value.isEmpty) {
      web.window.localStorage.removeItem('aac_$name');
    } else {
      web.window.localStorage.setItem('aac_$name', value);
    }
  } catch (_) {}
}
