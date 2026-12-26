import 'dart:io';

import 'package:ethiopian_aac/services/auth_token_store.dart';
import 'package:ethiopian_aac/services/voice_pack_store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('sign-in survives a restart; a single clip is not a downloaded pack',
      () async {
    final dir = Directory.systemTemp.createTempSync('aac_session_');
    addTearDown(() => dir.deleteSync(recursive: true));
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => dir.path,
    );

    await initAuthTokenStore();
    writeAuthToken('abc');
    final file = File('${dir.path}/account_session.json');
    for (var i = 0; i < 100 && !file.existsSync(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(file.readAsStringSync(), contains('abc'));

    // What a fresh start does: read the file back.
    file.writeAsStringSync('{"token":"from-disk","ready":true}');
    await initAuthTokenStore();
    expect(readAuthToken(), 'from-disk');

    await storeVoicePackFile(
        'om_female', 'hello.mp3', Uint8List.fromList([1, 2]));
    expect(await isVoicePackDownloaded('om_female'), isFalse);
    await storeVoicePackFile(
        'om_female', kVoicePackCompleteMarker, Uint8List.fromList([1]));
    expect(await isVoicePackDownloaded('om_female'), isTrue);
  });
}
