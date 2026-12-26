import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Phase 8: Android Release Pipeline & Security Hardening', () {
    test('1. Application Version & Description Metadata', () async {
      final pubspec = await File('pubspec.yaml').readAsString();
      expect(pubspec.contains(RegExp(r'version: \d+\.\d+\.\d+\+\d+')), isTrue,
          reason: 'pubspec must declare a version with a build number');
      expect(pubspec.contains('Offline-first Amharic Augmentative and Alternative Communication (AAC)'), isTrue,
          reason: 'Professional non-prototype description required');
    });

    test('2. Android SDK Compatibility (minSdk 21+, targetSdk 35+, compileSdk 35+)', () async {
      final gradleKts = await File('android/app/build.gradle.kts').readAsString();
      expect(gradleKts.contains('compileSdk = 36') || gradleKts.contains('compileSdk = 35'), isTrue,
          reason: 'compileSdk must target modern Android 15/16 SDK');
      expect(gradleKts.contains('minSdk = 21') || gradleKts.contains('minSdk = flutter.minSdkVersion'), isTrue,
          reason: 'minSdk must support Android 5.0+');
      expect(gradleKts.contains('targetSdk = 35'), isTrue,
          reason: 'targetSdk must meet Google Play Android 14/15 requirements');
      expect(gradleKts.contains('namespace = "et.aac.ethiopian_aac"'), isTrue);
      expect(gradleKts.contains('applicationId = "et.aac.ethiopian_aac"'), isTrue);
    });

    test('3. Release Signing Security (No debug keys, key.properties ignored in Git)', () async {
      final gradleKts = await File('android/app/build.gradle.kts').readAsString();
      expect(gradleKts.contains('signingConfig = signingConfigs.getByName("debug")'), isFalse,
          reason: 'Release builds must NEVER be signed with debug keys');
      expect(gradleKts.contains('key.properties'), isTrue,
          reason: 'Release configuration must support secure key.properties');

      final gitignore = await File('.gitignore').readAsString();
      expect(gitignore.contains('key.properties'), isTrue,
          reason: 'key.properties must be excluded from Git');
      expect(gitignore.contains('*.jks') || gitignore.contains('*.keystore'), isTrue,
          reason: 'Keystores must be excluded from Git');

      final exampleKey = File('android/key.properties.example');
      expect(exampleKey.existsSync(), isTrue,
          reason: 'A template example key.properties must exist for developers');
    });

    test('4. Proguard / R8 Minification Keep Rules', () async {
      final proguardFile = File('android/app/proguard-rules.pro');
      expect(proguardFile.existsSync(), isTrue);

      final rules = await proguardFile.readAsString();
      expect(rules.contains('com.tekartik.sqflite'), isTrue, reason: 'Must protect SQLite');
      expect(rules.contains('xyz.luan.audioplayers'), isTrue, reason: 'Must protect Audioplayers');
      expect(rules.contains('com.llfbandit.record'), isTrue, reason: 'Must protect Record');
      expect(rules.contains('android.speech.tts'), isTrue, reason: 'Must protect native TTS');
    });

    test('5. Security & Privacy (Cleartext disabled, No Camera, Localized Audio)', () async {
      final manifest = await File('android/app/src/main/AndroidManifest.xml').readAsString();
      expect(manifest.contains('android:usesCleartextTraffic="false"'), isTrue);
      expect(manifest.contains('android.permission.ACCESS_NETWORK_STATE'), isFalse);
      expect(manifest.contains('android.permission.CAMERA'), isFalse);
      expect(manifest.contains('android.permission.RECORD_AUDIO'), isTrue,
          reason: 'Only local audio recording for custom vocabulary');
    });
  });
}

