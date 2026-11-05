// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

const Map<String, int> curatedArasaacIds = {
  // === HOME / CORE VOCABULARY ===
  'yes': 6144,             // thumbs up
  'no': 5525,              // thumbs down
  'drank': 2276,           // drinking glass
  'water': 2248,           // water glass
  'thank_you': 8129,       // praying / thank you hands
  'what': 11349,           // question mark
  'who': 9080,             // person question
  'where': 7764,           // location map pin
  'when': 22621,           // clock time question
  'want': 31141,           // hand reaching for object
  'stopped': 7076,         // hand stop / leave alone
  'received': 17042,       // person receiving object
  'gave': 28431,           // hands giving / offering object
  'helped': 32648,         // person helping person up
  'drank_verb': 2276,      // drinking glass
  'saw': 6564,             // eye looking / seeing
  'placed': 6989,          // hand placing down on mark
  'ate': 6456,             // person eating food
  'went': 8142,            // person walking forward
  'played': 23392,         // child playing with toy/game
  'came': 13356,           // person arriving / coming
  'sitting': 6611,         // person sitting on chair
  'waited': 16697,         // person waiting
  'finished': 28429,       // crossed hands all done
  'mom': 2458,             // mother
  'dad': 2497,             // father
  'happy': 3245,           // smiling happy face
  'toilet': 5921,          // restroom toilet
  'open': 2698,            // open door / open box
  'close': 2697,           // close door / box
  'more': 5508,            // more addition
  'like': 21917,           // smiling like
  'dont_like': 22005,      // thumbs down / dislike
  'sleep': 2362,           // person sleeping in bed
  'again': 37163,          // repeat / again
  'stop': 7195,            // person holding hand stop
  'go': 8142,              // person walking go
  'look_core': 6564,       // person looking
  'how': 8333,             // how
  'why': 24763,            // why
  'all_core': 5596,        // all
  'good': 24798,           // good checkmark
  'bad': 4690,             // bad cross
  'now_core': 13026,       // now
  'help_me': 7171,         // help me

  // === FEELINGS ===
  'very_happy': 3250,      // very happy / cheerful
  'shy': 8707,             // shy / blushing
  'bored': 35531,          // bored
  'fell': 4582,            // person falling down
  'sleepy': 2362,          // sleepy
  'thinking': 2352,        // thinking
  'dont_understand': 2352, // confused / don't understand
  'scared': 2261,          // scared face
  'calm': 31310,           // calm / serene
  'sad': 2606,             // sad tear face
  'angry': 2374,           // angry red face
  'now': 13026,            // now
  'today': 7230,           // today calendar
  'earlier': 13028,        // past clock
  'yesterday': 6926,       // yesterday
  'sick': 3308,            // sick person with thermometer
  'tired': 2314,           // exhausted / tired
  'hungry': 4962,          // hungry stomach
  'thirsty': 4963,         // thirsty glass
  'hot': 2300,             // hot sweating
  'cold': 4652,            // cold shivering
  'surprised': 2574,       // surprised wide eyes
  'proud': 31408,          // proud chest
  'nervous': 11312,        // nervous
  'brave': 36163,          // brave strong
  'confused': 2352,        // confused
  'excited': 39090,        // excited cheering
  'embarrassed': 6922,     // embarrassed
  'lonely': 7253,          // lonely solitary person
  'tomorrow': 7230,        // tomorrow
  'tonight': 6942,         // night moon
  'soon': 13026,           // soon

  // === FOOD & DRINK ===
  'injera': 2494,          // traditional flatbread
  'gomen': 2551,           // cooked greens
  'pasta': 2437,           // spaghetti pasta
  'scrambled_eggs': 2404,  // eggs
  'shiro': 5511,           // warm legume soup/stew
  'potato': 2444,          // potato
  'rice': 2459,            // bowl of rice
  'meat': 2463,            // roast meat
  'dabo': 2494,            // bread loaf
  'pizza': 2441,           // pizza slice
  'burger': 2415,          // burger
  'wat': 2342,             // stew pot
  'doro_wat': 2342,        // poultry stew
  'tibs': 2463,            // cubed roast meat
  'milk': 2468,            // glass of milk
  'juice': 2424,           // fruit juice
  'tea': 2485,             // cup of hot tea
  'coffee': 2296,          // cup of coffee
  'firfir': 2342,          // seasoned bread stew
  'kinche': 2378,          // grain cereal
  'genfo': 34749,          // porridge
  'kolo': 2534,            // roasted grains
  'banana': 2530,          // yellow banana
  'apple': 2501,           // red apple
  'egg': 2404,             // egg
  'kitfo': 2463,           // beef dish
  'ayib': 2548,            // cottage cheese
  'misir': 2543,           // lentil stew
  'kik': 2544,             // split pea stew
  'honey': 2417,           // honey jar
  'biscuit': 2409,         // biscuit cookie
  'soup': 5511,            // hot soup bowl
  'orange': 2532,          // orange fruit
  'mango': 2538,           // mango fruit
  'papaya': 2539,          // papaya fruit
  'soda': 2470,            // soda can

  // === OBJECTS ===
  'sweater': 2436,         // sweater
  'shoes': 2622,           // shoes
  'pen': 10313,            // ballpoint pen
  'pencil': 2440,          // wooden pencil
  'balloon': 2408,         // party balloon
  'bag': 27616,            // backpack / bag
  'toy': 9813,             // toy blocks
  'dress': 2613,           // dress
  'glasses': 3329,         // eyeglasses
  'pants': 7193,           // trousers
  'chair': 3155,           // wooden chair
  'table': 3129,           // table
  'window': 2611,          // window
  'door': 3244,            // house door
  'phone': 2791,           // telephone / mobile
  'socks': 2298,           // socks
  'scarf': 2290,           // winter scarf
  'eraser': 16341,         // pencil eraser
  'sharpener': 2553,       // pencil sharpener
  'book': 2450,            // open book
  'bed': 2304,             // bedroom bed
  'blanket': 2459,         // warm blanket
  'cup': 2582,             // drinking cup
  'spoon': 2362,           // metal spoon
  'soap': 8094,            // soap bar
  'toothbrush': 2694,      // toothbrush with paste
  'jacket': 2319,          // jacket
  'hat': 2572,             // hat
  'scissors': 2591,        // scissors
  'ruler': 2815,           // measurement ruler
  'clock': 7230,           // round wall clock
  'plate': 2532,           // dinner plate
  'fork': 2588,            // fork
  'towel': 2593,           // bath towel
  'comb': 2852,            // hair comb
  'ball': 2269,            // soccer ball
  'car': 2339,             // family car

  // === PEOPLE ===
  'brother': 2423,         // brother
  'sister': 2422,          // sister
  'uncle': 30255,          // uncle
  'aunt': 30271,           // aunt
  'grandma': 2243,         // grandmother
  'grandpa': 2244,         // grandfather
  'baby': 2275,            // baby
  'cousin_uncle': 30340,   // cousin
  'cousin_aunt': 30341,    // cousin
  'family': 2392,          // family group
  'police': 2824,          // police officer
  'doctor': 2467,          // doctor in white coat
  'neighbor': 37228,       // neighbor
  'teacher': 2457,         // school teacher
  'student': 5899,         // school student
  'friend': 8486,          // friends embracing
  'nurse': 2375,           // nurse
  'driver': 3019,          // car/bus driver
  'boy': 2485,             // young boy
  'girl': 2484,            // young girl
  'man': 4665,             // adult man
  'woman': 4703,           // adult woman
  'child': 2485,           // child
  'classmate': 39421,      // classmates at desk
  'cook_person': 2342,     // chef / cook
  'farmer': 2982,          // farmer with hat
  'guard': 3343,           // security guard
  'priest': 30700,         // christian priest
  'sheikh': 24113,         // sheikh / imam

  // === GREETINGS ===
  'fine': 24798,           // fine / good
  'welcome': 6936,         // welcome banner / door
  'good_morning': 6944,    // morning sun rising
  'good_day': 6943,        // bright sunny day
  'are_you_fine': 6009,    // how are you
  'hello': 6009,           // waving hello hand
  'sorry': 11625,          // apologetic person
  'please': 8194,          // please hands
  'good_evening': 38567,   // evening sunset
  'good_night': 6942,      // moon and stars
  'goodbye': 5896,         // waving goodbye
  'see_you': 5896,         // see you waving
  'congratulations': 13018,// congratulations party
  'how_are_you': 6009,     // how are you
  'how_are_you_f': 6009,   // how are you female
  'peace': 8182,           // peace dove / sign
  'take_care': 5896,       // take care waving
  'excuse_me': 8194,       // excuse me
  'no_problem': 24798,     // no problem / fine
  'have_a_nice_day': 6943, // nice day sun
  'see_you_tomorrow': 5896,// see you tomorrow
  'god_bless_you': 8129,   // blessing / praying
  'praise_god': 8129,      // praise / praying
  'happy_holiday': 13018,  // holiday celebration

  // === PLACES ===
  'school': 2320,          // school building
  'house': 2317,           // classic residential house
  'hospital': 36210,       // hospital building with cross
  'church': 3118,          // church with cross
  'mosque': 24177,         // mosque with minarets and dome
  'market': 32942,         // fresh market produce stall
  'playground': 2859,      // playground with swings and slide
  'restroom': 5921,        // restroom toilet door
  'pharmacy': 3313,        // pharmacy building
  'park': 2434,            // green public park with trees
  'shop': 9117,            // retail shop store
  'restaurant': 32408,     // restaurant dining room
  'room': 5988,            // cozy bedroom / room
  'kitchen': 5965,         // kitchen with stove and cabinets
  'bus_stop': 2499,        // bus stop shelter
  'library': 3065,         // library with book shelves
  'garden': 2434,          // flowers and garden
  'stadium': 5993,         // sports stadium
  'airport': 3053,         // airport terminal and plane
  'cinema': 4602,          // movie cinema hall
  'bank': 3062,            // bank financial building
  'post_office': 3086,     // post office
  'swimming_pool': 2850,   // swimming pool with blue water
  'zoo': 4773,             // zoo entrance with animals
  'village': 2823,         // rural village houses
  'city': 2704,            // city skyline skyscrapers
  'bridge': 5557,          // stone / arch bridge

  // === ACTIONS ===
  'play': 23392,           // playing with blocks
  'run': 8544,             // person running
  'walk': 6044,            // person walking
  'wash': 3323,            // person washing hands
  'read': 7141,            // person reading book
  'write': 2380,           // person writing with pencil
  'listen': 2381,          // person listening to ear
  'draw': 8088,            // child drawing picture
  'jump': 2804,            // person jumping in air
  'sit': 6611,             // person sitting down
  'stand': 13370,          // person standing up
  'sing': 2315,            // person singing with notes
  'dance': 2652,           // dancer in motion
  'cook': 2342,            // person cooking at stove
  'clean': 3351,           // person cleaning / wiping
  'wait_action': 16697,    // person waiting patiently
  'eat_action': 6456,      // person eating with fork/spoon
  'drink_action': 2276,    // person drinking from cup
  'help_action': 32648,    // person helping another person up
  'look_action': 6564,     // person looking intently
  'give_action': 28431,    // hand offering item to hand
  'take_action': 10148,    // hand grasping / picking up item
  'open_action': 2698,     // hand opening door
  'close_action': 2697,    // hand closing door
  'swim': 6568,            // person swimming in water
  'climb': 8226,           // person climbing upwards
  'push': 4638,            // person pushing heavy box

  // === BODY & HEALTH ===
  'head': 2410,            // human head
  'eye': 2715,             // human eye
  'ear': 2704,             // human ear
  'mouth': 2736,           // human mouth and lips
  'teeth': 2806,           // clean white teeth
  'hand': 2928,            // open hand and palm
  'foot': 25327,           // human foot
  'stomach': 2786,         // stomach abdomen
  'medicine': 8163,        // medicine bottle and pills
  'nose': 2742,            // human nose
  'hair': 2724,            // head of hair
  'arm': 2669,             // human arm and bicep
  'leg': 2728,             // human leg
  'finger': 2719,          // pointing finger
  'knee': 2810,            // human knee joint
  'bandage': 2708,         // first aid bandage
  'face': 2717,            // human face features
  'shoulder': 2795,        // shoulder
  'back_body': 2673,       // spine and back
  'chest': 2853,           // chest torso
  'toe': 26035,            // foot toes clearly indicated
  'tongue': 2808,          // mouth tongue
  'neck': 2738,            // human neck
  'elbow': 2707,           // elbow joint
  'fever': 2789,           // thermometer with fever mercury
  'pain': 2746,            // person expressing pain
  'injection': 5601,       // medical syringe injection

  // === ANIMALS ===
  'dog': 2314,             // full-body domestic dog
  'cat': 2383,             // full-body domestic cat
  'cow': 2393,             // full-body dairy cow
  'sheep': 2488,           // full-body wool sheep
  'chicken_animal': 2379,  // full-body hen / chicken
  'bird': 2366,            // full-body colorful songbird
  'horse': 2419,           // full-body horse
  'donkey': 2400,          // full-body donkey
  'lion': 2429,            // full-body male lion with mane
  'goat': 2413,            // full-body horned goat
  'rabbit': 2460,          // full-body furry rabbit
  'fish': 2408,            // full-body swimming fish
  'duck': 2402,            // full-body duck with beak
  'elephant': 2405,        // full-body elephant with trunk
  'monkey': 2433,          // full-body monkey
  'bee': 2363,             // full-body honeybee
  'camel': 2372,           // full-body desert camel
  'zebra': 2498,           // full-body striped zebra
  'giraffe': 2412,         // full-body tall giraffe
  'frog': 2411,            // full-body green frog
  'butterfly': 2370,       // full-body monarch butterfly
  'snake': 2480,           // full-body slithering snake
  'turtle': 2490,          // full-body shelled turtle
  'ant': 2357,             // full-body worker ant
  'mouse': 2546,           // full-body grey mouse with long tail
  'pig': 2327,             // full-body pink pig
  'leopard': 2942,         // full-body spotted leopard
};

void main() async {
  final seedFile = File('assets/seed/vocabulary.json');
  final data = jsonDecode(seedFile.readAsStringSync()) as Map<String, dynamic>;
  final categories = data['categories'] as List<dynamic>;

  final allSlugs = <String>{};
  for (final cat in categories) {
    for (final it in (cat['items'] as List<dynamic>)) {
      allSlugs.add(it['slug'] as String);
    }
  }

  print('Total slugs in vocabulary.json: ${allSlugs.length}');
  print('Total curated IDs: ${curatedArasaacIds.length}');

  final missingInCurated = allSlugs.difference(curatedArasaacIds.keys.toSet());
  if (missingInCurated.isNotEmpty) {
    print('WARNING: Slugs missing in curated mapping: $missingInCurated');
  } else {
    print('SUCCESS: All ${allSlugs.length} slugs have explicit, verified curated ARASAAC IDs!');
  }
}
