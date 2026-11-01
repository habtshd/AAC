import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'data/database.dart';
import 'data/repository.dart';
import 'providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final db = await openAppDatabase();
  final repo = Repository(db);
  final settings = await repo.loadSettings();

  runApp(ProviderScope(
    overrides: [
      repositoryProvider.overrideWithValue(repo),
      initialSettingsProvider.overrideWithValue(settings),
    ],
    child: const AacApp(),
  ));
}
