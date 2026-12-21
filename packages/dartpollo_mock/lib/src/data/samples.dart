import 'dart:convert';

import 'hash.dart';
import 'words.dart';

/// The place that needs a value.
class Sample {
  Sample({
    required this.seed,
    required this.index,
    required this.typeName,
    required this.now,
    required int valueSeed,
  }) : draw = Draw(valueSeed);

  /// Belongs to the object, so its fields can match each other.
  final int seed;

  /// The position of the object in its collection, from 1.
  final int index;
  final String typeName;
  final DateTime now;

  /// Belongs to the one value.
  final Draw draw;

  // Neighbours in a collection get different names.
  late final String firstName =
      firstNames[(index * 7 + seed % 5) % firstNames.length];
  late final String lastName =
      lastNames[(index * 11 + index ~/ firstNames.length) % lastNames.length];
  late final String login = '$firstName.$lastName'.toLowerCase();
  late final String words =
      '${adjectives[mix(seed, 1) % adjectives.length]} '
      '${nouns[(index * 3 + mix(seed, 2)) % nouns.length]}';
  late final ({
    String city,
    String region,
    String country,
    String code,
    String zone,
    double latitude,
    double longitude,
  })
  place = places[mix(seed, 3) % places.length];

  late final DateTime created = now.subtract(
    Duration(minutes: 60 + mix(seed, 4) % (700 * 24 * 60)),
  );

  late final DateTime start = now.add(
    Duration(hours: mix(seed, 5) % (90 * 24) - 30 * 24),
  );

  String get slug => words.toLowerCase().replaceAll(' ', '-');

  /// A moment from [from] up to [to].
  DateTime during(DateTime from, DateTime to) => from.add(
    Duration(
      minutes: (to.difference(from).inMinutes * draw.fraction()).floor(),
    ),
  );
}

typedef Kind = Object Function(Sample s);

String _number(int value, int width) => '$value'.padLeft(width, '0');

String printDate(DateTime t) =>
    '${_number(t.year, 4)}-${_number(t.month, 2)}-${_number(t.day, 2)}';

String printTime(DateTime t) =>
    '${_number(t.hour, 2)}:${_number(t.minute, 2)}:${_number(t.second, 2)}';

String printDateTime(DateTime t) => '${printDate(t)}T${printTime(t)}Z';

Kind _int(int min, int max) =>
    (s) => s.draw.between(min, max);

Kind _decimal(double min, double max, int digits) =>
    (s) => double.parse(
      (min + (max - min) * s.draw.fraction()).toStringAsFixed(digits),
    );

