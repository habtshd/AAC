// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

Future<void> main() async {
  final client = HttpClient();
  
  final candidates = {
    // Actions & Core Verbs
    'give': [28431, 17038, 17040, 16877],
    'receive': [17044, 17042, 39677, 10148],
    'help': [32648, 4570, 12252, 10141],
    'put_placed': [32757, 6989, 5447, 8166],
    'want': [5441, 31141, 32816, 36518],
    'stop': [7195, 7196, 7076],
    'finish': [28429, 5358, 15475],
    'see_look': [6564, 2474, 28673],
    'go_went': [8142, 2432, 24819],
    'come_came': [13356, 11708, 32669],
    'eat_ate': [6456, 2349, 28641],
    'drink_drank': [2276, 6061],
    'play_played': [23392, 6537, 2439],
    'sit_sitting': [6611, 25081],
    'wait_waited': [16697, 8109, 27547],
    
    // Places
    'home_house': [2317, 5957, 6964, 31386],
    'hospital': [36210, 36205, 3116, 6523],
    'market': [32942, 9117, 8986],
    'church': [3118, 6530, 30903],
    'mosque': [24177, 30395],
    'playground': [2859, 6204],
    'restroom': [5921, 6930, 15810],
    'pharmacy': [3313, 6497, 36835],
    'park': [2434, 2859, 5379],
    'shop': [9117, 32942, 8986],
    'restaurant': [32408, 10283, 11361],
    'room': [5988, 6211, 32234],
    'kitchen': [5965, 10752],
    'bus_stop': [2499, 35407],
    'library': [3065, 6063],
    'stadium': [5993],
    'airport': [3053, 6031],
    'cinema': [4602, 30387],
    'bank': [3062, 6055],
    'post_office': [3086, 6464],
    'swimming_pool': [2850, 6568],
    'zoo': [4773, 32418],
    'village': [2823, 38586],
    'city': [2704, 5963],
    'bridge': [5557, 6194],

    // Body & Health
    'toe': [26035, 7284],
    'medicine': [8163, 8359],
    'head': [2410, 2669],
    'eye': [2715, 6564],
    'ear': [2704],
    'mouth': [2736],
    'teeth': [2806],
    'hand': [2928, 27210],
    'foot': [25327, 2728],
    'stomach': [2786],
    'nose': [2742],
    'hair': [2724, 38989],
    'arm': [2669],
    'leg': [2728],
    'finger': [2719],
    'knee': [2810],
    'bandage': [2708],
    'face': [2717],
    'shoulder': [2795],
    'back_body': [2673],
    'chest': [2853],
    'tongue': [2808],
    'neck': [2738],
    'elbow': [2707],
    'fever': [2789],
    'pain': [2746],
    'injection': [5601, 32340],

    // Animals
    'mouse': [2546],
    'pig': [2327],
    'leopard': [2942],
    'dog': [2314],
    'cat': [2383],
    'cow': [2393],
    'sheep': [2488],
    'chicken': [2379],
    'bird': [2366],
    'horse': [2419],
    'donkey': [2400],
    'lion': [2429],
    'goat': [2413],
    'rabbit': [2460],
    'fish': [2408],
    'duck': [2402],
    'elephant': [2405],
    'monkey': [2433],
    'bee': [2363],
    'camel': [2372],
    'zebra': [2498],
    'giraffe': [2412],
    'frog': [2411],
    'butterfly': [2370],
    'snake': [2480],
    'turtle': [2490],
    'ant': [2357],
  };

  final previewDir = Directory('scratch/preview_images');
  if (!previewDir.existsSync()) previewDir.createSync(recursive: true);

  final html = StringBuffer();
  html.writeln('<!DOCTYPE html><html><head><meta charset="utf-8"><title>ARASAAC Preview</title>');
  html.writeln('<style>');
  html.writeln('body { font-family: sans-serif; background: #f0f2f5; padding: 20px; }');
  html.writeln('.group { background: white; margin-bottom: 20px; padding: 15px; border-radius: 8px; box-shadow: 0 1px 3px rgba(0,0,0,0.1); }');
  html.writeln('.group h3 { margin-top: 0; color: #1976D2; }');
  html.writeln('.items { display: flex; flex-wrap: wrap; gap: 15px; }');
  html.writeln('.card { border: 1px solid #ddd; border-radius: 6px; padding: 8px; text-align: center; width: 140px; background: #fafafa; }');
  html.writeln('.card img { width: 120px; height: 120px; object-fit: contain; }');
  html.writeln('.card .id { font-weight: bold; font-size: 13px; color: #333; margin-top: 4px; }');
  html.writeln('.card .kw { font-size: 11px; color: #666; word-break: break-word; }');
  html.writeln('</style></head><body>');
  html.writeln('<h1>ARASAAC Visual Quality Audit</h1>');

  for (final entry in candidates.entries) {
    final name = entry.key;
    final ids = entry.value;
    html.writeln('<div class="group"><h3>$name</h3><div class="items">');
    
    for (final id in ids) {
      final imgFile = File('${previewDir.path}/$id.png');
      String kwString = '';
      if (!imgFile.existsSync()) {
        try {
          final uri = Uri.parse('https://static.arasaac.org/pictograms/$id/${id}_500.png');
          final req = await client.getUrl(uri);
          final resp = await req.close();
          if (resp.statusCode == 200) {
            final bytes = await resp.fold<List<int>>([], (p, e) => p..addAll(e));
            await imgFile.writeAsBytes(bytes);
          }
        } catch (_) {}
      }

      // get keyword metadata
      try {
        final metaUri = Uri.parse('https://api.arasaac.org/v1/pictograms/en/$id');
        final mreq = await client.getUrl(metaUri);
        final mresp = await mreq.close();
        if (mresp.statusCode == 200) {
          final mbody = await mresp.transform(utf8.decoder).join();
          final mjson = jsonDecode(mbody) as Map<String, dynamic>;
          final kws = (mjson['keywords'] as List?)?.map((k) => k['keyword']).take(3).toList();
          kwString = kws?.join(', ') ?? '';
        }
      } catch (_) {}

      final base64Img = imgFile.existsSync() ? base64Encode(imgFile.readAsBytesSync()) : '';
      html.writeln('<div class="card">');
      if (base64Img.isNotEmpty) {
        html.writeln('<img src="data:image/png;base64,$base64Img" />');
      } else {
        html.writeln('<div style="height:120px;display:flex;align-items:center;justify-content:center;color:red;">Error</div>');
      }
      html.writeln('<div class="id">ID: $id</div>');
      html.writeln('<div class="kw">$kwString</div>');
      html.writeln('</div>');
    }
    html.writeln('</div></div>');
    print('Processed candidate group: $name');
  }

  html.writeln('</body></html>');
  client.close();

  final outHtml = File('scratch/arasaac_audit.html');
  await outHtml.writeAsString(html.toString());
  print('HTML audit written to scratch/arasaac_audit.html');
}

