/// Keyword table used by UCD007 step 2.3 to suggest a category for a scanned
/// receipt line.
///
/// This file is intentionally pure Dart: no Flutter and no ML Kit imports, so
/// the matching can be unit tested without a device. The keys are the category
/// document IDs declared in `Category.defaults`, so a matched value can be
/// handed straight to `ScannedItem.suggestedCategoryId`.
library;

/// Category ID keyed keyword table. Keywords are lower case; Malay and English
/// spellings are both listed because campus receipts mix the two.
///
/// A keyword that contains a space is matched as a phrase anywhere in the item
/// name (for example `ubat gigi`). A keyword of four characters or fewer is
/// matched only as a whole word, so `bas` does not match `basikal`. Longer
/// keywords also match inside a word, which absorbs plural and compound forms
/// such as `shampoos` or `nasilemak`.
const Map<String, List<String>> categoryKeywords = <String, List<String>>{
  'food-beverages': <String>[
    'nasi', 'mee', 'mi goreng', 'bihun', 'kuey teow', 'koay teow', 'laksa',
    'ayam', 'daging', 'burger', 'pizza', 'roti', 'bun', 'kuih', 'sate',
    'satay', 'maggi', 'nugget', 'sandwich', 'wrap', 'sushi', 'ramen',
    'tomyam', 'tom yam', 'rendang', 'sambal', 'lauk', 'makan', 'makanan',
    'meal', 'lunch', 'dinner', 'breakfast', 'sarapan', 'brunch', 'supper',
    'milo', 'kopi', 'coffee', 'latte', 'espresso', 'cappuccino', 'teh',
    'tea', 'juice', 'jus', 'sirap', 'limau', 'smoothie', 'milkshake',
    'bubble tea', 'boba', 'air mineral', 'mineral water', 'soya', 'yogurt',
    'ais krim', 'ice cream', 'cake', 'kek', 'donut', 'waffle', 'pancake',
    'chocolate bar', 'cafe', 'kafe', 'restoran', 'restaurant', 'warung',
    'mamak', 'kantin', 'canteen', 'kedai makan', 'food court', 'foodpanda',
    'grabfood', 'shopeefood', 'set a', 'set b', 'combo set', 'fried rice',
    'fried chicken', 'noodle', 'snack', 'keropok', 'popcorn',
  ],
  'transportation': <String>[
    'bas', 'bus', 'tiket bas', 'grab', 'grabcar', 'teksi', 'taxi', 'maxim',
    'indriver', 'e hailing', 'ehailing', 'petrol', 'petronas', 'shell',
    'caltex', 'bhp', 'ron95', 'ron97', 'diesel', 'fuel', 'tol', 'toll',
    'plus highway', 'touch n go reload', 'parking', 'parkir', 'tempat letak',
    'ktm', 'lrt', 'mrt', 'monorail', 'rapidkl', 'rapid kl', 'myrapid',
    'komuter', 'tambang', 'train ticket', 'van sewa', 'motor service',
    'tayar', 'servis kereta', 'car service', 'engine oil',
  ],
  'education': <String>[
    'buku', 'book', 'textbook', 'novel', 'pen', 'pensel', 'pencil', 'marker',
    'highlighter', 'pembaris', 'ruler', 'eraser', 'pemadam', 'stapler',
    'staples', 'glue', 'gam', 'scissors', 'calculator', 'kalkulator',
    'print', 'printing', 'cetak', 'fotokopi', 'photocopy', 'photostat',
    'binding', 'kertas', 'paper', 'kertas a4', 'nota', 'notebook',
    'note book', 'exercise book', 'buku latihan', 'file', 'fail', 'folder',
    'stationery', 'alat tulis', 'bookshop', 'koperasi', 'tuition', 'tuisyen',
    'course fee', 'kursus', 'workshop fee', 'lab coat', 'thesis', 'assignment',
    'ink cartridge', 'toner',
  ],
  'telecommunications': <String>[
    'topup', 'top up', 'reload', 'tambah nilai', 'prepaid', 'pre paid',
    'postpaid', 'post paid', 'celcom', 'celcomdigi', 'maxis', 'hotlink',
    'digi', 'umobile', 'u mobile', 'xpax', 'tunetalk', 'tune talk', 'yoodo',
    'unifi', 'unifi mobile', 'streamyx', 'broadband', 'internet', 'wifi',
    'data plan', 'pelan data', 'sim card', 'simcard', 'phone bill',
    'bil telefon', 'airtime',
  ],
  'groceries': <String>[
    'beras', 'gula', 'garam', 'tepung', 'telur', 'susu', 'milk powder',
    'minyak masak', 'cooking oil', 'kicap', 'sos', 'sauce', 'mayonnaise',
    'bawang', 'kentang', 'tomato', 'sayur', 'vegetable', 'buah', 'pisang',
    'banana', 'apple', 'orange', 'ikan', 'frozen', 'sardine', 'biskut',
    'biscuit', 'cereal', 'oat', 'jam', 'butter', 'cheese', 'bread loaf',
    'groceries', 'grocery', 'pasar', 'market', 'mydin', 'tesco', 'lotus',
    'giant', 'aeon', 'econsave', 'speedmart', '99 speedmart', 'jaya grocer',
    'village grocer', 'nsk', 'billion', 'sundry',
    // Packaged snacks and sweets bought for the pantry. A chocolate bar or a
    // snack eaten as a meal stays in Food & Beverages ("chocolate bar",
    // "snack"), which wins because the longer keyword is preferred.
    'chocolate', 'choc', 'coklat', 'cocoa', 'wafer', 'cracker', 'crackers',
    'chips', 'kerepek', 'candy', 'gula gula', 'gummy', 'party pack',
    'snack pack', 'jack n jill', 'cloud 9', 'munchy', 'apollo', 'mamee',
    'julie', 'hup seng', 'tiger biscuit', 'oreo', 'cadbury', 'kitkat',
    'kit kat', 'pringles', 'twisties', 'super ring', 'gardenia',
  ],
  'personal-care': <String>[
    'shampoo', 'syampu', 'conditioner', 'sabun', 'soap', 'body wash',
    'shower gel', 'ubat gigi', 'toothpaste', 'colgate', 'darlie',
    'toothbrush', 'berus gigi', 'mouthwash', 'deodorant', 'roll on',
    'perfume', 'minyak wangi', 'body spray', 'lotion', 'moisturizer',
    'cleanser', 'facial wash', 'face wash', 'sunscreen', 'sunblock',
    'skincare', 'serum', 'toner pad', 'razor', 'pencukur', 'shaving',
    'tisu', 'tissue', 'cotton bud', 'sanitary pad', 'tuala wanita',
    'pampers', 'diaper', 'hair gel', 'hair cream', 'nail clipper', 'barber',
    'haircut', 'gunting rambut', 'salon', 'makeup', 'make up', 'lipstick',
    'lip', 'foundation', 'setting spray', 'spray', 'mascara', 'blush',
    'eyeliner', 'cosmetic', 'kosmetik',
  ],
  'clothing': <String>[
    'baju', 'shirt', 't shirt', 'tshirt', 'kemeja', 'blouse', 'seluar',
    'pants', 'trousers', 'jeans', 'shorts', 'skirt', 'dress', 'kurta',
    'baju kurung', 'baju melayu', 'jubah', 'kasut', 'shoe', 'shoes',
    'sneaker', 'sandal', 'selipar', 'slipper', 'stokin', 'socks', 'tudung',
    'hijab', 'scarf', 'shawl', 'jaket', 'jacket', 'hoodie', 'sweater',
    'topi', 'cap', 'belt', 'tali pinggang', 'uniform', 'pakaian',
    'laundry', 'dobi', 'dry clean',
  ],
  'online-shopping': <String>[
    'shopee', 'lazada', 'tiktok shop', 'zalora', 'taobao', 'aliexpress',
    'temu', 'lelong', 'carousell', 'amazon', 'ebay', 'online order',
    'poslaju', 'pos laju', 'pos malaysia', 'shipping', 'postage', 'courier',
    'ninja van', 'j and t', 'flash express', 'dhl', 'tracking',
  ],
  'entertainment': <String>[
    'cinema', 'wayang', 'gsc', 'tgv', 'mbo', 'lotus five star', 'movie',
    'netflix', 'spotify', 'youtube premium', 'disney', 'viu', 'iqiyi',
    'wetv', 'apple music', 'subscription', 'langganan', 'game', 'games',
    'steam wallet', 'playstation', 'xbox', 'nintendo', 'roblox',
    'mobile legend', 'genshin', 'diamond top', 'karaoke', 'bowling',
    'arcade', 'theme park', 'concert', 'escape room', 'board game',
  ],
  'health': <String>[
    'clinic', 'klinik', 'hospital', 'doctor', 'doktor', 'consultation',
    'rawatan', 'ubat', 'medicine', 'panadol', 'paracetamol', 'antibiotic',
    'vitamin', 'supplement', 'collagen', 'pharmacy', 'farmasi', 'guardian',
    'watsons', 'caring', 'big pharmacy', 'face mask', 'surgical mask',
    'plaster', 'bandage', 'antiseptic', 'dettol', 'thermometer', 'dental',
    'dentist', 'pergigian', 'optical', 'spectacles', 'cermin mata',
    'contact lens', 'eye drop', 'cough syrup', 'ubat batuk', 'blood test',
    'xray', 'x ray',
  ],
  'sports-hobbies': <String>[
    'gym', 'fitness', 'membership gym', 'badminton', 'shuttlecock',
    'raket', 'racket', 'bola', 'futsal', 'football', 'basketball', 'netball',
    'volleyball', 'ping pong', 'table tennis', 'swimming', 'kolam renang',
    'jersey', 'jersi', 'sport shoe', 'running shoe', 'yoga', 'dumbbell',
    'skipping rope', 'treadmill', 'hiking', 'camping', 'basikal', 'bicycle',
    'cycling', 'skateboard', 'fishing', 'memancing', 'guitar', 'gitar',
    'ukulele', 'keyboard piano', 'art set', 'canvas', 'paint brush',
    'crochet', 'lego', 'puzzle',
  ],
  'travel': <String>[
    'flight', 'penerbangan', 'airasia', 'air asia', 'malindo', 'firefly',
    'batik air', 'malaysia airlines', 'airport', 'lapangan terbang',
    'boarding pass', 'baggage', 'bagasi', 'luggage', 'beg travel',
    'passport', 'pasport', 'visa fee', 'tour package', 'pakej pelancongan',
    'holiday', 'percutian', 'homestay booking', 'airbnb', 'resort',
    'ets ticket', 'ferry', 'feri', 'cruise', 'travel insurance',
    'tiket balik kampung',
  ],
  'accommodation': <String>[
    'rent', 'rental', 'sewa', 'sewa bilik', 'sewa rumah', 'hostel',
    'asrama', 'kolej kediaman', 'dorm', 'dormitory', 'room deposit',
    'deposit sewa', 'bilik', 'house deposit', 'utility', 'utiliti',
    'bil air', 'bil elektrik', 'bil api', 'electric bill', 'water bill',
    'tnb', 'syabas', 'air selangor', 'indah water', 'maintenance fee',
    'hotel', 'motel', 'guest house', 'penginapan',
  ],
};

