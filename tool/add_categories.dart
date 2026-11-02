// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

void main() {
  final file = File('assets/seed/vocabulary.json');
  final data = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  final categories = data['categories'] as List;

  data['version'] = 4; // bump seed version for SQLite auto re-seed

  final existingSlugs = categories.map((c) => c['slug'] as String).toSet();

  final newCategories = [
    {
      "slug": "places",
      "name_am": "ቦታዎች",
      "name_en": "Places",
      "color": "#7B1FA2",
      "icon": "place",
      "subcategories": [
        {"slug": "all", "name_am": "ሁሉንም", "name_en": "All"},
        {"slug": "daily", "name_am": "የዕለት ተዕለት", "name_en": "Daily"},
        {"slug": "community", "name_am": "ማህበረሰብ", "name_en": "Community"}
      ],
      "items": [
        {
          "slug": "school",
          "am": "ትምህርት ቤት",
          "en": "School",
          "subcategory": "daily",
          "word_type": "place"
        },
        {
          "slug": "house",
          "am": "ቤት",
          "en": "Home / House",
          "subcategory": "daily",
          "word_type": "place"
        },
        {
          "slug": "hospital",
          "am": "ሆስፒታል",
          "en": "Hospital / Clinic",
          "subcategory": "community",
          "word_type": "place"
        },
        {
          "slug": "church",
          "am": "ቤተክርስቲያን",
          "en": "Church",
          "subcategory": "community",
          "word_type": "place"
        },
        {
          "slug": "mosque",
          "am": "መስጊድ",
          "en": "Mosque",
          "subcategory": "community",
          "word_type": "place"
        },
        {
          "slug": "market",
          "am": "ገበያ",
          "en": "Market / Shop",
          "subcategory": "community",
          "word_type": "place"
        },
        {
          "slug": "playground",
          "am": "መጫወቻ ቦታ",
          "en": "Playground",
          "subcategory": "daily",
          "word_type": "place"
        },
        {
          "slug": "restroom",
          "am": "መጸዳጃ ቤት",
          "en": "Restroom",
          "subcategory": "daily",
          "word_type": "place"
        }
      ]
    },
    {
      "slug": "actions",
      "name_am": "እንቅስቃሴዎች",
      "name_en": "Actions",
      "color": "#E65100",
      "icon": "directions_run",
      "subcategories": [
        {"slug": "all", "name_am": "ሁሉንም", "name_en": "All"},
        {"slug": "play", "name_am": "ጨዋታ", "name_en": "Play"},
        {"slug": "daily", "name_am": "ዕለት ተዕለት", "name_en": "Daily"},
        {"slug": "learning", "name_am": "ትምህርት", "name_en": "Learning"}
      ],
      "items": [
        {
          "slug": "play",
          "am": "መጫወት",
          "en": "Play",
          "subcategory": "play",
          "word_type": "action",
          "has_related": true,
          "related": [
            {"am": "እጫወታለሁ", "en": "I play"},
            {"am": "ተጫወት", "en": "Play (m)"},
            {"am": "ተጫወቺ", "en": "Play (f)"},
            {"am": "እንጫወት", "en": "Let's play"},
            {"am": "አልጫወትም", "en": "I don't play"}
          ]
        },
        {
          "slug": "run",
          "am": "መሮጥ",
          "en": "Run",
          "subcategory": "play",
          "word_type": "action",
          "has_related": true,
          "related": [
            {"am": "እሮጣለሁ", "en": "I run"},
            {"am": "ሩጥ", "en": "Run (m)"},
            {"am": "ሩጪ", "en": "Run (f)"},
            {"am": "እንሩጥ", "en": "Let's run"}
          ]
        },
        {
          "slug": "walk",
          "am": "መራመድ",
          "en": "Walk",
          "subcategory": "daily",
          "word_type": "action",
          "has_related": true,
          "related": [
            {"am": "እራመዳለሁ", "en": "I walk"},
            {"am": "ተራመድ", "en": "Walk (m)"},
            {"am": "ተራመጂ", "en": "Walk (f)"}
          ]
        },
        {
          "slug": "wash",
          "am": "መታጠብ",
          "en": "Wash",
          "subcategory": "daily",
          "word_type": "action",
          "has_related": true,
          "related": [
            {"am": "እታጠባለሁ", "en": "I wash"},
            {"am": "ታጠብ", "en": "Wash (m)"},
            {"am": "ታጠቢ", "en": "Wash (f)"},
            {"am": "ተጣጠቡ", "en": "Wash (plural)"}
          ]
        },
        {
          "slug": "read",
          "am": "ማንበብ",
          "en": "Read",
          "subcategory": "learning",
          "word_type": "action",
          "has_related": true,
          "related": [
            {"am": "አነባለሁ", "en": "I read"},
            {"am": "አንብብ", "en": "Read (m)"},
            {"am": "አንብቢ", "en": "Read (f)"},
            {"am": "አንብቡ", "en": "Read (plural)"}
          ]
        },
        {
          "slug": "write",
          "am": "መጻፍ",
          "en": "Write",
          "subcategory": "learning",
          "word_type": "action",
          "has_related": true,
          "related": [
            {"am": "እጽፋለሁ", "en": "I write"},
            {"am": "ጻፍ", "en": "Write (m)"},
            {"am": "ጻፊ", "en": "Write (f)"},
            {"am": "ጻፉ", "en": "Write (plural)"}
          ]
        },
        {
          "slug": "listen",
          "am": "ማዳመጥ",
          "en": "Listen",
          "subcategory": "learning",
          "word_type": "action",
          "has_related": true,
          "related": [
            {"am": "አዳምጣለሁ", "en": "I listen"},
            {"am": "አዳምጥ", "en": "Listen (m)"},
            {"am": "አዳምጪ", "en": "Listen (f)"},
            {"am": "አዳምጡ", "en": "Listen (plural)"}
          ]
        },
        {
          "slug": "draw",
          "am": "መሳል",
          "en": "Draw",
          "subcategory": "play",
          "word_type": "action",
          "has_related": true,
          "related": [
            {"am": "እስላለሁ", "en": "I draw"},
            {"am": "ሳል", "en": "Draw (m)"},
            {"am": "ሳዪ", "en": "Draw (f)"}
          ]
        }
      ]
    },
    {
      "slug": "body",
      "name_am": "የሰውነት ክፍሎች",
      "name_en": "Body & Health",
      "color": "#D84315",
      "icon": "accessibility_new",
      "subcategories": [
        {"slug": "all", "name_am": "ሁሉንም", "name_en": "All"},
        {"slug": "head", "name_am": "ራስ እና ፊት", "name_en": "Head & Face"},
        {"slug": "limbs", "name_am": "እጅ እና እግር", "name_en": "Limbs"},
        {"slug": "health", "name_am": "ጤና", "name_en": "Health"}
      ],
      "items": [
        {
          "slug": "head",
          "am": "ራስ",
          "en": "Head",
          "subcategory": "head",
          "word_type": "body"
        },
        {
          "slug": "eye",
          "am": "ዐይን",
          "en": "Eye",
          "subcategory": "head",
          "word_type": "body"
        },
        {
          "slug": "ear",
          "am": "ጆሮ",
          "en": "Ear",
          "subcategory": "head",
          "word_type": "body"
        },
        {
          "slug": "mouth",
          "am": "አፍ",
          "en": "Mouth",
          "subcategory": "head",
          "word_type": "body"
        },
        {
          "slug": "teeth",
          "am": "ጥርስ",
          "en": "Teeth",
          "subcategory": "head",
          "word_type": "body"
        },
        {
          "slug": "hand",
          "am": "እጅ",
          "en": "Hand",
          "subcategory": "limbs",
          "word_type": "body"
        },
        {
          "slug": "foot",
          "am": "እግር",
          "en": "Foot",
          "subcategory": "limbs",
          "word_type": "body"
        },
        {
          "slug": "stomach",
          "am": "ሆድ",
          "en": "Stomach",
          "subcategory": "health",
          "word_type": "body"
        },
        {
          "slug": "medicine",
          "am": "መድኃኒት",
          "en": "Medicine",
          "subcategory": "health",
          "word_type": "body"
        }
      ]
    },
    {
      "slug": "animals",
      "name_am": "እንስሳት",
      "name_en": "Animals",
      "color": "#F57F17",
      "icon": "pets",
      "subcategories": [
        {"slug": "all", "name_am": "ሁሉንም", "name_en": "All"},
        {"slug": "pets", "name_am": "የቤት እንስሳት", "name_en": "Pets & Farm"},
        {"slug": "wild", "name_am": "የዱር እንስሳት", "name_en": "Wild Animals"}
      ],
      "items": [
        {
          "slug": "dog",
          "am": "ውሻ",
          "en": "Dog",
          "subcategory": "pets",
          "word_type": "animal"
        },
        {
          "slug": "cat",
          "am": "ድመት",
          "en": "Cat",
          "subcategory": "pets",
          "word_type": "animal"
        },
        {
          "slug": "cow",
          "am": "ላም",
          "en": "Cow",
          "subcategory": "pets",
          "word_type": "animal"
        },
        {
          "slug": "sheep",
          "am": "በግ",
          "en": "Sheep",
          "subcategory": "pets",
          "word_type": "animal"
        },
        {
          "slug": "chicken_animal",
          "am": "ዶሮ",
          "en": "Chicken",
          "subcategory": "pets",
          "word_type": "animal"
        },
        {
          "slug": "bird",
          "am": "ወፍ",
          "en": "Bird",
          "subcategory": "pets",
          "word_type": "animal"
        },
        {
          "slug": "horse",
          "am": "ፈረስ",
          "en": "Horse",
          "subcategory": "pets",
          "word_type": "animal"
        },
        {
          "slug": "donkey",
          "am": "አህያ",
          "en": "Donkey",
          "subcategory": "pets",
          "word_type": "animal"
        },
        {
          "slug": "lion",
          "am": "አንበሳ",
          "en": "Lion",
          "subcategory": "wild",
          "word_type": "animal"
        }
      ]
    }
  ];

  int added = 0;
  for (final cat in newCategories) {
    final slug = cat['slug'] as String;
    if (!existingSlugs.contains(slug)) {
      categories.add(cat);
      added++;
      print('Added category $slug with ${(cat['items'] as List).length} items.');
    } else {
      print('Category $slug already exists.');
    }
  }

  file.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(data));
  print('Added $added new categories. Total categories: ${categories.length}.');
}

