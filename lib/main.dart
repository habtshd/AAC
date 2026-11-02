import 'dart:io' as io;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'data/database.dart';
import 'data/models.dart';
import 'data/repository.dart';
import 'providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  Repository repo;
  AppSettings settings;
  String? pin;

  final bool isDesktopOrWeb = kIsWeb ||
      (!kIsWeb &&
          (io.Platform.isWindows ||
              io.Platform.isMacOS ||
              io.Platform.isLinux));

  if (isDesktopOrWeb) {
    repo = await InMemoryRepository.loadFromSeed();
    settings = await repo.loadSettings();
    pin = await repo.getSetting('edit_pin');
  } else {
    try {
      final db = await openAppDatabase();
      repo = Repository(db);
      settings = await repo.loadSettings();
      pin = await repo.getSetting('edit_pin');
    } catch (e) {
      runApp(DatabaseErrorApp(
        error: e.toString(),
        onRetry: () => main(),
      ));
      return;
    }
  }

  runApp(ProviderScope(
    overrides: [
      repositoryProvider.overrideWithValue(repo),
      initialSettingsProvider.overrideWithValue(settings),
      editPinProvider.overrideWith((ref) => pin),
    ],
    child: const AacApp(),
  ));
}