/// Every kind of value the generator knows. The names are used by
/// `MockValue.like` and by `$like` in the settings file.
final Map<String, Kind> kinds = {
  // People
  'firstName': (s) => s.firstName,
  'lastName': (s) => s.lastName,
  'fullName': (s) => '${s.firstName} ${s.lastName}',
  'username': (s) => s.login,
  'email': (s) => '${s.login}@example.com',
  // 555-0100 to 555-0199 are reserved for fiction in every US area code.
  'phone': (s) =>
      '+1 ${s.draw.pick(const [202, 303, 404, 512, 617, 702])} 555 '
      '01${s.draw.digits(2)}',
  'jobTitle': (s) => s.draw.pick(jobTitles),
  'department': (s) => s.draw.pick(departments),
  'role': (s) => s.draw.pick(roles),
  'gender': (s) => s.draw.pick(const ['female', 'male', 'nonbinary']),
  'birthday': (s) => DateTime.utc(
    s.now.year - s.draw.between(18, 80),
    s.draw.between(1, 12),
    s.draw.between(1, 28),
  ),
  // Places
  'street': (s) => '${s.draw.between(1, 240)} ${s.draw.pick(streets)}',
  'address': (s) =>
      '${s.draw.between(1, 240)} ${s.draw.pick(streets)}, ${s.place.city}',
  'city': (s) => s.place.city,
  'region': (s) => s.place.region,
  'country': (s) => s.place.country,
  'countryCode': (s) => s.place.code,
  'postcode': (s) => s.draw.digits(5),
  'timezone': (s) => s.place.zone,
  'latitude': (s) => s.place.latitude,
  'longitude': (s) => s.place.longitude,
  // Text
  'title': (s) => s.words,
  'phrase': (s) => '${s.draw.pick(adjectives)} ${s.draw.pick(nouns)}',
  'word': (s) => s.draw.pick(nouns).toLowerCase(),
  'sentence': (s) => s.draw.pick(sentences),
  'paragraph': (s) {
    final start = s.draw.below(sentences.length);
    return [
      for (var i = 0; i < 4; i++) sentences[(start + i * 5) % sentences.length],
    ].join(' ');
  },
  'html': (s) => '<p>${s.draw.pick(sentences)}</p>',
  'slug': (s) => s.slug,
  'category': (s) => s.draw.pick(categories),
  'status': (s) => s.draw.pick(statuses),
  'emoji': (s) => s.draw.pick(const ['👍', '🎉', '🚀', '❤️', '👀']),
  // Things
  'company': (s) =>
      '${nouns[(s.index * 3 + mix(s.seed, 2)) % nouns.length]} '
      '${companySuffixes[mix(s.seed, 6) % companySuffixes.length]}',
  'product': (s) =>
      '${adjectives[mix(s.seed, 1) % adjectives.length]} '
      '${products[(s.index + mix(s.seed, 2)) % products.length]}',
  'color': (s) => '#${s.draw.hex(6)}',
  'currency': (s) => s.draw.pick(const ['EUR', 'GBP', 'IDR', 'JPY', 'USD']),
  'language': (s) =>
      s.draw.pick(const ['English', 'French', 'Indonesian', 'Japanese']),
  'languageCode': (s) => s.draw.pick(const ['en', 'fr', 'id', 'ja', 'pt']),
  'locale': (s) => s.draw.pick(const ['en-GB', 'en-US', 'fr-FR', 'id-ID']),
  'sku': (s) => 'SKU-${s.draw.digits(6)}',
  'barcode': (s) => '000${s.draw.digits(10)}',
  // Web. example.com and 192.0.2.0/24 are reserved for documentation.
  'url': (s) => 'https://example.com/${s.slug}',
  'image': (s) =>
      'https://example.com/images/${s.typeName.toLowerCase()}-${s.index}.png',
  'domain': (s) => '${s.slug}.example.com',
  'ip': (s) => '192.0.2.${s.draw.between(1, 254)}',
  'userAgent': (s) => 'MockBrowser/1.0',
  'path': (s) => '/files/${s.slug}.txt',
  'fileName': (s) => '${s.slug}.txt',
  'mimeType': (s) =>
      s.draw.pick(const ['image/png', 'text/plain', 'application/pdf']),
  // Computers
  'uuid': (s) {
    final hex = s.draw.hex(32);
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '4${hex.substring(13, 16)}-a${hex.substring(17, 20)}-'
        '${hex.substring(20)}';
  },
  'hex': (s) => s.draw.hex(40),
  'base64': (s) => base64.encode(utf8.encode(s.words)),
  'token': (s) => 'fake-token-${s.draw.hex(8)}',
  'version': (s) =>
      '${s.draw.below(5)}.${s.draw.below(20)}.${s.draw.below(10)}',
  'card': (s) => '**** **** **** ${s.draw.digits(4)}',
  // Moments
  'created': (s) => s.created,
  'updated': (s) => s.during(s.created, s.now),
  'past': (s) => s.during(s.created, s.now),
  'future': (s) => s.now.add(Duration(minutes: s.draw.between(60, 130000))),
  'start': (s) => s.start,
  'end': (s) => s.start.add(Duration(hours: s.draw.between(1, 240))),
  'date': (s) => printDate(s.during(s.created, s.now)),
  'dateTime': (s) => printDateTime(s.during(s.created, s.now)),
  'time': (s) => printTime(s.during(s.created, s.now)),
  'duration': (s) => 'PT${s.draw.between(5, 120)}M',
  // Numbers
  'integer': _int(1, 1000),
  'decimal': _decimal(0, 1000, 2),
  'index': (s) => s.index,
  'age': _int(18, 80),
  'year': _int(1990, 2026),
  'month': _int(1, 12),
  'day': _int(1, 28),
  'hour': _int(0, 23),
  'count': _int(0, 250),
  'bigCount': _int(0, 25000),
  'quantity': _int(1, 12),
  'rating': _decimal(2.5, 5, 1),
  'share': _decimal(0, 1, 2),
  'percent': _int(0, 100),
  'price': _decimal(3, 250, 2),
  'pixels': (s) => s.draw.between(2, 20) * 100,
  'seconds': _int(20, 600),
  'bytes': _int(1000, 5000000),
  'small': _int(1, 10),
};

