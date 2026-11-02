// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

void main() {
  final file = File('assets/seed/vocabulary.json');
  final data = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  final categories = data['categories'] as List;

  final newHomeItems = [
    {
      "slug": "open",
      "am": "ክፈት",
      "en": "Open",
      "subcategory": "verbs",
      "word_type": "verb",
      "has_related": true,
      "related": [
        {"am": "ክፈት", "en": "Open (m)"},
        {"am": "ክፈቺ", "en": "Open (f)"},
        {"am": "ክፈቱ", "en": "Open (plural)"},
        {"am": "ከፈትኩ", "en": "I opened"},
        {"am": "አትክፈት", "en": "Don't open"}
      ]
    },
    {
      "slug": "close",
      "am": "ዝጋ",
      "en": "Close",
      "subcategory": "verbs",
      "word_type": "verb",
      "has_related": true,
      "related": [
        {"am": "ዝጋ", "en": "Close (m)"},
        {"am": "ዝጊ", "en": "Close (f)"},
        {"am": "ዝጉ", "en": "Close (plural)"},
        {"am": "ዘጋሁ", "en": "I closed"},
        {"am": "አትዝጋ", "en": "Don't close"}
      ]
    },
    {
      "slug": "more",
      "am": "ተጨማሪ",
      "en": "More",
      "subcategory": "core",
      "word_type": "core"
    },
    {
      "slug": "like",
      "am": "ወደድኩ",
      "en": "I like",
      "subcategory": "verbs",
      "word_type": "verb",
      "has_related": true,
      "related": [
        {"am": "ወደድኩ", "en": "I liked / I like"},
        {"am": "እወዳለሁ", "en": "I love / I like"},
        {"am": "ትወዳለህ", "en": "You like (m)"},
        {"am": "ትወጃለሽ", "en": "You like (f)"}
      ]
    },
    {
      "slug": "dont_like",
      "am": "አልወደድኩም",
      "en": "I don't like",
      "subcategory": "verbs",
      "word_type": "verb"
    },
    {
      "slug": "sleep",
      "am": "ተኛሁ",
      "en": "I sleep",
      "subcategory": "verbs",
      "word_type": "verb",
      "has_related": true,
      "related": [
        {"am": "ተኛሁ", "en": "I slept"},
        {"am": "እተኛለሁ", "en": "I will sleep"},
        {"am": "ተኛ", "en": "Sleep (m)"},
        {"am": "ተኚ", "en": "Sleep (f)"}
      ]
    }
  ];

  final newFeelingsItems = [
    {
      "slug": "sick",
      "am": "አመመኝ",
      "en": "Sick / Pain",
      "subcategory": "feelings",
      "word_type": "feeling"
    },
    {
      "slug": "tired",
      "am": "ደከመኝ",
      "en": "Tired",
      "subcategory": "feelings",
      "word_type": "feeling"
    },
    {
      "slug": "hungry",
      "am": "ራበኝ",
      "en": "Hungry",
      "subcategory": "feelings",
      "word_type": "feeling"
    },
    {
      "slug": "thirsty",
      "am": "ጠማኝ",
      "en": "Thirsty",
      "subcategory": "feelings",
      "word_type": "feeling"
    },
    {
      "slug": "hot",
      "am": "ሙቀት ተሰማኝ",
      "en": "Hot",
      "subcategory": "feelings",
      "word_type": "feeling"
    },
    {
      "slug": "cold",
      "am": "ብርድ ተሰማኝ",
      "en": "Cold",
      "subcategory": "feelings",
      "word_type": "feeling"
    }
  ];

  final newFoodItems = [
    {
      "slug": "firfir",
      "am": "ፍርፍር",
      "en": "Firfir",
      "subcategory": "traditional",
      "word_type": "food"
    },
    {
      "slug": "kinche",
      "am": "ቂንጬ",
      "en": "Kinche",
      "subcategory": "traditional",
      "word_type": "food"
    },
    {
      "slug": "genfo",
      "am": "ገንፎ",
      "en": "Genfo",
      "subcategory": "traditional",
      "word_type": "food"
    },
    {
      "slug": "kolo",
      "am": "ቆሎ",
      "en": "Kolo",
      "subcategory": "traditional",
      "word_type": "food"
    },
    {
      "slug": "banana",
      "am": "ሙዝ",
      "en": "Banana",
      "subcategory": "everyday",
      "word_type": "food"
    },
    {
      "slug": "apple",
      "am": "ፖም",
      "en": "Apple",
      "subcategory": "everyday",
      "word_type": "food"
    },
    {
      "slug": "egg",
      "am": "እንቁላል",
      "en": "Boiled egg",
      "subcategory": "breakfast",
      "word_type": "food"
    }
  ];

  final newObjectItems = [
    {
      "slug": "book",
      "am": "መጽሐፍ",
      "en": "Book",
      "subcategory": "school",
      "word_type": "object"
    },
    {
      "slug": "bed",
      "am": "አልጋ",
      "en": "Bed",
      "subcategory": "home",
      "word_type": "object"
    },
    {
      "slug": "blanket",
      "am": "ብርድ ልብስ",
      "en": "Blanket",
      "subcategory": "home",
      "word_type": "object"
    },
    {
      "slug": "cup",
      "am": "ኩባያ",
      "en": "Cup",
      "subcategory": "home",
      "word_type": "object"
    },
    {
      "slug": "spoon",
      "am": "ማንኪያ",
      "en": "Spoon",
      "subcategory": "home",
      "word_type": "object"
    },
    {
      "slug": "soap",
      "am": "ሳሙና",
      "en": "Soap",
      "subcategory": "home",
      "word_type": "object"
    },
    {
      "slug": "toothbrush",
      "am": "የጥርስ ብሩሽ",
      "en": "Toothbrush",
      "subcategory": "home",
      "word_type": "object"
    }
  ];

  final newPeopleItems = [
    {
      "slug": "teacher",
      "am": "አስተማሪ",
      "en": "Teacher",
      "subcategory": "community",
      "word_type": "people"
    },
    {
      "slug": "student",
      "am": "ተማሪ",
      "en": "Student",
      "subcategory": "community",
      "word_type": "people"
    },
    {
      "slug": "friend",
      "am": "ጓደኛ",
      "en": "Friend",
      "subcategory": "community",
      "word_type": "people"
    },
    {
      "slug": "nurse",
      "am": "ነርስ",
      "en": "Nurse",
      "subcategory": "community",
      "word_type": "people"
    },
    {
      "slug": "driver",
      "am": "ሹፌር",
      "en": "Driver",
      "subcategory": "community",
      "word_type": "people"
    }
  ];

  final newGreetingItems = [
    {
      "slug": "good_evening",
      "am": "እንደምን አመሸህ",
      "en": "Good evening",
      "subcategory": "greetings",
      "word_type": "greeting"
    },
    {
      "slug": "good_night",
      "am": "ደህና እደር",
      "en": "Good night",
      "subcategory": "greetings",
      "word_type": "greeting"
    },
    {
      "slug": "goodbye",
      "am": "ደህና ሁን",
      "en": "Goodbye",
      "subcategory": "greetings",
      "word_type": "greeting"
    },
    {
      "slug": "see_you",
      "am": "እንገናኝ",
      "en": "See you later",
      "subcategory": "greetings",
      "word_type": "greeting"
    },
    {
      "slug": "congratulations",
      "am": "እንኳን ደስ አለህ",
      "en": "Congratulations",
      "subcategory": "polite",
      "word_type": "greeting"
    }
  ];

  for (final cat in categories) {
    final catSlug = cat['slug'] as String;
    final items = cat['items'] as List;
    final existingSlugs = items.map((e) => e['slug'] as String).toSet();

    List<Map<String, dynamic>> toAdd = [];
    if (catSlug == 'home') toAdd = newHomeItems;
    if (catSlug == 'feelings') toAdd = newFeelingsItems;
    if (catSlug == 'food') toAdd = newFoodItems;
    if (catSlug == 'objects') toAdd = newObjectItems;
    if (catSlug == 'people') toAdd = newPeopleItems;
    if (catSlug == 'greetings') toAdd = newGreetingItems;

    int added = 0;
    for (final it in toAdd) {
      if (!existingSlugs.contains(it['slug'])) {
        items.add(it);
        added++;
      }
    }
    print('Category $catSlug: added $added new items. Total items now: ${items.length}');
  }

  file.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(data));
  print('Successfully updated vocabulary.json!');
}

