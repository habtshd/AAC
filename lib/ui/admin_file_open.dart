import 'admin_file_open_stub.dart'
    if (dart.library.js_interop) 'admin_file_open_web.dart';

void openOrDownload(String url, String filename, {bool download = false}) =>
    openOrDownloadImpl(url, filename, download: download);