Map<String, String> _index(Map<String, String> wordsByKind) => {
  for (final MapEntry(key: kind, value: words) in wordsByKind.entries)
    for (final word in words.split(' ')) word: kind,
};

/// Text kinds by the last one or two words of a field name.
final Map<String, String> _textKinds = _index(const {
  'firstName': 'firstname givenname forename middlename',
  'lastName': 'lastname surname familyname',
  'fullName':
      'fullname displayname realname legalname authorname ownername '
      'customername sendername recipientname contactname author contact '
      'owner sender recipient assignee reviewer creator director artist '
      'signature',
  'username': 'username login handle nickname nick screenname alias',
  'email': 'email emailaddress mail',
  'phone':
      'phone phonenumber mobile mobilenumber tel telephone fax whatsapp '
      'cellphone',
  'jobTitle': 'jobtitle job occupation profession position designation',
  'department': 'department division',
  'role': 'role permission',
  'gender': 'gender sex',
  'birthday': 'birthday birthdate dob dateofbirth',
  'street': 'street streetaddress addressline line1 address1 road',
  'address': 'address location fulladdress venue',
  'city': 'city town cityname locality',
  'region': 'region province county statename district',
  'country': 'country countryname nationality',
  'countryCode': 'countrycode countryiso',
  'postcode': 'postcode zip zipcode postalcode',
  'timezone': 'timezone tz',
  'latitude': 'latitude lat',
  'longitude': 'longitude lng lon long',
  'title': 'title headline heading subject caption label topic',
  'word': 'word keyword',
  'sentence':
      'description bio summary about excerpt intro overview abstract '
      'details subtitle tagline snippet message comment note reason question '
      'answer review quote feedback shortdescription hint instructions '
      'greeting tip motto slogan',
  'paragraph': 'body content text article story notes readme markdown terms',
  'html': 'html bodyhtml',
  'slug': 'slug permalinkslug',
  'category': 'category genre tag type kind classification cuisine industry',
  'status': 'status stage phase',
  'emoji': 'emoji reaction',
  'company':
      'company companyname organization organisation employer brand '
      'publisher vendor manufacturer supplier merchant shop shopname store '
      'storename brandname organizationname',
  'product': 'product productname item itemname',
  'color': 'color colour hexcolor',
  'currency': 'currency currencycode',
  'language': 'language languagename',
  'languageCode': 'languagecode lang',
  'locale': 'locale',
  'sku': 'sku',
  'barcode': 'barcode ean upc gtin',
  'url':
      'url uri link href website homepage site permalink webpage redirecturl',
  'domain': 'domain hostname host subdomain',
  'ip': 'ip ipaddress',
  'userAgent': 'useragent',
  'path': 'path filepath resourcepath directory folder',
  'fileName': 'filename file attachment',
  'mimeType': 'mimetype contenttype mediatype',
  'uuid': 'uuid guid',
  'hex': 'hash sha checksum digest oid commit fingerprint',
  'token':
      'token secret password apikey accesstoken refreshtoken jwt otp pin '
      'passcode',
  'version': 'version',
  'card': 'cardnumber iban accountnumber creditcard',
  'created':
      'createdat created creationdate createddate datecreated joinedat '
      'joindate registeredat signedupat since',
  'updated':
      'updatedat updated modifiedat lastmodified modified updateddate '
      'dateupdated editedat',
  'past':
      'at date on timestamp datetime publishedat postedat sentat lastseen '
      'releasedate releasedat completedat',
  'future':
      'expiresat expires expiration expirationdate expirydate expiry duedate '
      'dueat deadline scheduledat scheduledfor until validuntil nextrunat',
  'start':
      'startsat startat startdate starttime startedat begin begins start '
      'checkin from validfrom',
  'end': 'endsat endat enddate endtime endedat end ends checkout finish',
  'time': 'time',
  'price':
      'price amount total cost balance fee subtotal tax discount salary '
      'minimum maximum min max weight height width',
  'age': 'age',
  'year': 'year',
  'quantity': 'quantity qty',
  'rating': 'rating score',
  'small': 'level priority',
  'integer': 'number',
});

