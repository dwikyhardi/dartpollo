/// Word lists for the generated data. All of them are invented combinations
/// of common words, so no value describes a real person or company.
library;

List<String> _list(String words) => words.split(' ');

final List<String> firstNames = _list(
  'Ada Amir Ana Arjun Aya Bayu Bruno Carla Chen Citra Dana Dewi Diego Elena '
  'Emeka Farah Felix Grace Hana Hugo Ines Isla Jonas Kofi Lars Leila Lucia '
  'Malik Maya Mei Nadia Noah Omar Priya Rafael Rosa Sami Sofia Tomas Yuki',
);

final List<String> lastNames = _list(
  'Adeyemi Andersen Bauer Castillo Dubois Eriksen Fischer Garcia Haddad '
  'Hartono Ibrahim Ivanova Jensen Kaur Kimura Kowalski Larsen Lopez Mbeki '
  'Moreau Nakamura Novak Okafor Oliveira Patel Pereira Quinn Rahman Rossi '
  'Santoso Schmidt Silva Tanaka Torres Usman Varga Weber Wijaya Yilmaz Zhang',
);

final List<String> adjectives = _list(
  'Amber Bright Calm Clever Coastal Copper Crisp Daily Early Electric Fresh '
  'Gentle Golden Grand Hidden Honest Ivory Jade Kind Little Lively Lunar '
  'Maple Modern Northern Open Quiet Rapid Round Silver Simple Solar Steady '
  'Sunny Swift Urban Velvet Warm Wild Wooden',
);

final List<String> nouns = _list(
  'Anchor Atlas Bridge Canvas Cedar Compass Corner Field Forest Garden '
  'Harbor Horizon Island Journal Kitchen Lantern Library Market Meadow '
  'Mountain Notebook Ocean Orchard Paper Pebble Pocket Reef River Signal '
  'Station Stone Studio Summit Table Thread Tower Trail Valley Window Workshop',
);

final List<String> products = _list(
  'Backpack Bottle Chair Desk Headphones Hoodie Jacket Keyboard Kettle Lamp '
  'Mug Notebook Pillow Scarf Sneakers Speaker Tent Umbrella Wallet Watch',
);

final List<String> categories = _list(
  'Books Business Design Education Electronics Fashion Food Games Garden '
  'Health Home Music Nature Photography Science Sports Technology Toys '
  'Travel Wellness',
);

final List<String> jobTitles = [
  'Account Manager', 'Art Director', 'Data Analyst', 'Designer', //
  'Engineer', 'Head of Support', 'Nurse', 'Office Manager', 'Photographer',
  'Product Manager', 'Project Lead', 'Researcher', 'Sales Lead', 'Teacher',
  'Technical Writer',
];

final List<String> departments = [
  'Customer Support', 'Design', 'Engineering', 'Finance', 'Legal', //
  'Marketing', 'Operations', 'People', 'Research', 'Sales',
];

final List<String> roles = _list('admin editor member owner viewer');

final List<String> statuses = _list(
  'active pending completed paused scheduled',
);

final List<String> companySuffixes = _list(
  'Labs Group Studio Works Partners Supply Foods Systems',
);

final List<String> streets = [
  'Cedar Lane', 'Garden Road', 'Harbor Street', 'Hill Street', //
  'Lake Avenue', 'Market Street', 'Mill Road', 'Orchard Way', 'Park Avenue',
  'River Road', 'Station Road', 'Sunset Drive',
];

/// City, region, country, country code, time zone, latitude and longitude.
typedef Place = ({
  String city,
  String region,
  String country,
  String code,
  String zone,
  double latitude,
  double longitude,
});

const List<Place> places = [
  (
    city: 'Jakarta',
    region: 'DKI Jakarta',
    country: 'Indonesia',
    code: 'ID',
    zone: 'Asia/Jakarta',
    latitude: -6.2,
    longitude: 106.82,
  ),
  (
    city: 'Lisbon',
    region: 'Lisbon',
    country: 'Portugal',
    code: 'PT',
    zone: 'Europe/Lisbon',
    latitude: 38.72,
    longitude: -9.14,
  ),
  (
    city: 'Nairobi',
    region: 'Nairobi County',
    country: 'Kenya',
    code: 'KE',
    zone: 'Africa/Nairobi',
    latitude: -1.29,
    longitude: 36.82,
  ),
  (
    city: 'Osaka',
    region: 'Osaka Prefecture',
    country: 'Japan',
    code: 'JP',
    zone: 'Asia/Tokyo',
    latitude: 34.69,
    longitude: 135.5,
  ),
  (
    city: 'Toronto',
    region: 'Ontario',
    country: 'Canada',
    code: 'CA',
    zone: 'America/Toronto',
    latitude: 43.65,
    longitude: -79.38,
  ),
  (
    city: 'Curitiba',
    region: 'Paraná',
    country: 'Brazil',
    code: 'BR',
    zone: 'America/Sao_Paulo',
    latitude: -25.43,
    longitude: -49.27,
  ),
  (
    city: 'Leeds',
    region: 'West Yorkshire',
    country: 'United Kingdom',
    code: 'GB',
    zone: 'Europe/London',
    latitude: 53.8,
    longitude: -1.55,
  ),
  (
    city: 'Bergen',
    region: 'Vestland',
    country: 'Norway',
    code: 'NO',
    zone: 'Europe/Oslo',
    latitude: 60.39,
    longitude: 5.32,
  ),
  (
    city: 'Portland',
    region: 'Oregon',
    country: 'United States',
    code: 'US',
    zone: 'America/Los_Angeles',
    latitude: 45.52,
    longitude: -122.68,
  ),
  (
    city: 'Pune',
    region: 'Maharashtra',
    country: 'India',
    code: 'IN',
    zone: 'Asia/Kolkata',
    latitude: 18.52,
    longitude: 73.86,
  ),
];

const List<String> sentences = [
  'A short walk before breakfast makes the rest of the day easier.',
  'Everything arrived on time and worked as described.',
  'Here is what changed this week and what comes next.',
  'It took three tries, but the result was worth the wait.',
  'Keep it simple, and write down what you learn.',
  'Made by a small team that cares about the details.',
  'Please check the list and tell us if something is missing.',
  'Small improvements add up when you repeat them every day.',
  'Thanks for the quick answer, that solved the problem.',
  'The second version is lighter and easier to carry.',
  'This guide explains the first steps in a few minutes.',
  'We moved the meeting to Thursday so that everyone can join.',
  'You can start with the basics and add more later.',
  'The view from the top is best in the early morning.',
  'Two colors are available now, and more will follow.',
  'It fits in a small bag and charges in under an hour.',
];
