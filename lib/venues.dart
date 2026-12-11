const midtownComplexVenue = 'Midtown Ballroom, Domino Room & Annex';

String _venueKey(String value) => value
    .toLowerCase()
    .replaceAll('&', ' and ')
    .replaceAll(RegExp(r"['’]"), '')
    .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
    .trim();

final _dominoAddress = RegExp(
  r'^51 (?:nw|northwest) greenwood (?:av|ave|avenue)(?: bend(?: or| oregon)?(?: \d{5}(?: \d{4})?)?(?: usa| united states)?)?$',
);

String canonicalVenue(String value) {
  final key = _venueKey(value);
  return _venueAliases[key] ??
      (_dominoAddress.hasMatch(key) ? 'Domino Room' : value.trim());
}

String venueIdentity(String value) => _venueKey(canonicalVenue(value));

final _streetLabel = RegExp(
  r'^\d+(?:[a-z])?(?: \d+\/\d+)? (?:[^ ]+ )*?(?:ave|av|avenue|blvd|boulevard|cir|circle|ct|court|dr|drive|hwy|highway|ln|lane|loop|parkway|pkwy|pl|place|rd|road|st|street|ter|terrace|trail|trl|way)\b',
);
final _numberedDirection = RegExp(
  r'^\d+ (?:n|ne|e|se|s|sw|w|nw|north|northeast|east|southeast|south|southwest|west|northwest) \S',
);
final _unnamedLocation = RegExp(
  r'^(?:\d+(?: bend.*)?$|p ?o box |(?:at the )?(?:corner|intersection) of )',
);

bool isAddressVenueLabel(String value) {
  final key = _venueKey(value);
  return _streetLabel.hasMatch(key) ||
      _numberedDirection.hasMatch(key) ||
      _unnamedLocation.hasMatch(key);
}

String? listedVenue(String value, {String? address}) {
  final venue = canonicalVenue(value);
  final key = _venueKey(venue);
  if (_venuePlaceholders.contains(key) ||
      isAddressVenueLabel(venue) ||
      (address != null &&
          RegExp(r'^\d').hasMatch(key) &&
          key == _venueKey(address))) {
    return address != null && _dominoAddress.hasMatch(_venueKey(address))
        ? 'Domino Room'
        : null;
  }
  return venue;
}

enum VenueSize { small, medium, large }

bool meetsVenueMinimum(String venue, VenueSize? minimum) {
  if (minimum == null) return true;
  final size = estimatedVenueSize(venue);
  return size != null && size.index >= minimum.index;
}

VenueSize? estimatedVenueSize(String venue) {
  final name = listedVenue(venue);
  if (name == null) return null;
  final key = _venueKey(name);
  if (_venuesWithoutSize.contains(key)) return null;
  return _venueSizeEstimates[key] ?? VenueSize.small;
}

// Approximate room sizes. The filter uses the named room when a site has several.
const _venueSizeEstimates = {
  'midtown ballroom': VenueSize.large,
  'volcanic theatre pub': VenueSize.large,
  'hayden homes amphitheater': VenueSize.large,
  'tower theatre': VenueSize.large,
  'riverhouse convention center': VenueSize.large,
  'summit high school auditorium': VenueSize.large,
  'caldera high school auditorium': VenueSize.large,
  'mountain view high school': VenueSize.large,
  'domino room': VenueSize.medium,
  'silver moon brewing': VenueSize.medium,
  'worthy brewing': VenueSize.medium,
  'the commonwealth pub': VenueSize.medium,
  'the capitol': VenueSize.medium,
  'the pavilion': VenueSize.medium,
  'open space event studios': VenueSize.medium,
  'hanai': VenueSize.medium,
  'on tap': VenueSize.medium,
  'goodlife brewing': VenueSize.medium,
  'bevel craft brewing': VenueSize.medium,
  'crux fermentation project': VenueSize.medium,
  'bend brewing co': VenueSize.medium,
  'mcmenamins old st francis school': VenueSize.medium,
  'mcmenamins father lukes room': VenueSize.medium,
  'cascades theatrical company': VenueSize.medium,
  'larkspur community center': VenueSize.medium,
  'athletic club of bend': VenueSize.medium,
  'high desert museum': VenueSize.medium,
  'drake park': VenueSize.medium,
  'riverbend park': VenueSize.medium,
  'pine nursery park': VenueSize.medium,
};

