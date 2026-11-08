// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

class ActionGifSpec {
  final String id;
  final String actionDescription;
  final List<String> targetSlugs;

  const ActionGifSpec({
    required this.id,
    required this.actionDescription,
    required this.targetSlugs,
  });
}

/// Complete list of all 36 unique action/verb concepts covering all 50 action & verb
/// vocabulary slugs in assets/seed/vocabulary.json.
const List<ActionGifSpec> actionGifSpecs = [
  ActionGifSpec(
    id: 'drink',
    actionDescription:
        'a child holding a cup of water and tilting it to drink from the glass (frame 1: holding cup near mouth, frame 2: tilting cup to lips, frame 3: drinking water with tilted glass, frame 4: lowering cup with happy expression)',
    targetSlugs: ['drank', 'drank_verb', 'drink_action'],
  ),
  ActionGifSpec(
    id: 'eat',
    actionDescription:
        'a child eating food with a spoon from a bowl (frame 1: scooping food with spoon, frame 2: lifting spoon toward open mouth, frame 3: spoon entering mouth, frame 4: chewing happily)',
    targetSlugs: ['ate', 'eat_action'],
  ),
  ActionGifSpec(
    id: 'want',
    actionDescription:
        'a person reaching both hands forward eagerly toward a glowing star object to show wanting/desiring it (frame 1: hands at chest, frame 2: hands reaching halfway out, frame 3: hands clasping toward object, frame 4: bringing it close)',
    targetSlugs: ['want'],
  ),
  ActionGifSpec(
    id: 'stop',
    actionDescription:
        'a person extending an open palm forward in a clear STOP gesture (frame 1: hand raising up, frame 2: palm pushing forward, frame 3: full stop hand gesture with motion lines, frame 4: holding firm stop palm)',
    targetSlugs: ['stopped', 'stop'],
  ),
  ActionGifSpec(
    id: 'receive',
    actionDescription:
        'hands open receiving a gift box being lowered into them (frame 1: open hands waiting, frame 2: box descending toward hands, frame 3: hands catching and holding box, frame 4: bringing received box close)',
    targetSlugs: ['received'],
  ),
  ActionGifSpec(
    id: 'give',
    actionDescription:
        'a person extending their hands outward to give/offer an object to another persons hands (frame 1: holding object close, frame 2: extending arms forward, frame 3: placing object into receiving hands, frame 4: smiling after giving)',
    targetSlugs: ['gave', 'give_action'],
  ),
  ActionGifSpec(
    id: 'help',
    actionDescription:
        'one person extending a hand to help pull another person up (frame 1: reaching hand down, frame 2: clasping hands together, frame 3: pulling friend upward, frame 4: both standing together)',
    targetSlugs: ['helped', 'help_action', 'help_me'],
  ),
  ActionGifSpec(
    id: 'look',
    actionDescription:
        'a person looking intently with a hand shading their eyes and dotted sight lines moving forward (frame 1: turning head to look, frame 2: raising hand to brow, frame 3: leaning forward looking closely with sight lines, frame 4: wide-eyed discovery)',
    targetSlugs: ['saw', 'look_core', 'look_action'],
  ),
  ActionGifSpec(
    id: 'place',
    actionDescription:
        'a hand lowering and placing a block onto a table surface (frame 1: hand holding block above table, frame 2: lowering block down with arrow, frame 3: setting block flat on table, frame 4: hand releasing placed block)',
    targetSlugs: ['placed'],
  ),
  ActionGifSpec(
    id: 'walk',
    actionDescription:
        'a person walking forward in a smooth 4-frame walk cycle (frame 1: left leg stepping forward, frame 2: mid-stride passing position, frame 3: right leg stepping forward, frame 4: mid-stride passing position)',
    targetSlugs: ['went', 'go', 'walk'],
  ),
  ActionGifSpec(
    id: 'play',
    actionDescription:
        'a happy child playing and stacking colorful toy blocks (frame 1: picking up block, frame 2: lifting block over tower, frame 3: placing block on top of tower, frame 4: cheering with hands up)',
    targetSlugs: ['played', 'play'],
  ),
  ActionGifSpec(
    id: 'come',
    actionDescription:
        'a person waving their hand inward in a friendly "come here" gesture while stepping closer (frame 1: arm extended outward, frame 2: waving hand inward toward body, frame 3: stepping closer and beckoning, frame 4: welcoming gesture)',
    targetSlugs: ['came'],
  ),
  ActionGifSpec(
    id: 'sit',
    actionDescription:
        'a person bending knees to sit down on a chair (frame 1: standing in front of chair, frame 2: bending knees lowering body, frame 3: sitting down onto chair seat, frame 4: seated comfortably on chair)',
    targetSlugs: ['sitting', 'sit'],
  ),
  ActionGifSpec(
    id: 'wait',
    actionDescription:
        'a person waiting patiently while a clock hand ticks beside them (frame 1: standing with hands folded and clock at 12, frame 2: tapping foot lightly and clock at 3, frame 3: looking at clock at 6, frame 4: waiting calmly with clock at 9)',
    targetSlugs: ['waited', 'wait_action'],
  ),
  ActionGifSpec(
    id: 'finished',
    actionDescription:
        'a person crossing and sweeping both hands apart in the "all done / finished" sign with a checkmark appearing (frame 1: hands crossed in front of chest, frame 2: hands sweeping outward, frame 3: palms open wide with green checkmark appearing, frame 4: smiling all done pose)',
    targetSlugs: ['finished'],
  ),
  ActionGifSpec(
    id: 'open',
    actionDescription:
        'hands lifting the lid off a jar to open it (frame 1: hands gripping closed jar lid, frame 2: twisting lid loose, frame 3: lifting lid upward off the jar, frame 4: jar wide open with lid held above)',
    targetSlugs: ['open', 'open_action'],
  ),
  ActionGifSpec(
    id: 'close',
    actionDescription:
        'hands placing and pressing a lid down onto a jar to close it (frame 1: holding lid above open jar, frame 2: lowering lid onto jar rim, frame 3: pressing and twisting lid shut, frame 4: jar completely closed)',
    targetSlugs: ['close', 'close_action'],
  ),
  ActionGifSpec(
    id: 'like',
    actionDescription:
        'a smiling person giving an enthusiastic thumbs-up with a heart appearing (frame 1: smiling and raising hand, frame 2: thumb pointing up, frame 3: big thumbs-up with red heart popping up, frame 4: happy nod with thumbs-up)',
    targetSlugs: ['like'],
  ),
  ActionGifSpec(
    id: 'dont_like',
    actionDescription:
        'a person shaking their head and giving a thumbs-down gesture to show dislike (frame 1: frowning and raising hand, frame 2: turning thumb downward, frame 3: clear thumbs-down and head shake, frame 4: pushing hand away)',
    targetSlugs: ['dont_like'],
  ),
  ActionGifSpec(
    id: 'sleep',
    actionDescription:
        'a child sleeping peacefully on a pillow with floating Zzz letters rising up (frame 1: sleeping on pillow with small z, frame 2: chest breathing gently with Zz, frame 3: peaceful sleep with Zzz floating higher, frame 4: exhaling softly)',
    targetSlugs: ['sleep'],
  ),
  ActionGifSpec(
    id: 'run',
    actionDescription:
        'a person running fast in a 4-frame sprint cycle with motion lines (frame 1: pushing off back foot, frame 2: airborne mid-stride with arms pumping, frame 3: front foot landing forward, frame 4: driving knees and arms fast)',
    targetSlugs: ['run'],
  ),
  ActionGifSpec(
    id: 'wash',
    actionDescription:
        'hands rubbing together under running faucet water with soap bubbles (frame 1: water flowing onto hands, frame 2: rubbing palms together with soap foam, frame 3: scrubbing backs of hands with bubbles, frame 4: rinsing clean sparkling hands)',
    targetSlugs: ['wash'],
  ),
  ActionGifSpec(
    id: 'read',
    actionDescription:
        'a child holding an open book, eyes scanning across and flipping a page (frame 1: looking at left page of open book, frame 2: eyes scanning to right page, frame 3: hand turning page of book, frame 4: smiling while reading new page)',
    targetSlugs: ['read'],
  ),
  ActionGifSpec(
    id: 'write',
    actionDescription:
        'a hand holding a pencil and writing lines on a sheet of paper (frame 1: pencil touching top of paper, frame 2: hand moving across writing first line, frame 3: writing second line on paper, frame 4: finishing writing with neat lines visible)',
    targetSlugs: ['write'],
  ),
  ActionGifSpec(
    id: 'listen',
    actionDescription:
        'a person cupping their hand to their ear as musical sound waves travel toward the ear (frame 1: raising hand toward ear, frame 2: cupping ear as small sound wave appears, frame 3: leaning in as larger sound waves reach ear, frame 4: nodding happily at the sound)',
    targetSlugs: ['listen'],
  ),
  ActionGifSpec(
    id: 'draw',
    actionDescription:
        'a child drawing a colorful picture on paper with a crayon (frame 1: holding crayon to blank paper, frame 2: drawing a circle sun shape, frame 3: adding rays to the drawing, frame 4: holding up finished drawing proudly)',
    targetSlugs: ['draw'],
  ),
  ActionGifSpec(
    id: 'jump',
    actionDescription:
        'a person jumping high into the air and landing (frame 1: crouching down bending knees, frame 2: springing upward off the ground, frame 3: high in the air with arms and legs raised, frame 4: landing softly on feet)',
    targetSlugs: ['jump'],
  ),
  ActionGifSpec(
    id: 'stand',
    actionDescription:
        'a person rising up from a chair to stand upright (frame 1: seated on chair leaning forward, frame 2: pushing up with legs half-standing, frame 3: straightening body upright, frame 4: standing tall and balanced)',
    targetSlugs: ['stand'],
  ),
  ActionGifSpec(
    id: 'sing',
    actionDescription:
        'a person singing joyfully with musical notes floating out of their mouth (frame 1: opening mouth to sing with one music note, frame 2: singing with two colorful music notes floating out, frame 3: arms expressive with three music notes rising, frame 4: holding joyful high note)',
    targetSlugs: ['sing'],
  ),
  ActionGifSpec(
    id: 'dance',
    actionDescription:
        'a person dancing joyfully in a 4-frame dance motion (frame 1: arms raised swaying left, frame 2: stepping and clapping in center, frame 3: arms raised swaying right with lifted foot, frame 4: spinning pose with music notes)',
    targetSlugs: ['dance'],
  ),
  ActionGifSpec(
    id: 'cook',
    actionDescription:
        'a person stirring a warm pot on a stove with a wooden spoon and rising steam (frame 1: holding spoon in pot, frame 2: stirring spoon left with steam puff, frame 3: stirring spoon right with rising aroma waves, frame 4: lifting spoon to taste)',
    targetSlugs: ['cook'],
  ),
  ActionGifSpec(
    id: 'clean',
    actionDescription:
        'a person wiping a surface clean with a cloth and sparkles appearing (frame 1: placing cloth on messy spot, frame 2: wiping cloth to the right, frame 3: wiping cloth back to the left, frame 4: clean surface shining with sparkles)',
    targetSlugs: ['clean'],
  ),
  ActionGifSpec(
    id: 'take',
    actionDescription:
        'a hand reaching out, grasping an object from a table, and pulling it back (frame 1: open hand reaching toward object, frame 2: fingers closing around object, frame 3: lifting object off surface, frame 4: bringing object back toward body)',
    targetSlugs: ['take_action'],
  ),
  ActionGifSpec(
    id: 'swim',
    actionDescription:
        'a person swimming forward through blue water Waves (frame 1: right arm reaching forward in water, frame 2: pulling stroke through water with splash, frame 3: left arm reaching forward over water, frame 4: gliding forward through waves)',
    targetSlugs: ['swim'],
  ),
  ActionGifSpec(
    id: 'climb',
    actionDescription:
        'a person climbing upward on ladder rungs (frame 1: gripping rung at bottom, frame 2: stepping left foot up and pulling body higher, frame 3: reaching right hand to upper rung, frame 4: climbing near the top rung)',
    targetSlugs: ['climb'],
  ),
  ActionGifSpec(
    id: 'push',
    actionDescription:
        'a person leaning in and pushing a heavy box forward across the floor (frame 1: placing hands against box, frame 2: leaning body forward pushing hard, frame 3: box sliding forward with motion lines, frame 4: stepping forward pushing box further)',
    targetSlugs: ['push'],
  ),
];

