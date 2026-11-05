// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

void main() async {
  final client = HttpClient();
  for (final term in ['porridge', 'oatmeal', 'cereal', 'hot cereal']) {
    final sUri = Uri.parse('https://api.arasaac.org/v1/pictograms/en/bestsearch/${Uri.encodeComponent(term)}');
    final sReq = await client.getUrl(sUri);
    final sResp = await sReq.close();
    final sBody = await sResp.transform(utf8.decoder).join();
    final sList = jsonDecode(sBody) as List;
    print('$term: ${sList.take(2).map((x) => '${x['_id']}: ${(x['keywords'] as List?)?.map((k)=>k['keyword']).take(2).toList()}').toList()}');
  }
  client.close();
}

