import 'dart:io';

import 'package:path_provider/path_provider.dart';

Future<File> _file() async {
  final dir = await getApplicationSupportDirectory();
  await dir.create(recursive: true);
  return File('${dir.path}/account_data.json');
}

Future<String?> readAccountDataImpl() async {
  final file = await _file();
  return await file.exists() ? file.readAsString() : null;
}

Future<void> writeAccountDataImpl(String data) async {
  // Written whole to a second file first: a half-written one would forget
  // which account the first tiles belong to.
  final file = await _file();
  final next = File('${file.path}.new');
  await next.writeAsString(data, flush: true);
  await next.rename(file.path);
}

// Only the web app sends its changes to the server.
Future<String?> readPendingOpsImpl(String ownerId) async => null;

Future<void> writePendingOpsImpl(String ownerId, String? data) async {}
