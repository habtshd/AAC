// ignore: depend_on_referenced_packages
import 'package:web/web.dart' as web;

/// Opens [url] in a new tab, or asks the browser to save it as [filename].
void openOrDownloadImpl(String url, String filename, {bool download = false}) {
  final a = web.HTMLAnchorElement()
    ..href = url
    ..target = '_blank'
    ..rel = 'noopener';
  if (download) a.download = filename;
  web.document.body?.append(a);
  a.click();
  a.remove();
}
