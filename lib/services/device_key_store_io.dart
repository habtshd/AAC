import 'dart:io';

import 'package:path_provider/path_provider.dart';

final Map<String, String> _memory = <String, String>{};

Future<File?> _file(String name) async {
  try {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}${Platform.pathSeparator}aac_$name.txt');
  } catch (_) {
    return null; // e.g. unit tests without plugins: fall back to memory
  }
}

Future<String?> readDeviceValueImpl(String name) async {
  final f = await _file(name);
  if (f != null) {
    try {
      if (await f.exists()) {
        final v = (await f.readAsString()).trim();
        if (v.isNotEmpty) return v;
      }
    } catch (_) {}
  }
  return _memory[name];
}

Future<void> writeDeviceValueImpl(String name, String? value) async {
  if (value == null || value.isEmpty) {
    _memory.remove(name);
  } else {
    _memory[name] = value;
  }
  final f = await _file(name);
  if (f == null) return;
  try {
    if (value == null || value.isEmpty) {
      if (await f.exists()) await f.delete();
    } else {
      await f.writeAsString(value, flush: true);
    }
  } catch (_) {}
}
