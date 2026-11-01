import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ethiopian_aac/app.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('AacApp widget definition test', () {
    const app = AacApp();
    expect(app, isNotNull);
  });

  test('AssetManifest loads assets correctly', () async {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    final assets = manifest.listAssets();
    expect(assets, isNotEmpty);
  });
}