const _venuePlaceholders = {
  '',
  'bend',
  'bend oregon',
  'restaurants across bend',
  'tba',
  'tbd',
  'venue tba',
  'venue tbd',
  'location tba',
  'location tbd',
  'venue unknown',
  'unknown',
  'rsvp for address',
  'private home',
  'private residence',
  'private residence in bend',
  'private studio',
  'to be announced',
};

const _venuesWithoutSize = {
  'downtown bend',
  'old mill district',
  'online',
  'virtual',
  'midtown ballroom domino room and annex',
};

const _venueAliases = {
  'acadamie de ballet classique': 'Academie de Ballet Classique',
  'academia de ballet classique': 'Academie de Ballet Classique',
  'academie de ballet classique': 'Academie de Ballet Classique',
  'austin kitchen': 'Austin Kitchen Wine Bar & Mercantile',
  'austin kitchen wine bar and mercantile':
      'Austin Kitchen Wine Bar & Mercantile',
  'base camp': 'Base Camp Bend',
  'base camp bend': 'Base Camp Bend',
  'base camp tavern': 'Base Camp Bend',
  'base camp tavern vintage social': 'Base Camp Bend',
  'bend endurance acaddmy': 'Bend Endurance Academy',
  'bend endurance academy': 'Bend Endurance Academy',
  'bevel beer': 'Bevel Craft Brewing',
  'bevel craft brewing': 'Bevel Craft Brewing',
  'camp clay': 'Camp Clay Bend',
  'camp clay bend': 'Camp Clay Bend',
  'david kreitzer fine art gallery and studio':
      'David Kreitzer Fine Art Gallery and Studio',
  'kreitzer art gallery and studio':
      'David Kreitzer Fine Art Gallery and Studio',
  'discovery corner': 'Discovery Corner Plaza',
  'discovery corner plaza': 'Discovery Corner Plaza',
  'dogwood at the pine shed': 'Dogwood at the Pine Shed',
  'goodlife brewing': 'GoodLife Brewing',
  'old iron works': 'The Old Iron Works',
  'the old iron works': 'The Old Iron Works',
  'open arts center': 'The Open Arts Center',
  'the open arts center': 'The Open Arts Center',
  'playful paws cat caf': 'Playful Paws Cat Café',
  'playful paws cat cafe': 'Playful Paws Cat Café',
  'riverhouse convention center': 'Riverhouse Convention Center',
  'riverhouse on the deschutes convention center':
      'Riverhouse Convention Center',
  'riverhouse on the deschutes covention center':
      'Riverhouse Convention Center',
  'unity community of bend': 'Unity Spiritual Community of Central Oregon',
  'unity spiritual community of central oregon':
      'Unity Spiritual Community of Central Oregon',
  'upp liquids': 'UPP Liquids',
  'upp liquids pub and fermentations of immersion brewing': 'UPP Liquids',
  'waypoint by bend brewing co': 'Waypoint by Bend Brewing Co.',
  'eastside worthy brewing': 'Worthy Brewing',
  'worthy brewing main pub and brewery': 'Worthy Brewing',
  'worthy brewing': 'Worthy Brewing',
  'volcanic theater pub': 'Volcanic Theatre Pub',
  'volcanic theatre pub': 'Volcanic Theatre Pub',
  'volcanic theatre': 'Volcanic Theatre Pub',
  'volcanic theater': 'Volcanic Theatre Pub',
  'the domino room': 'Domino Room',
  'domino room': 'Domino Room',
  'midtown ballroom': 'Midtown Ballroom',
  'midtown ballroom and domino room': midtownComplexVenue,
  'midtown ballroom domino room': midtownComplexVenue,
  'midtown ballroom domino room annex': midtownComplexVenue,
  'midtown ballroom domino room and annex': midtownComplexVenue,
  'midtown ballroom and domino room and annex': midtownComplexVenue,
  'silver moon brewing company': 'Silver Moon Brewing',
  'silver moon brewery': 'Silver Moon Brewing',
  'silver moon brewing': 'Silver Moon Brewing',
  'the commonwealth pub': 'The Commonwealth Pub',
  'commonwealth pub': 'The Commonwealth Pub',
  'commons cafe and taproom': 'The Commons Café & Taproom',
  'commons caf and taproom': 'The Commons Café & Taproom',
  'the commons cafe and taproom': 'The Commons Café & Taproom',
  'the commons caf and taproom': 'The Commons Café & Taproom',
  'cellar porter brewing': 'The Cellar',
  'the cellar porter brewing': 'The Cellar',
  'oxford hotel bend': 'The Oxford Hotel',
  'the oxford hotel bend': 'The Oxford Hotel',
  'oxford hotel': 'The Oxford Hotel',
  'the oxford hotel': 'The Oxford Hotel',
  'craft kitchen and brewery': 'Craft Kitchen & Brewery',
  'craft kitchen brewery': 'Craft Kitchen & Brewery',
  'hayden homes amphitheater': 'Hayden Homes Amphitheater',
  'hayden homes amphitheatre': 'Hayden Homes Amphitheater',
  'tower theater': 'Tower Theatre',
  'tower theatre': 'Tower Theatre',
  'the tower theatre': 'Tower Theatre',
  'teal tea art lounge': 'TEAL Tea + Art Lounge',
  'teal tea and art lounge': 'TEAL Tea + Art Lounge',
  'tea and art lounge': 'TEAL Tea + Art Lounge',
  'teal bend or': 'TEAL Tea + Art Lounge',
  'portello lounge': 'Portello Lounge',
  'portello wine and spirits': 'Portello Lounge',
  'portello winecafe': 'Portello Lounge',
  'portello wine cafe': 'Portello Lounge',
  'bend teal': 'TEAL Tea + Art Lounge',
  'bend tea and art lounge': 'TEAL Tea + Art Lounge',
  'backporch coffee roasters greenwood':
      'Backporch Coffee Roasters – Greenwood',
  'backporch coffee roasters greenwood ave':
      'Backporch Coffee Roasters – Greenwood',
  'central library': 'Central Library',
  'bend central library': 'Central Library',
  'new bend central library': 'Central Library',
  'rivers place taphouse': "River's Place",
  'rivers place': "River's Place",
  'pine and prism': 'Pine & Prism Wellness Collective',
  'pine and prism wellness collective': 'Pine & Prism Wellness Collective',
  'hanai': 'Hanai',
  'hanai center': 'Hanai',
  'hanai foundation': 'Hanai',
  'breedlove facility': 'Breedlove Guitars',
  'breedlove guitars': 'Breedlove Guitars',
  'embark': 'Embark Coworking',
  'embark coworking': 'Embark Coworking',
  'mountain view high school auditorium': 'Mountain View High School',
  'freakn art': "FREAK'N ART",
  'bangers and brews westside': 'Bangers & Brews Westside',
  'bangers and brews westside bend oregon': 'Bangers & Brews Westside',
  'free spirit': 'Free Spirit Yoga + Ninja + Play',
  'free spirit yoga ninja play': 'Free Spirit Yoga + Ninja + Play',
  'mcmenamins old st francis school': 'McMenamins Old St. Francis School',
  'veterinary referral center of central oregon emergency and speciality':
      'Veterinary Referral Center of Central Oregon',
  'veterinary referral center of central oregon emergency and specialty':
      'Veterinary Referral Center of Central Oregon',
};
