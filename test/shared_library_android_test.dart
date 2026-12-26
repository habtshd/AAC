import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ethiopian_aac/app_config.dart';
import 'package:ethiopian_aac/services/shared_library_service.dart';

class _Server implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    if (options.path.endsWith('/api/library')) {
      return ResponseBody.fromString(
        jsonEncode({
          'items': [
            {
              'id': 1,
              'owner_id': 'UA0001',
              'label_am': 'ዳቦ',
              'image_path': '/api/media/images/abc',
              'audio_am_path': null,
              'created_at': 1,
            }
          ]
        }),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    return ResponseBody.fromBytes([1, 2, 3], 200, headers: {
      Headers.contentTypeHeader: ['image/png'],
    });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('The installed app lists the server library and saves its files',
      () async {
    final dir = Directory.systemTemp.createTempSync('library_test');
    addTearDown(() => dir.deleteSync(recursive: true));
    final service = SharedLibraryService.withServer(
        Dio()..httpClientAdapter = _Server(), dir);

    final item = (await service.fetchItems()).single;
    expect(item.imagePath, '${aacWorkerBase()}/api/media/images/abc');

    final saved = await service.saveForOffline(item.imagePath);
    expect(saved, endsWith('.png'));
    expect(File(saved!).readAsBytesSync(), [1, 2, 3]);
    expect(await service.saveForOffline('symbols/eat.png'), 'symbols/eat.png');
    expect(await service.saveForOffline(null), isNull);
  });
}
