import 'dart:convert';
import 'dart:io';

void main() {
  final file = File('assets/seed/vocabulary.json');
  final data = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  data['version'] = 9;

  final categories = data['categories'] as List<dynamic>;

  for (final catObj in categories) {
    final cat = catObj as Map<String, dynamic>;
    final catSlug = cat['slug'] as String;
    final items = cat['items'] as List<dynamic>;

    switch (catSlug) {
      case 'home':
        for (final itObj in items) {
          final it = itObj as Map<String, dynamic>;
          final slug = it['slug'] as String;
          if (slug == 'stop' || slug == 'sleep' || slug == 'help_me') {
            it['subcategory'] = 'verbs';
            it['word_type'] = 'verb';
          }
        }
        break;

      case 'feelings':
        cat['subcategories'] = [
          {'slug': 'all', 'name_am': 'ሁሉንም', 'name_en': 'All'},
          {'slug': 'feelings', 'name_am': 'ስሜቶች', 'name_en': 'Emotions'},
          {'slug': 'needs', 'name_am': 'አካላዊ ስሜቶች', 'name_en': 'Physical States'},
          {'slug': 'time', 'name_am': 'ጊዜ', 'name_en': 'Time'},
        ];
        const needsSlugs = {
          'fell',
          'sleepy',
          'sick',
          'tired',
          'hungry',
          'thirsty',
          'hot',
          'cold',
        };
        const timeSlugs = {
          'now',
          'today',
          'earlier',
          'yesterday',
          'tomorrow',
          'tonight',
          'soon',
        };
        for (final itObj in items) {
          final it = itObj as Map<String, dynamic>;
          final slug = it['slug'] as String;
          if (timeSlugs.contains(slug)) {
            it['subcategory'] = 'time';
            it['word_type'] = 'time';
          } else if (needsSlugs.contains(slug)) {
            it['subcategory'] = 'needs';
            it['word_type'] = 'feeling';
          } else {
            it['subcategory'] = 'feelings';
            it['word_type'] = 'feeling';
          }
        }
        break;

      case 'food':
        cat['subcategories'] = [
          {'slug': 'all', 'name_am': 'ሁሉንም', 'name_en': 'All'},
          {'slug': 'traditional', 'name_am': 'ባህላዊ ምግቦች', 'name_en': 'Traditional'},
          {'slug': 'breakfast', 'name_am': 'ቁርስ', 'name_en': 'Breakfast'},
          {'slug': 'everyday', 'name_am': 'የዘወትር ምግቦች', 'name_en': 'Everyday Food'},
          {'slug': 'fruits', 'name_am': 'ፍራፍሬዎች', 'name_en': 'Fruits'},
          {'slug': 'drinks', 'name_am': 'መጠጦች', 'name_en': 'Drinks'},
        ];
        const traditionalSlugs = {
          'injera',
          'gomen',
          'shiro',
          'wat',
          'doro_wat',
          'tibs',
          'firfir',
          'kinche',
          'genfo',
          'kolo',
          'kitfo',
          'ayib',
          'misir',
          'kik',
        };
        const breakfastSlugs = {
          'scrambled_eggs',
          'dabo',
          'egg',
          'honey',
          'biscuit',
        };
        const fruitSlugs = {
          'banana',
          'apple',
          'orange',
          'mango',
          'papaya',
        };
        const drinkSlugs = {
          'milk',
          'juice',
          'tea',
          'coffee',
          'soda',
        };
        for (final itObj in items) {
          final it = itObj as Map<String, dynamic>;
          final slug = it['slug'] as String;
          if (traditionalSlugs.contains(slug)) {
            it['subcategory'] = 'traditional';
          } else if (breakfastSlugs.contains(slug)) {
            it['subcategory'] = 'breakfast';
          } else if (fruitSlugs.contains(slug)) {
            it['subcategory'] = 'fruits';
          } else if (drinkSlugs.contains(slug)) {
            it['subcategory'] = 'drinks';
          } else {
            it['subcategory'] = 'everyday';
          }
          it['word_type'] = 'food';
        }
        break;

      case 'objects':
        cat['subcategories'] = [
          {'slug': 'all', 'name_am': 'ሁሉንም', 'name_en': 'All'},
          {'slug': 'clothes', 'name_am': 'ልብሶች', 'name_en': 'Clothes'},
          {'slug': 'school', 'name_am': 'የትምህርት እቃዎች', 'name_en': 'School Items'},
          {'slug': 'home', 'name_am': 'የቤት እቃዎች', 'name_en': 'Home Objects'},
          {'slug': 'play', 'name_am': 'መጫወቻዎች', 'name_en': 'Toys & Play'},
        ];
        const playSlugs = {'balloon', 'toy', 'ball', 'car'};
        for (final itObj in items) {
          final it = itObj as Map<String, dynamic>;
          final slug = it['slug'] as String;
          if (playSlugs.contains(slug)) {
            it['subcategory'] = 'play';
          }
          it['word_type'] = 'object';
        }
        break;

      case 'people':
        const generalPeople = {'boy', 'girl', 'man', 'woman', 'child'};
        for (final itObj in items) {
          final it = itObj as Map<String, dynamic>;
          final slug = it['slug'] as String;
          if (generalPeople.contains(slug)) {
            it['subcategory'] = 'community';
          }
          it['word_type'] = 'person';
        }
        break;

      case 'greetings':
        for (final itObj in items) {
          final it = itObj as Map<String, dynamic>;
          it['word_type'] = 'greeting';
        }
        break;

      case 'places':
        cat['subcategories'] = [
          {'slug': 'all', 'name_am': 'ሁሉንም', 'name_en': 'All'},
          {'slug': 'daily', 'name_am': 'የዘወትር ቦታዎች', 'name_en': 'Everyday Places'},
          {'slug': 'services', 'name_am': 'አገልግሎት መስጫዎች', 'name_en': 'Services & Worship'},
          {'slug': 'travel', 'name_am': 'መዝናኛ እና ጉዞ', 'name_en': 'Travel & Leisure'},
        ];
        const dailyPlaces = {
          'house',
          'room',
          'kitchen',
          'school',
          'library',
          'restroom',
          'playground',
          'garden',
          'park',
        };
        const servicePlaces = {
          'hospital',
          'pharmacy',
          'church',
          'mosque',
          'market',
          'shop',
          'restaurant',
          'bank',
          'post_office',
        };
        for (final itObj in items) {
          final it = itObj as Map<String, dynamic>;
          final slug = it['slug'] as String;
          if (dailyPlaces.contains(slug)) {
            it['subcategory'] = 'daily';
          } else if (servicePlaces.contains(slug)) {
            it['subcategory'] = 'services';
          } else {
            it['subcategory'] = 'travel';
          }
          it['word_type'] = 'place';
        }
        break;

      case 'actions':
        cat['subcategories'] = [
          {'slug': 'all', 'name_am': 'ሁሉንም', 'name_en': 'All'},
          {'slug': 'movement', 'name_am': 'እንቅስቃሴ', 'name_en': 'Movement & Play'},
          {'slug': 'daily_actions', 'name_am': 'የዕለት ተዕለት', 'name_en': 'Daily Care & Tasks'},
          {'slug': 'learning', 'name_am': 'ትምህርት እና ፈጠራ', 'name_en': 'Learning & Senses'},
        ];
        const movementActions = {
          'play',
          'run',
          'walk',
          'jump',
          'sit',
          'stand',
          'dance',
          'swim',
          'climb',
          'push',
        };
        const learningActions = {
          'read',
          'write',
          'listen',
          'draw',
          'sing',
          'look_action',
        };
        for (final itObj in items) {
          final it = itObj as Map<String, dynamic>;
          final slug = it['slug'] as String;
          if (movementActions.contains(slug)) {
            it['subcategory'] = 'movement';
          } else if (learningActions.contains(slug)) {
            it['subcategory'] = 'learning';
          } else {
            it['subcategory'] = 'daily_actions';
          }
          it['word_type'] = 'verb';
        }
        break;

      case 'body':
        cat['subcategories'] = [
          {'slug': 'all', 'name_am': 'ሁሉንም', 'name_en': 'All'},
          {'slug': 'head_face', 'name_am': 'ራስ እና ፊት', 'name_en': 'Head & Face'},
          {'slug': 'body_limbs', 'name_am': 'አካል እና እጅ/እግር', 'name_en': 'Body & Limbs'},
          {'slug': 'health', 'name_am': 'ጤና እና ህክምና', 'name_en': 'Health & Medical'},
        ];
        const headFace = {
          'head',
          'face',
          'eye',
          'ear',
          'nose',
          'mouth',
          'teeth',
          'tongue',
          'hair',
          'neck',
        };
        const healthSlugs = {
          'pain',
          'fever',
          'medicine',
          'bandage',
          'injection',
        };
        for (final itObj in items) {
          final it = itObj as Map<String, dynamic>;
          final slug = it['slug'] as String;
          if (headFace.contains(slug)) {
            it['subcategory'] = 'head_face';
          } else if (healthSlugs.contains(slug)) {
            it['subcategory'] = 'health';
          } else {
            it['subcategory'] = 'body_limbs';
          }
          it['word_type'] = 'body';
        }
        break;

      case 'animals':
        cat['subcategories'] = [
          {'slug': 'all', 'name_am': 'ሁሉንም', 'name_en': 'All'},
          {'slug': 'domestic', 'name_am': 'የቤት እንስሳት', 'name_en': 'Domestic & Farm'},
          {'slug': 'wild', 'name_am': 'የዱር እንስሳት', 'name_en': 'Wild Animals'},
        ];
        const domesticAnimals = {
          'dog',
          'cat',
          'cow',
          'sheep',
          'chicken_animal',
          'horse',
          'donkey',
          'goat',
          'rabbit',
          'duck',
          'camel',
          'pig',
        };
        for (final itObj in items) {
          final it = itObj as Map<String, dynamic>;
          final slug = it['slug'] as String;
          if (domesticAnimals.contains(slug)) {
            it['subcategory'] = 'domestic';
          } else {
            it['subcategory'] = 'wild';
          }
          it['word_type'] = 'animal';
        }
        break;
    }
  }

  final encoder = const JsonEncoder.withIndent('  ');
  file.writeAsStringSync('${encoder.convert(data)}\n');
  print('Successfully updated assets/seed/vocabulary.json to version 9');
}
