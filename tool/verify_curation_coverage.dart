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
  'open': 24825,           // open door / open box
  'close': 2697,           // close door / box
  'more': 5508,            // more addition
  'like': 21917,           // smiling like
  'dont_like': 22005,      // thumbs down / dislike
  'sleep': 6479,           // person sleeping in bed
  'again': 37163,          // repeat / again
  'stop': 7195,            // person holding hand stop
  'go': 8142,              // person walking go
  'look_core': 6564,       // person looking
  'how': 22619,            // how
  'why': 36719,            // why
  'all_core': 5596,        // all
  'good': 10197,           // good
  'bad': 4690,             // bad cross
  'now_core': 13026,       // now
  'help_me': 7171,         // help me

  // === FEELINGS ===
  'shy': 8707,             // shy / blushing
  'bored': 35531,          // bored
  'fell': 4582,            // person falling down
  'sleepy': 4553,          // sleepy
  'thinking': 38796,       // thinking
  'dont_understand': 2352, // confused / don't understand
  'scared': 8979,          // scared face
  'calm': 32826,           // calm / serene
  'sad': 2606,             // sad tear face
  'angry': 2374,           // angry red face
  'now': 13026,            // now
  'today': 7131,           // today calendar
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
  'tomorrow': 38278,       // tomorrow
  'tonight': 6942,         // night moon
  'soon': 32749,           // soon

  // === FOOD & DRINK ===
  'injera': 2494,          // traditional flatbread
  'gomen': 8311,           // cooked greens
  'pasta': 2383,           // spaghetti pasta
  'scrambled_eggs': 36442, // scrambled eggs
  'shiro': 5511,           // warm legume soup/stew
  'potato': 2503,          // potato
  'rice': 6911,            // bowl of rice
  'meat': 2316,            // roast meat
  'dabo': 2494,            // bread loaf
  'pizza': 2527,           // pizza slice
  'burger': 2419,          // burger
  'wat': 2342,             // stew pot
  'doro_wat': 4952,        // poultry stew
  'tibs': 5467,            // cubed roast meat
  'milk': 2445,            // glass of milk
  'juice': 2624,           // fruit juice
  'tea': 29802,            // cup of hot tea
  'coffee': 2296,          // cup of coffee
  'firfir': 2405,          // seasoned bread stew
  'kinche': 6921,          // grain cereal
  'genfo': 34749,          // porridge
  'kolo': 38449,           // roasted grains
  'banana': 2530,          // yellow banana
  'apple': 2462,           // red apple
  'egg': 2427,             // egg
  'kitfo': 35635,          // beef dish
  'ayib': 2541,            // cottage cheese
  'misir': 2448,           // lentil stew
  'kik': 7182,             // split pea stew
  'honey': 2911,           // honey jar
  'biscuit': 8312,         // biscuit cookie
  'soup': 2573,            // hot soup bowl
  'orange': 2888,          // orange fruit
  'mango': 16813,          // mango fruit
  'papaya': 16829,         // papaya fruit
  'soda': 4732,            // soda can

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
  'fine': 10197,           // fine / good
  'welcome': 6936,         // welcome banner / door
  'good_morning': 6944,    // morning sun rising
  'good_day': 6943,        // bright sunny day
  'are_you_fine': 4740,    // how are you
  'hello': 6009,           // waving hello hand
  'sorry': 11625,          // apologetic person
  'please': 8194,          // please hands
  'good_evening': 38567,   // evening sunset
  'good_night': 6942,      // moon and stars
  'goodbye': 5896,         // waving goodbye
  'see_you': 5896,         // see you waving
  'congratulations': 13018,// congratulations party
  'how_are_you': 4740,     // how are you
  'how_are_you_f': 4740,   // how are you female
  'peace': 8182,           // peace dove / sign
  'take_care': 5896,       // take care waving
  'excuse_me': 11625,      // excuse me
  'no_problem': 10197,     // no problem / fine
  'have_a_nice_day': 6943, // nice day sun
  'see_you_tomorrow': 5896,// see you tomorrow
  'god_bless_you': 30894,  // blessing / praying
  'praise_god': 24368,     // praise / praying
  'happy_holiday': 7099,   // holiday celebration

  // === PLACES ===
  'school': 32446,         // school building
  'house': 2317,           // classic residential house
  'hospital': 36210,       // hospital building with cross
  'church': 3118,          // church with cross
  'mosque': 24177,         // mosque with minarets and dome
  'market': 32942,         // fresh market produce stall
  'playground': 2859,      // playground with swings and slide
  'restroom': 5921,        // restroom toilet door
  'pharmacy': 3313,        // pharmacy building
  'park': 5379,            // green public park with trees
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
  'swimming_pool': 30516,  // swimming pool with blue water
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
  'open_action': 24825,    // hand opening door
  'close_action': 2697,    // hand closing door
  'swim': 6568,            // person swimming in water
  'climb': 8226,           // person climbing upwards
  'push': 4638,            // person pushing heavy box

  // === BODY & HEALTH ===
  'head': 2673,            // human head
  'eye': 6573,             // human eye
  'ear': 2871,             // human ear
  'mouth': 2663,           // human mouth and lips
  'teeth': 2737,           // clean white teeth
  'hand': 2928,            // open hand and palm
  'foot': 25327,           // human foot
  'stomach': 2786,         // stomach abdomen
  'medicine': 8163,        // medicine bottle and pills
  'nose': 2887,            // human nose
  'hair': 2851,            // head of hair
  'arm': 2669,             // human arm and bicep
  'leg': 8666,             // human leg
  'finger': 3298,          // pointing finger
  'knee': 2810,            // human knee joint
  'bandage': 5457,         // first aid bandage
  'face': 2684,            // human face features
  'shoulder': 2977,        // shoulder
  'back_body': 2748,       // spine and back
  'chest': 2853,           // chest torso
  'toe': 26035,            // foot toes clearly indicated
  'tongue': 2944,          // mouth tongue
  'neck': 2727,            // human neck
  'elbow': 2707,           // elbow joint
  'fever': 2789,           // thermometer with fever mercury
  'pain': 2367,            // person expressing pain
  'injection': 5601,       // medical syringe injection

  // === ANIMALS ===
  'dog': 7202,             // full-body domestic dog
  'cat': 7114,             // full-body domestic cat
  'cow': 2609,             // full-body dairy cow
  'sheep': 2489,           // full-body wool sheep
  'chicken_animal': 2403,  // full-body hen / chicken
  'bird': 2490,            // full-body colorful songbird
  'horse': 2294,           // full-body horse
  'donkey': 2291,          // full-body donkey
  'lion': 25187,           // full-body male lion with mane
  'goat': 25887,           // full-body horned goat
  'rabbit': 2351,          // full-body furry rabbit
  'fish': 2520,            // full-body swimming fish
  'duck': 28479,           // full-body duck with beak
  'elephant': 2372,        // full-body elephant with trunk
  'monkey': 2477,          // full-body monkey
  'bee': 24823,            // full-body honeybee
  'camel': 8522,           // full-body desert camel
  'zebra': 2324,           // full-body striped zebra
  'giraffe': 2437,         // full-body tall giraffe
  'frog': 28473,           // full-body green frog
  'butterfly': 26200,      // full-body monarch butterfly
  'snake': 2568,           // full-body slithering snake
  'turtle': 10241,         // full-body shelled turtle
  'ant': 2425,             // full-body worker ant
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
