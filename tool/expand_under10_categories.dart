// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

void main() {
  final file = File('assets/seed/vocabulary.json');
  final data = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  final categories = data['categories'] as List<dynamic>;

  final newPlaces = [
    {
      "slug": "pharmacy",
      "am": "መድኃኒት ቤት",
      "en": "Pharmacy",
      "subcategory": "community",
      "word_type": "place"
    },
    {
      "slug": "park",
      "am": "መናፈሻ",
      "en": "Park",
      "subcategory": "daily",
      "word_type": "place"
    },
    {
      "slug": "shop",
      "am": "ሱቅ",
      "en": "Shop",
      "subcategory": "community",
      "word_type": "place"
    },
    {
      "slug": "restaurant",
      "am": "ምግብ ቤት",
      "en": "Restaurant",
      "subcategory": "community",
      "word_type": "place"
    },
    {
      "slug": "room",
      "am": "ክፍል",
      "en": "Room",
      "subcategory": "daily",
      "word_type": "place"
    },
    {
      "slug": "kitchen",
      "am": "ማብሰያ ቤት",
      "en": "Kitchen",
      "subcategory": "daily",
      "word_type": "place"
    },
    {
      "slug": "bus_stop",
      "am": "አውቶቡስ ማቆሚያ",
      "en": "Bus Stop",
      "subcategory": "community",
      "word_type": "place"
    },
    {
      "slug": "library",
      "am": "ቤተ መጻሕፍት",
      "en": "Library",
      "subcategory": "community",
      "word_type": "place"
    }
  ];

  final newActions = [
    {
      "slug": "jump",
      "am": "መዝለል",
      "en": "Jump",
      "subcategory": "play",
      "word_type": "action",
      "has_related": true,
      "related": [
        {"am": "እዘላለሁ", "en": "I jump"},
        {"am": "ዝለል", "en": "Jump (m)"},
        {"am": "ዝለዪ", "en": "Jump (f)"},
        {"am": "እንዝለል", "en": "Let's jump"}
      ]
    },
    {
      "slug": "sit",
      "am": "መቀመጥ",
      "en": "Sit",
      "subcategory": "daily",
      "word_type": "action",
      "has_related": true,
      "related": [
        {"am": "እቀመጣለሁ", "en": "I sit"},
        {"am": "ተቀመጥ", "en": "Sit (m)"},
        {"am": "ተቀመጪ", "en": "Sit (f)"}
      ]
    },
    {
      "slug": "stand",
      "am": "መቆም",
      "en": "Stand",
      "subcategory": "daily",
      "word_type": "action",
      "has_related": true,
      "related": [
        {"am": "እቆማለሁ", "en": "I stand"},
        {"am": "ቁም", "en": "Stand (m)"},
        {"am": "ቁሚ", "en": "Stand (f)"}
      ]
    },
    {
      "slug": "sing",
      "am": "መዘመር",
      "en": "Sing",
      "subcategory": "play",
      "word_type": "action",
      "has_related": true,
      "related": [
        {"am": "እዘምራለሁ", "en": "I sing"},
        {"am": "ዘምር", "en": "Sing (m)"},
        {"am": "ዘምሪ", "en": "Sing (f)"},
        {"am": "እንዘምር", "en": "Let's sing"}
      ]
    },
    {
      "slug": "dance",
      "am": "መደነስ",
      "en": "Dance",
      "subcategory": "play",
      "word_type": "action",
      "has_related": true,
      "related": [
        {"am": "እደነሳለሁ", "en": "I dance"},
        {"am": "ደንስ", "en": "Dance (m)"},
        {"am": "ደንሺ", "en": "Dance (f)"},
        {"am": "እንደንስ", "en": "Let's dance"}
      ]
    },
    {
      "slug": "cook",
      "am": "ማብሰል",
      "en": "Cook",
      "subcategory": "daily",
      "word_type": "action",
      "has_related": true,
      "related": [
        {"am": "አበስላለሁ", "en": "I cook"},
        {"am": "አብስል", "en": "Cook (m)"},
        {"am": "አብስዪ", "en": "Cook (f)"}
      ]
    },
    {
      "slug": "clean",
      "am": "ማጽዳት",
      "en": "Clean",
      "subcategory": "daily",
      "word_type": "action",
      "has_related": true,
      "related": [
        {"am": "አጸዳለሁ", "en": "I clean"},
        {"am": "አጽዳ", "en": "Clean (m)"},
        {"am": "አጽጂ", "en": "Clean (f)"}
      ]
    },
    {
      "slug": "wait_action",
      "am": "መጠበቅ",
      "en": "Wait",
      "subcategory": "daily",
      "word_type": "action",
      "has_related": true,
      "related": [
        {"am": "እጠብቃለሁ", "en": "I wait"},
        {"am": "ጠብቅ", "en": "Wait (m)"},
        {"am": "ጠብቂ", "en": "Wait (f)"}
      ]
    }
  ];

  final newBody = [
    {
      "slug": "nose",
      "am": "አፍንጫ",
      "en": "Nose",
      "subcategory": "head",
      "word_type": "body"
    },
    {
      "slug": "hair",
      "am": "ፀጉር",
      "en": "Hair",
      "subcategory": "head",
      "word_type": "body"
    },
    {
      "slug": "arm",
      "am": "ክንድ",
      "en": "Arm",
      "subcategory": "limbs",
      "word_type": "body"
    },
    {
      "slug": "leg",
      "am": "እግር",
      "en": "Leg",
      "subcategory": "limbs",
      "word_type": "body"
    },
    {
      "slug": "finger",
      "am": "ጣት",
      "en": "Finger",
      "subcategory": "limbs",
      "word_type": "body"
    },
    {
      "slug": "knee",
      "am": "ጉልበት",
      "en": "Knee",
      "subcategory": "limbs",
      "word_type": "body"
    },
    {
      "slug": "bandage",
      "am": "ፋሻ",
      "en": "Bandage",
      "subcategory": "health",
      "word_type": "body"
    }
  ];

  final newAnimals = [
    {
      "slug": "goat",
      "am": "ፍየል",
      "en": "Goat",
      "subcategory": "pets",
      "word_type": "animal"
    },
    {
      "slug": "rabbit",
      "am": "ጥንቸል",
      "en": "Rabbit",
      "subcategory": "pets",
      "word_type": "animal"
    },
    {
      "slug": "fish",
      "am": "ዓሣ",
      "en": "Fish",
      "subcategory": "pets",
      "word_type": "animal"
    },
    {
      "slug": "duck",
      "am": "ዳክዬ",
      "en": "Duck",
      "subcategory": "pets",
      "word_type": "animal"
    },
    {
      "slug": "elephant",
      "am": "ዝሆን",
      "en": "Elephant",
      "subcategory": "wild",
      "word_type": "animal"
    },
    {
      "slug": "monkey",
      "am": "ጦጣ",
      "en": "Monkey",
      "subcategory": "wild",
      "word_type": "animal"
    },
    {
      "slug": "bee",
      "am": "ንብ",
      "en": "Bee",
      "subcategory": "wild",
      "word_type": "animal"
    }
  ];

  for (final cat in categories) {
    final slug = cat['slug'];
    final items = cat['items'] as List<dynamic>;
    if (slug == 'places') {
      items.addAll(newPlaces);
      print('places now has ${items.length} items');
    } else if (slug == 'actions') {
      items.addAll(newActions);
      print('actions now has ${items.length} items');
    } else if (slug == 'body') {
      items.addAll(newBody);
      print('body now has ${items.length} items');
    } else if (slug == 'animals') {
      items.addAll(newAnimals);
      print('animals now has ${items.length} items');
    }
  }

  data['version'] = 5;

  const encoder = JsonEncoder.withIndent('  ');
  file.writeAsStringSync(encoder.convert(data));
  print('Successfully updated vocabulary.json to version 5 with 30 new items!');
}