/// Returns the category ID suggested for [itemName], or null when nothing
/// matched so the student picks a category manually (UCD007 alternative 2.3).
///
/// When several keywords match, the longest keyword wins: that is what keeps
/// `ubat gigi` in Personal Care instead of falling into Health through `ubat`.
/// Ties are resolved by the declaration order of [categoryKeywords], which
/// follows `Category.defaults`.
String? matchCategoryId(String itemName) {
  return suggestCategoryId(itemName, categoryKeywords);
}

/// The same matching as [matchCategoryId], over any keyword [table] keyed by
/// category ID. `CategoryCatalogue` builds a table that adds the keywords and
/// names of categories the administrator created, so they are suggested too.
///
/// When several keywords match, the longest wins; ties go to the entry that
/// comes first in [table].
String? suggestCategoryId(String itemName, Map<String, List<String>> table) {
  final normalised = _normaliseForMatching(itemName);
  if (normalised.trim().isEmpty) return null;

  final tokens = normalised
      .split(' ')
      .where((token) => token.isNotEmpty)
      .toSet();

  String? bestCategoryId;
  var bestKeywordLength = 0;

  for (final entry in table.entries) {
    for (final keyword in entry.value) {
      if (keyword.length <= bestKeywordLength) continue;
      if (_matches(normalised, tokens, keyword)) {
        bestCategoryId = entry.key;
        bestKeywordLength = keyword.length;
      }
    }
  }

  return bestCategoryId;
}

