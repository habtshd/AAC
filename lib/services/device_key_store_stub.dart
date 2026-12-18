final Map<String, String> _memory = <String, String>{};

Future<String?> readDeviceValueImpl(String name) async => _memory[name];

Future<void> writeDeviceValueImpl(String name, String? value) async {
  if (value == null) {
    _memory.remove(name);
  } else {
    _memory[name] = value;
  }
}