/// Number kinds by the last one or two words of a field name.
final Map<String, String> _numberKinds = _index(const {
  'index': 'id position order rank sequence index serial databaseid number no',
  'age': 'age',
  'year': 'year',
  'month': 'month',
  'day': 'day',
  'hour': 'hour',
  'count':
      'count total comments replies posts members reviews answers items '
      'messages sold unread votes',
  'bigCount':
      'likes views followers following stars downloads plays shares '
      'subscribers visits viewcount likecount followercount population',
  'quantity': 'quantity qty stock guests seats bedrooms bathrooms rooms',
  'rating': 'rating score stars5 averagerating',
  'share': 'ratio rate fraction probability confidence',
  'percent': 'percent percentage progress discount completion',
  'price':
      'price amount cost balance fee subtotal tax salary budget revenue '
      'totalprice totalamount totalcost unitprice',
  'pixels': 'width height',
  'seconds': 'duration seconds length runtime elapsed readingtime',
  'bytes': 'size bytes filesize',
  'small': 'level priority retries attempts version',
  'latitude': 'latitude lat',
  'longitude': 'longitude lng lon long',
  'created':
      'createdat created timestamp at date since joinedat registeredat '
      'publishedat',
  'updated': 'updatedat updated modifiedat lastseen',
  'future': 'expiresat expires expiry duedate deadline until',
  'start': 'startsat startat startdate starttime startedat',
  'end': 'endsat endat enddate endtime endedat',
});

/// Custom scalars whose meaning is clear from their name.
final Map<String, String> _scalarKinds = _index(const {
  'dateTime':
      'datetime timestamp timestamptz instant datetimeoffset datetimeutc '
      'moment offsetdatetime zoneddatetime localdatetime naivedatetime '
      'utcdatetime awsdatetime datetimeiso',
  'date': 'date localdate naivedate calendardate awsdate isodate',
  'time': 'time localtime naivetime offsettime awstime timeofday',
  'duration': 'duration interval period timespan isoduration',
  'url': 'url uri awsurl httpurl weburl',
  'email': 'email emailaddress awsemail',
  'phone': 'phone phonenumber awsphone',
  'uuid': 'uuid guid',
  'html': 'html htmlstring',
  'paragraph': 'markdown richtext',
  'base64': 'base64 base64string bytes binary blob',
  'color': 'color colour hexcolor hexcolorcode',
  'currency': 'currency currencycode',
  'countryCode': 'countrycode',
  'languageCode': 'languagecode',
  'locale': 'locale',
  'timezone': 'timezone',
  'ip': 'ip ipaddress ipv4 awsipaddress',
  'latitude': 'latitude',
  'longitude': 'longitude',
  'hex': 'objectid sha hexadecimal oid',
  'postcode': 'postalcode zipcode',
  'slug': 'slug',
});

const _integers =
    'bigint long int64 int32 int16 uint uint64 uint32 unsignedint '
    'positiveint nonnegativeint unsignedinteger positiveinteger '
    'nonnegativeinteger short byte biginteger safeint';
const _decimals =
    'decimal bigdecimal money float64 double numeric positivefloat '
    'nonnegativefloat number';
const _objects = 'json jsonobject awsjson map object jsonstring jsonb';