/// Longer keywords that must still match only as a whole word. `spray` is
/// generic, so it must not match inside another word; the longer phrases
/// `body spray` and `setting spray` still win over it.
const Set<String> _wholeWordOnly = <String>{'spray'};

bool _matches(String normalised, Set<String> tokens, String keyword) {
  if (keyword.contains(' ')) {
    return normalised.contains(keyword);
  }
  if (keyword.length <= 4 || _wholeWordOnly.contains(keyword)) {
    // Short keywords must be a whole word: "bas" must not match "basikal".
    return tokens.contains(keyword);
  }
  return normalised.contains(keyword);
}

/// A keyword written by an administrator, reduced to the form the matcher
/// compares against (lower case, punctuation as single spaces). Empty when
/// nothing usable is left.
String normaliseKeyword(String value) => _normaliseForMatching(value).trim();

/// Lower cases the name and reduces every non letter and non digit character
/// to a single space, so punctuation in OCR output cannot hide a keyword.
String _normaliseForMatching(String value) {
  final cleaned = value.toLowerCase().replaceAll(_nonAlphaNumeric, ' ');
  return ' ${cleaned.replaceAll(_repeatedSpace, ' ').trim()} ';
}

final RegExp _nonAlphaNumeric = RegExp(r'[^a-z0-9]');
final RegExp _repeatedSpace = RegExp(r'\s+');
