// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

void main() {
  final file = File('assets/seed/vocabulary.json');
  final data = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  final categories = data['categories'] as List<dynamic>;

  final newHome = [
    {"slug": "again", "am": "እንደገና", "en": "Again", "subcategory": "core", "word_type": "core"},
    {"slug": "stop", "am": "ቁም", "en": "Stop", "subcategory": "core", "word_type": "core"},
    {
      "slug": "go",
      "am": "መሄድ",
      "en": "Go",
      "subcategory": "verbs",
      "word_type": "verb",
      "has_related": true,
      "related": [
        {"am": "እሄዳለሁ", "en": "I go"},
        {"am": "ሂድ", "en": "Go (m)"},
        {"am": "ሂጂ", "en": "Go (f)"},
        {"am": "እንሂድ", "en": "Let's go"}
      ]
    },
    {
      "slug": "look_core",
      "am": "ማየት",
      "en": "Look",
      "subcategory": "verbs",
      "word_type": "verb",
      "has_related": true,
      "related": [
        {"am": "አያለሁ", "en": "I see"},
        {"am": "እይ", "en": "Look (m)"},
        {"am": "እዪ", "en": "Look (f)"}
      ]
    },
    {"slug": "how", "am": "እንዴት", "en": "How", "subcategory": "questions", "word_type": "question"},
    {"slug": "why", "am": "ለምን", "en": "Why", "subcategory": "questions", "word_type": "question"},
    {"slug": "all_core", "am": "ሁሉም", "en": "All", "subcategory": "core", "word_type": "core"},
    {"slug": "good", "am": "ጥሩ", "en": "Good", "subcategory": "core", "word_type": "core"},
    {"slug": "bad", "am": "መጥፎ", "en": "Bad", "subcategory": "core", "word_type": "core"},
    {"slug": "now_core", "am": "አሁን", "en": "Now", "subcategory": "quick", "word_type": "core"},
    {"slug": "help_me", "am": "እርዳኝ", "en": "Help me", "subcategory": "quick", "word_type": "core", "quick_access": true}
  ];

  final newFeelings = [
    {"slug": "surprised", "am": "የተገረመ", "en": "Surprised", "subcategory": "feelings", "word_type": "feeling"},
    {"slug": "proud", "am": "የኮራ", "en": "Proud", "subcategory": "feelings", "word_type": "feeling"},
    {"slug": "nervous", "am": "የተጨነቀ", "en": "Nervous", "subcategory": "feelings", "word_type": "feeling"},
    {"slug": "brave", "am": "ደፋር", "en": "Brave", "subcategory": "feelings", "word_type": "feeling"},
    {"slug": "confused", "am": "የተደናገረ", "en": "Confused", "subcategory": "feelings", "word_type": "feeling"},
    {"slug": "excited", "am": "የተደሰተ", "en": "Excited", "subcategory": "feelings", "word_type": "feeling"},
    {"slug": "embarrassed", "am": "ያፈረ", "en": "Embarrassed", "subcategory": "feelings", "word_type": "feeling"},
    {"slug": "lonely", "am": "ብቸኛ", "en": "Lonely", "subcategory": "feelings", "word_type": "feeling"},
    {"slug": "tomorrow", "am": "ነገ", "en": "Tomorrow", "subcategory": "time", "word_type": "time"},
    {"slug": "tonight", "am": "ዛሬ ማታ", "en": "Tonight", "subcategory": "time", "word_type": "time"},
    {"slug": "soon", "am": "በቅርቡ", "en": "Soon", "subcategory": "time", "word_type": "time"}
  ];

  final newFood = [
    {"slug": "kitfo", "am": "ክትፎ", "en": "Kitfo", "subcategory": "traditional", "word_type": "food"},
    {"slug": "ayib", "am": "አይብ", "en": "Ayib / Cheese", "subcategory": "traditional", "word_type": "food"},
    {"slug": "misir", "am": "የምስር ወጥ", "en": "Lentil Stew", "subcategory": "traditional", "word_type": "food"},
    {"slug": "kik", "am": "የክክ ወጥ", "en": "Split Pea Stew", "subcategory": "traditional", "word_type": "food"},
    {"slug": "honey", "am": "ማር", "en": "Honey", "subcategory": "breakfast", "word_type": "food"},
    {"slug": "biscuit", "am": "ብስኩት", "en": "Biscuit", "subcategory": "everyday", "word_type": "food"},
    {"slug": "soup", "am": "ሾርባ", "en": "Soup", "subcategory": "everyday", "word_type": "food"},
    {"slug": "orange", "am": "ብርቱካን", "en": "Orange", "subcategory": "everyday", "word_type": "food"},
    {"slug": "mango", "am": "ማንጎ", "en": "Mango", "subcategory": "everyday", "word_type": "food"},
    {"slug": "papaya", "am": "ፓፓያ", "en": "Papaya", "subcategory": "everyday", "word_type": "food"},
    {"slug": "soda", "am": "ለስላሳ", "en": "Soft Drink", "subcategory": "drinks", "word_type": "food"}
  ];

  final newObjects = [
    {"slug": "jacket", "am": "ጃኬት", "en": "Jacket", "subcategory": "clothes", "word_type": "object"},
    {"slug": "hat", "am": "ቆብ", "en": "Hat", "subcategory": "clothes", "word_type": "object"},
    {"slug": "scissors", "am": "መቀስ", "en": "Scissors", "subcategory": "school", "word_type": "object"},
    {"slug": "ruler", "am": "ማስመሪያ", "en": "Ruler", "subcategory": "school", "word_type": "object"},
    {"slug": "clock", "am": "ሰዓት", "en": "Clock", "subcategory": "home", "word_type": "object"},
    {"slug": "plate", "am": "ሳህን", "en": "Plate", "subcategory": "home", "word_type": "object"},
    {"slug": "fork", "am": "ሹካ", "en": "Fork", "subcategory": "home", "word_type": "object"},
    {"slug": "towel", "am": "ፎጣ", "en": "Towel", "subcategory": "home", "word_type": "object"},
    {"slug": "comb", "am": "ማበጠሪያ", "en": "Comb", "subcategory": "home", "word_type": "object"},
    {"slug": "ball", "am": "ኳስ", "en": "Ball", "subcategory": "school", "word_type": "object"},
    {"slug": "car", "am": "መኪና", "en": "Car", "subcategory": "school", "word_type": "object"}
  ];

  final newPeople = [
    {"slug": "boy", "am": "ወንድ ልጅ", "en": "Boy", "subcategory": "family", "word_type": "people"},
    {"slug": "girl", "am": "ሴት ልጅ", "en": "Girl", "subcategory": "family", "word_type": "people"},
    {"slug": "man", "am": "ወንድ", "en": "Man", "subcategory": "family", "word_type": "people"},
    {"slug": "woman", "am": "ሴት", "en": "Woman", "subcategory": "family", "word_type": "people"},
    {"slug": "child", "am": "ልጅ", "en": "Child", "subcategory": "family", "word_type": "people"},
    {"slug": "classmate", "am": "የክፍል ጓደኛ", "en": "Classmate", "subcategory": "community", "word_type": "people"},
    {"slug": "cook_person", "am": "አብሳይ", "en": "Cook", "subcategory": "community", "word_type": "people"},
    {"slug": "farmer", "am": "ገበሬ", "en": "Farmer", "subcategory": "community", "word_type": "people"},
    {"slug": "guard", "am": "ዘበኛ", "en": "Guard", "subcategory": "community", "word_type": "people"},
    {"slug": "priest", "am": "ቄስ", "en": "Priest", "subcategory": "community", "word_type": "people"},
    {"slug": "sheikh", "am": "ሼህ", "en": "Sheikh", "subcategory": "community", "word_type": "people"}
  ];

  final newGreetings = [
    {"slug": "how_are_you", "am": "እንደምን አለህ", "en": "How are you (m)", "subcategory": "greetings", "word_type": "greetings"},
    {"slug": "how_are_you_f", "am": "እንደምን አለሽ", "en": "How are you (f)", "subcategory": "greetings", "word_type": "greetings"},
    {"slug": "peace", "am": "ሰላም", "en": "Peace", "subcategory": "greetings", "word_type": "greetings"},
    {"slug": "take_care", "am": "ተጠንቀቅ", "en": "Take care", "subcategory": "polite", "word_type": "greetings"},
    {"slug": "excuse_me", "am": "ይቅርታ አድርግልኝ", "en": "Excuse me", "subcategory": "polite", "word_type": "greetings"},
    {"slug": "no_problem", "am": "ችግር የለም", "en": "No problem", "subcategory": "polite", "word_type": "greetings"},
    {"slug": "have_a_nice_day", "am": "መልካም ቀን", "en": "Have a nice day", "subcategory": "greetings", "word_type": "greetings"},
    {"slug": "see_you_tomorrow", "am": "ነገ እንገናኝ", "en": "See you tomorrow", "subcategory": "greetings", "word_type": "greetings"},
    {"slug": "god_bless_you", "am": "እግዚአብሔር ይባርክህ", "en": "God bless you", "subcategory": "polite", "word_type": "greetings"},
    {"slug": "praise_god", "am": "እግዚአብሔር ይመስገን", "en": "Praise God", "subcategory": "polite", "word_type": "greetings"},
    {"slug": "happy_holiday", "am": "መልካም በዓል", "en": "Happy Holiday", "subcategory": "greetings", "word_type": "greetings"}
  ];

  final newPlaces = [
    {"slug": "garden", "am": "የአትክልት ቦታ", "en": "Garden", "subcategory": "daily", "word_type": "place"},
    {"slug": "stadium", "am": "ስታዲየም", "en": "Stadium", "subcategory": "community", "word_type": "place"},
    {"slug": "airport", "am": "አውሮፕላን ማረፊያ", "en": "Airport", "subcategory": "community", "word_type": "place"},
    {"slug": "cinema", "am": "ሲኒማ", "en": "Cinema", "subcategory": "community", "word_type": "place"},
    {"slug": "bank", "am": "ባንክ", "en": "Bank", "subcategory": "community", "word_type": "place"},
    {"slug": "post_office", "am": "ፖስታ ቤት", "en": "Post Office", "subcategory": "community", "word_type": "place"},
    {"slug": "swimming_pool", "am": "የመዋኛ ገንዳ", "en": "Swimming Pool", "subcategory": "community", "word_type": "place"},
    {"slug": "zoo", "am": "የእንስሳት መካነ-አራዊት", "en": "Zoo", "subcategory": "community", "word_type": "place"},
    {"slug": "village", "am": "መንደር", "en": "Village", "subcategory": "daily", "word_type": "place"},
    {"slug": "city", "am": "ከተማ", "en": "City", "subcategory": "community", "word_type": "place"},
    {"slug": "bridge", "am": "ድልድይ", "en": "Bridge", "subcategory": "community", "word_type": "place"}
  ];

  final newActions = [
    {
      "slug": "eat_action",
      "am": "መብላት",
      "en": "Eat",
      "subcategory": "daily",
      "word_type": "action",
      "has_related": true,
      "related": [
        {"am": "እበላለሁ", "en": "I eat"},
        {"am": "ብላ", "en": "Eat (m)"},
        {"am": "ብዪ", "en": "Eat (f)"},
        {"am": "እንብላ", "en": "Let's eat"}
      ]
    },
    {
      "slug": "drink_action",
      "am": "መጠጣት",
      "en": "Drink",
      "subcategory": "daily",
      "word_type": "action",
      "has_related": true,
      "related": [
        {"am": "እጠጣለሁ", "en": "I drink"},
        {"am": "ጠጣ", "en": "Drink (m)"},
        {"am": "ጠጪ", "en": "Drink (f)"},
        {"am": "እንጠጣ", "en": "Let's drink"}
      ]
    },
    {
      "slug": "help_action",
      "am": "መርዳት",
      "en": "Help",
      "subcategory": "daily",
      "word_type": "action",
      "has_related": true,
      "related": [
        {"am": "እረዳለሁ", "en": "I help"},
        {"am": "እርዳኝ", "en": "Help me"}
      ]
    },
    {
      "slug": "look_action",
      "am": "ማየት",
      "en": "Look",
      "subcategory": "learning",
      "word_type": "action",
      "has_related": true,
      "related": [
        {"am": "አያለሁ", "en": "I see"},
        {"am": "እይ", "en": "Look (m)"},
        {"am": "እዪ", "en": "Look (f)"}
      ]
    },
    {
      "slug": "give_action",
      "am": "መስጠት",
      "en": "Give",
      "subcategory": "daily",
      "word_type": "action",
      "has_related": true,
      "related": [
        {"am": "እሰጣለሁ", "en": "I give"},
        {"am": "ስጠኝ", "en": "Give me"}
      ]
    },
    {
      "slug": "take_action",
      "am": "መውሰድ",
      "en": "Take",
      "subcategory": "daily",
      "word_type": "action",
      "has_related": true,
      "related": [
        {"am": "እወስዳለሁ", "en": "I take"},
        {"am": "ውሰድ", "en": "Take (m)"}
      ]
    },
    {
      "slug": "open_action",
      "am": "መክፈት",
      "en": "Open",
      "subcategory": "daily",
      "word_type": "action",
      "has_related": true,
      "related": [
        {"am": "እከፍታለሁ", "en": "I open"},
        {"am": "ክፈት", "en": "Open (m)"},
        {"am": "ክፈቺ", "en": "Open (f)"}
      ]
    },
    {
      "slug": "close_action",
      "am": "መዝጋት",
      "en": "Close",
      "subcategory": "daily",
      "word_type": "action",
      "has_related": true,
      "related": [
        {"am": "እዘጋለሁ", "en": "I close"},
        {"am": "ዝጋ", "en": "Close (m)"},
        {"am": "ዝጊ", "en": "Close (f)"}
      ]
    },
    {
      "slug": "swim",
      "am": "መዋኘት",
      "en": "Swim",
      "subcategory": "play",
      "word_type": "action",
      "has_related": true,
      "related": [
        {"am": "እዋኛለሁ", "en": "I swim"},
        {"am": "ዋኝ", "en": "Swim (m)"}
      ]
    },
    {
      "slug": "climb",
      "am": "መውጣት",
      "en": "Climb",
      "subcategory": "play",
      "word_type": "action",
      "has_related": true,
      "related": [
        {"am": "እወጣለሁ", "en": "I climb"},
        {"am": "ውጣ", "en": "Climb (m)"}
      ]
    },
    {
      "slug": "push",
      "am": "መግፋት",
      "en": "Push",
      "subcategory": "play",
      "word_type": "action",
      "has_related": true,
      "related": [
        {"am": "እገፋለሁ", "en": "I push"},
        {"am": "ግፋ", "en": "Push (m)"}
      ]
    }
  ];

  final newBody = [
    {"slug": "face", "am": "ፊት", "en": "Face", "subcategory": "head", "word_type": "body"},
    {"slug": "shoulder", "am": "ትከሻ", "en": "Shoulder", "subcategory": "limbs", "word_type": "body"},
    {"slug": "back_body", "am": "ጀርባ", "en": "Back", "subcategory": "limbs", "word_type": "body"},
    {"slug": "chest", "am": "ደረት", "en": "Chest", "subcategory": "limbs", "word_type": "body"},
    {"slug": "toe", "am": "የእግር ጣት", "en": "Toe", "subcategory": "limbs", "word_type": "body"},
    {"slug": "tongue", "am": "ምላስ", "en": "Tongue", "subcategory": "head", "word_type": "body"},
    {"slug": "neck", "am": "አንገት", "en": "Neck", "subcategory": "head", "word_type": "body"},
    {"slug": "elbow", "am": "ክርን", "en": "Elbow", "subcategory": "limbs", "word_type": "body"},
    {"slug": "fever", "am": "ትኩሳት", "en": "Fever", "subcategory": "health", "word_type": "body"},
    {"slug": "pain", "am": "ህመም", "en": "Pain", "subcategory": "health", "word_type": "body"},
    {"slug": "injection", "am": "መርፌ", "en": "Injection", "subcategory": "health", "word_type": "body"}
  ];

  final newAnimals = [
    {"slug": "camel", "am": "ግመል", "en": "Camel", "subcategory": "pets", "word_type": "animal"},
    {"slug": "zebra", "am": "የሜዳ አህያ", "en": "Zebra", "subcategory": "wild", "word_type": "animal"},
    {"slug": "giraffe", "am": "ቀጭኔ", "en": "Giraffe", "subcategory": "wild", "word_type": "animal"},
    {"slug": "frog", "am": "እንቁራሪት", "en": "Frog", "subcategory": "wild", "word_type": "animal"},
    {"slug": "butterfly", "am": "ቢራቢሮ", "en": "Butterfly", "subcategory": "wild", "word_type": "animal"},
    {"slug": "snake", "am": "እባብ", "en": "Snake", "subcategory": "wild", "word_type": "animal"},
    {"slug": "turtle", "am": "ኤሊ", "en": "Turtle", "subcategory": "wild", "word_type": "animal"},
    {"slug": "ant", "am": "ጉንዳን", "en": "Ant", "subcategory": "wild", "word_type": "animal"},
    {"slug": "mouse", "am": "አይጥ", "en": "Mouse", "subcategory": "pets", "word_type": "animal"},
    {"slug": "pig", "am": "አሳማ", "en": "Pig", "subcategory": "pets", "word_type": "animal"},
    {"slug": "leopard", "am": "ነብር", "en": "Leopard", "subcategory": "wild", "word_type": "animal"}
  ];

  final additions = {
    'home': newHome,
    'feelings': newFeelings,
    'food': newFood,
    'objects': newObjects,
    'people': newPeople,
    'greetings': newGreetings,
    'places': newPlaces,
    'actions': newActions,
    'body': newBody,
    'animals': newAnimals,
  };

  var totalAdded = 0;
  for (final cat in categories) {
    final slug = cat['slug'] as String;
    if (additions.containsKey(slug)) {
      final items = cat['items'] as List<dynamic>;
      final toAdd = additions[slug]!;
      items.addAll(toAdd);
      totalAdded += toAdd.length;
      print('$slug: +${toAdd.length} -> total ${items.length}');
    }
  }

  data['version'] = 6;
  const encoder = JsonEncoder.withIndent('  ');
  file.writeAsStringSync(encoder.convert(data));
  print('\nSuccessfully added $totalAdded items across all 10 categories! Version bumped to 6.');
}

