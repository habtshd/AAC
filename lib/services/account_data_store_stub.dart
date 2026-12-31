String? _data;

Future<String?> readAccountDataImpl() async => _data;

Future<void> writeAccountDataImpl(String data) async => _data = data;

// Only the web app sends its changes to the server.
Future<String?> readPendingOpsImpl(String ownerId) async => null;

Future<void> writePendingOpsImpl(String ownerId, String? data) async {}
