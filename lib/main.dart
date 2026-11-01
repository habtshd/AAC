import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'data/database.dart';
import 'data/repository.dart';
import 'providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    final db = await openAppDatabase();
    final repo = Repository(db);
    final settings = await repo.loadSettings();
    final pin = await repo.getSetting('edit_pin');

    runApp(ProviderScope(
      overrides: [
        repositoryProvider.overrideWithValue(repo),
        initialSettingsProvider.overrideWithValue(settings),
        editPinProvider.overrideWith((ref) => pin),
      ],
      child: const AacApp(),
    ));
  } catch (e) {
    runApp(DatabaseErrorApp(
      error: e.toString(),
      onRetry: () => main(),
    ));
  }
}
