// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

Future<void> main() async {
  final client = HttpClient();

  final words = [
    // Feelings
    'happy', 'very happy', 'shy', 'bored', 'fall down', 'sleepy', 'thinking', 'confused',
    'scared', 'calm', 'sad', 'angry', 'sick', 'tired', 'hungry', 'thirsty', 'hot', 'cold',
    'surprised', 'proud', 'nervous', 'brave', 'excited', 'embarrassed', 'lonely',
    
    // Objects
    'sweater', 'shoes', 'pen', 'pencil', 'balloon', 'bag', 'toy', 'dress', 'glasses',
    'pants', 'chair', 'table', 'window', 'door', 'phone', 'socks', 'scarf', 'eraser',
    'sharpener', 'book', 'bed', 'blanket', 'cup', 'spoon', 'soap', 'toothbrush',
    'jacket', 'hat', 'scissors', 'ruler', 'clock', 'plate', 'fork', 'towel', 'comb', 'ball', 'car',
    
    // People
    'mother', 'father', 'brother', 'sister', 'uncle', 'aunt', 'grandmother', 'grandfather',
    'baby', 'cousin', 'family', 'police officer', 'doctor', 'neighbor', 'teacher', 'student',
    'friend', 'nurse', 'driver', 'boy', 'girl', 'man', 'woman', 'child', 'classmate',
    'farmer', 'security guard', 'priest', 'imam',
    
    // Greetings & Social
    'hello', 'goodbye', 'welcome', 'thank you', 'sorry', 'please', 'good morning',
    'good afternoon', 'good evening', 'good night', 'how are you', 'congratulations',
    'peace', 'take care', 'excuse me', 'no problem', 'have a nice day', 'god bless you'
  ];

  final results = <String, List<Map<String, dynamic>>>{};

  for (final word in words) {
    try {
      final uri = Uri.parse('https://api.arasaac.org/v1/pictograms/en/bestsearch/${Uri.encodeComponent(word)}');
      final req = await client.getUrl(uri);
      final resp = await req.close();
      if (resp.statusCode == 200) {
        final body = await resp.transform(utf8.decoder).join();
        final list = jsonDecode(body) as List<dynamic>;
        results[word] = list.take(3).map((item) {
          final m = item as Map<String, dynamic>;
          final kws = (m['keywords'] as List?)?.map((k) => k['keyword']).take(3).toList();
          return {
            'id': m['_id'],
            'kws': kws,
            'cats': m['categories'],
          };
        }).toList();
      }
    } catch (_) {}
  }

  client.close();
  await File('scratch/batch2_results.json').writeAsString(jsonEncode(results));
  print('Done checking ${results.length} words. Saved to scratch/batch2_results.json');
}

