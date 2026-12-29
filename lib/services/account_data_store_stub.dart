String? _data;

Future<String?> readAccountDataImpl() async => _data;

Future<void> writeAccountDataImpl(String data) async => _data = data;