const _imageWords = {
  'avatar', 'photo', 'picture', 'image', 'img', 'thumbnail', 'thumb', //
  'logo', 'icon', 'banner', 'cover', 'poster', 'screenshot', 'wallpaper',
  'background', 'artwork', 'sprite', 'backdrop', 'portrait',
};
const _linkWords = {'url', 'uri', 'src', 'link', 'href', 'path', 'source'};

const _personWords = {
  'user', 'person', 'author', 'customer', 'member', 'employee', 'contact', //
  'owner', 'viewer', 'profile', 'patient', 'doctor', 'actor', 'artist',
  'student', 'teacher', 'driver', 'player', 'admin', 'account', 'guest',
  'client', 'candidate', 'creator', 'speaker', 'staff', 'nurse', 'reviewer',
  'sender', 'recipient', 'director', 'human', 'friend', 'follower', 'people',
  'seller', 'buyer', 'assignee', 'participant', 'attendee', 'writer',
};
const _companyWords = {
  'company', 'organization', 'organisation', 'brand', 'vendor', 'employer', //
  'merchant', 'publisher', 'manufacturer', 'supplier', 'business', 'shop',
  'store', 'agency', 'partner', 'clinic', 'hospital', 'restaurant', 'hotel',
  'school', 'university', 'bank',
};
const _productWords = {'product', 'item', 'variant', 'goods', 'listing'};
const _categoryWords = {'category', 'tag', 'genre', 'topic', 'subject'};

final _wordPattern = RegExp('[A-Z]+(?![a-z])|[A-Z]?[a-z]+|[0-9]+');

/// `avatarUrl` and `avatar_url` become `avatar` and `url`.
List<String> splitName(String name) => [
  for (final match in _wordPattern.allMatches(name)) match[0]!.toLowerCase(),
];

String? _lookUp(Map<String, String> table, List<String> words) {
  if (words.isEmpty) return null;
  for (final take in [3, 2, 1]) {
    if (words.length < take) continue;
    final kind = table[words.sublist(words.length - take).join()];
    if (kind != null) return kind;
  }
  // "emails" in a list of strings.
  final last = words.last;
  return last.endsWith('s') && last.length > 3
      ? table[last.substring(0, last.length - 1)]
      : null;
}

bool _isImage(List<String> words) =>
    words.isNotEmpty &&
    (_imageWords.contains(words.last) ||
        _linkWords.contains(words.last) && words.any(_imageWords.contains));

/// Whether objects of the type [name] are people.
bool isPersonName(String name) =>
    _personWords.contains(splitName(name).lastOrNull);

String? _kindOfName(List<String> words) {
  final last = words.lastOrNull;
  if (last == null) return null;
  if (_personWords.contains(last)) return 'fullName';
  if (_companyWords.contains(last)) return 'company';
  if (_productWords.contains(last)) return 'product';
  if (_categoryWords.contains(last)) return 'category';
  return switch (last) {
    'city' || 'town' => 'city',
    'country' => 'country',
    'state' || 'region' || 'province' => 'region',
    'language' => 'language',
    'currency' => 'currency',
    'role' || 'permission' => 'role',
    'department' => 'department',
    'file' || 'attachment' || 'document' => 'fileName',
    _ => null,
  };
}

/// The kind of text a field holds.
String textKind(String fieldName, String typeName) {
  final words = splitName(fieldName);
  final typeWords = splitName(typeName);
  if (_isImage(words)) return 'image';
  if (words.isNotEmpty && words.last == 'name') {
    final before = words.sublist(0, words.length - 1);
    return _lookUp(_textKinds, words) ??
        _kindOfName(before.isEmpty ? typeWords : before) ??
        _lookUp(_textKinds, before) ??
        'title';
  }
  if (words.length == 1 && words.single == 'state') {
    return typeWords.contains('address') ? 'region' : 'status';
  }
  return _lookUp(_textKinds, words) ?? 'phrase';
}

/// The kind of number a field holds, or null when the name does not say.
String? numberKind(String fieldName) => _lookUp(
  _numberKinds,
  splitName(fieldName),
);