Future<void> main(List<String> args) async {
  print('=== OpenAI Action Verbs GIF Generator for Ethiopian AAC ===\n');

  String? apiKey;
  String? onlyId;
  for (final arg in args) {
    if (arg.startsWith('--api-key=')) {
      apiKey = arg.substring('--api-key='.length).trim();
    } else if (arg.startsWith('--only=')) {
      onlyId = arg.substring('--only='.length).trim();
    }
  }
  apiKey ??= Platform.environment['OPENAI_API_KEY']?.trim();

  if (apiKey == null || apiKey.isEmpty) {
    print('ERROR: Missing OpenAI API key.');
    print(
      'Usage: dart tool/generate_action_gifs_openai.dart --api-key="sk-proj-..." [--only=drink]',
    );
    exit(1);
  }

  final symbolsDir = Directory('assets/symbols');
  if (!symbolsDir.existsSync()) {
    symbolsDir.createSync(recursive: true);
  }

  final tempRoot = Directory('scratch/openai_gif_frames');
  if (!tempRoot.existsSync()) {
    tempRoot.createSync(recursive: true);
  }

  final specs = onlyId != null
      ? actionGifSpecs.where((s) => s.id == onlyId || s.targetSlugs.contains(onlyId)).toList()
      : actionGifSpecs;

  if (specs.isEmpty) {
    print('No matching action spec found for "$onlyId".');
    exit(1);
  }

  final client = HttpClient();
  client.connectionTimeout = const Duration(seconds: 30);

  int successCount = 0;
  for (int i = 0; i < specs.length; i++) {
    final spec = specs[i];
    stdout.write(
      '[${i + 1}/${specs.length}] Generating 4-frame sprite sheet for "${spec.id}" (${spec.targetSlugs.join(", ")})... ',
    );

    final prompt =
        'Create a clean 2x2 grid sprite sheet (4 equal square panels: top-left is Frame 1, top-right is Frame 2, bottom-left is Frame 3, bottom-right is Frame 4) showing a sequential 4-frame animation of ${spec.actionDescription}. '
        'Style: ARASAAC / AAC communication board pictogram style, flat vector illustration, bold dark outlines, high contrast, friendly Ethiopian character with warm brown skin tone, pure solid white background (#FFFFFF), NO text, NO numbers, NO grid border lines, character centered in each of the 4 quadrants.';

    try {
      final req = await client.postUrl(
        Uri.parse('https://api.openai.com/v1/images/generations'),
      );
      req.headers.set('Authorization', 'Bearer $apiKey');
      req.headers.contentType = ContentType.json;

      final payload = {
        'model': 'gpt-image-1',
        'prompt': prompt,
        'size': '1024x1024',
        'quality': 'medium',
      };

      req.write(jsonEncode(payload));
      final resp = await req.close();
      final body = await resp.transform(utf8.decoder).join();

      if (resp.statusCode != 200) {
        print('FAILED (HTTP ${resp.statusCode})');
        print('  Response: $body');
        if (body.contains('credit_balance_exhausted') ||
            body.contains('insufficient_quota')) {
          print(
            '\nABORTING: OpenAI API key has insufficient quota / no credits remaining.',
          );
          break;
        }
        continue;
      }

      final json = jsonDecode(body) as Map<String, dynamic>;
      final dataList = json['data'] as List?;
      if (dataList == null || dataList.isEmpty) {
        print('FAILED (Empty data array)');
        continue;
      }

      final firstItem = dataList[0] as Map<String, dynamic>;
      List<int>? imageBytes;
      if (firstItem['b64_json'] != null) {
        imageBytes = base64Decode(firstItem['b64_json'] as String);
      } else if (firstItem['url'] != null) {
        final imgReq = await client.getUrl(Uri.parse(firstItem['url'] as String));
        final imgResp = await imgReq.close();
        imageBytes = await imgResp.fold<List<int>>([], (p, e) => p..addAll(e));
      }

      if (imageBytes == null || imageBytes.isEmpty) {
        print('FAILED (No image bytes)');
        continue;
      }

      final sheetFile = File('${tempRoot.path}/${spec.id}_sheet.png');
      await sheetFile.writeAsBytes(imageBytes);

      final outGifPath = '${tempRoot.path}/${spec.id}.gif';
      final ok = await convert2x2SheetToGif(sheetFile.path, outGifPath);
      if (!ok) {
        print('FAILED (ffmpeg conversion error)');
        continue;
      }

      for (final slug in spec.targetSlugs) {
        await File(outGifPath).copy('${symbolsDir.path}/$slug.gif');
      }

      final sizeKb = (await File(outGifPath).length() / 1024).toStringAsFixed(1);
      print('OK ($sizeKb KB -> ${spec.targetSlugs.map((s) => "$s.gif").join(", ")})');
      successCount++;
    } catch (e) {
      print('ERROR: $e');
    }
  }

  client.close();
  print('\nCompleted: $successCount / ${specs.length} action verb animations generated.');
}

