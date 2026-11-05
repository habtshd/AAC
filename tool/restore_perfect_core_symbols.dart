// ignore_for_file: avoid_print
import 'dart:io';

Future<void> main() async {
  final outDir = Directory('scratch/restored_core');
  if (!outDir.existsSync()) outDir.createSync(recursive: true);

  final symbols = ['yes', 'no', 'what', 'who', 'where', 'when', 'thank_you'];

  for (final name in symbols) {
    final res = await Process.run('git', ['show', 'ccb519a:assets/symbols/$name.png'], stdoutEncoding: null);
    if (res.exitCode == 0) {
      final bytes = res.stdout as List<int>;
      await File('${outDir.path}/$name.png').writeAsBytes(bytes);
      print('Restored $name.png (${bytes.length} bytes)');
    } else {
      print('Failed to restore $name: ${res.stderr}');
    }
  }
}