/// A value for one of the built-in scalars.
Object builtInSample(String scalar, String fieldName, Sample s) {
  switch (scalar) {
    case 'Boolean':
      return s.draw.chance(_shareOfTrue(fieldName));
    case 'Int':
      final value = kinds[numberKind(fieldName) ?? 'integer']!(s);
      return switch (value) {
        final DateTime t => t.millisecondsSinceEpoch ~/ 1000,
        final num n => n.round(),
        _ => 1,
      };
    case 'Float':
      final value = kinds[numberKind(fieldName) ?? 'decimal']!(s);
      return switch (value) {
        final DateTime t => t.millisecondsSinceEpoch / 1000,
        final num n => n.toDouble(),
        _ => 1.0,
      };
    default:
      return asText(kinds[textKind(fieldName, s.typeName)]!(s), fieldName);
  }
}

/// Text for [value]. A moment becomes a date when [fieldName] asks for one.
String asText(Object value, [String fieldName = '']) => switch (value) {
  DateTime()
      when splitName(fieldName).any(
        const {'date', 'birthday', 'dob', 'day'}.contains,
      ) =>
    printDate(value),
  DateTime() => printDateTime(value),
  final double d => d.toStringAsFixed(d == d.roundToDouble() ? 1 : 2),
  _ => '$value',
};

/// A value for a custom scalar with a name that explains itself, or null.
Object? customSample(String scalar, String fieldName, Sample s) {
  final words = splitName(scalar);
  final name = words.join();
  if (_integers.split(' ').contains(name)) {
    final value = builtInSample('Int', fieldName, s);
    return name.startsWith('bigint') ? '$value' : value;
  }
  if (_decimals.split(' ').contains(name)) {
    return _price(fieldName, s).toStringAsFixed(2);
  }
  if (_objects.split(' ').contains(name)) {
    return {'example': s.words, 'number': s.index};
  }
  var kind = _scalarKinds[name];
  if (kind == null) {
    for (var take = words.length - 1; take > 0 && kind == null; take--) {
      kind = _scalarKinds[words.sublist(words.length - take).join()];
    }
  }
  if (kind == null) return null;
  // The field name may say more: "expiresAt: DateTime", "avatar: URL".
  final byField = textKind(fieldName, s.typeName);
  if (kind == 'url' && byField == 'image') return kinds['image']!(s);
  final value = kinds[byField]!(s);
  if (value is DateTime) {
    return switch (kind) {
      'dateTime' => printDateTime(value),
      'date' => printDate(value),
      'time' => printTime(value),
      _ => kinds[kind]!(s),
    };
  }
  return kinds[kind]!(s);
}

double _price(String fieldName, Sample s) {
  final value = kinds[numberKind(fieldName) ?? 'price']!(s);
  return value is num ? value.toDouble() : 1;
}

const _rarelyTrue = {
  'deleted', 'archived', 'blocked', 'banned', 'disabled', 'suspended', //
  'hidden', 'locked', 'private', 'expired', 'canceled', 'cancelled', 'error',
  'failed', 'spam', 'deprecated', 'draft', 'muted', 'fork', 'mirror',
  'template', 'inactive',
};
const _usuallyTrue = {
  'active', 'enabled', 'verified', 'public', 'available', 'visible', //
  'success', 'ok', 'valid', 'online', 'published',
};

double _shareOfTrue(String fieldName) {
  final words = splitName(fieldName);
  if (words.any(_rarelyTrue.contains)) return 0.1;
  if (words.any(_usuallyTrue.contains)) return 0.9;
  return 0.5;
}

/// Field names that are normally empty, such as `deletedAt`.
bool isUsuallyNull(String fieldName) {
  final words = splitName(fieldName);
  if (words.isEmpty) return false;
  return words.any(
        const {
          'error', 'errors', 'failure', 'deleted', 'archived', 'banned', //
          'canceled', 'cancelled', 'suspended', 'blocked',
        }.contains,
      ) &&
      !const {'count', 'total', 'is', 'has'}.any(words.contains);
}