/// Uses ffmpeg to slice a 1024x1024 2x2 sprite sheet into 4 frames and build
/// a smooth 6-step ping-pong looping GIF (0 -> 1 -> 2 -> 3 -> 2 -> 1).
Future<bool> convert2x2SheetToGif(String sheetPath, String outGifPath) async {
  final dir = File(sheetPath).parent.path;
  final base = File(sheetPath).uri.pathSegments.last.replaceAll('_sheet.png', '');

  // Crop each quadrant (with 16px inner margin to avoid edge artifacts) wrapped to 256x256
  final coords = [
    [16, 16],     // top-left (frame 0)
    [528, 16],    // top-right (frame 1)
    [16, 528],    // bottom-left (frame 2)
    [528, 528],   // bottom-right (frame 3)
  ];

  for (int idx = 0; idx < 4; idx++) {
    final x = coords[idx][0];
    final y = coords[idx][1];
    final frameOut = '$dir/${base}_f$idx.png';
    final res = await Process.run('ffmpeg', [
      '-y',
      '-i',
      sheetPath,
      '-vf',
      'crop=480:480:$x:$y,scale=256:256:flags=lanczos',
      '-frames:v',
      '1',
      frameOut,
    ]);
    if (res.exitCode != 0) return false;
  }

  // Duplicate frames 2 and 1 as frames 4 and 5 for smooth ping-pong loop
  await File('$dir/${base}_f2.png').copy('$dir/${base}_f4.png');
  await File('$dir/${base}_f1.png').copy('$dir/${base}_f5.png');

  final gifRes = await Process.run('ffmpeg', [
    '-y',
    '-framerate',
    '5',
    '-i',
    '$dir/${base}_f%d.png',
    '-vf',
    'split[s0][s1];[s0]palettegen=max_colors=128:reserve_transparent=0[p];[s1][p]paletteuse=dither=bayer:bayer_scale=5',
    '-loop',
    '0',
    outGifPath,
  ]);

  return gifRes.exitCode == 0 && File(outGifPath).existsSync();
}

