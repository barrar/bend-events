String canonicalVenue(String value) {
  final key = value
      .toLowerCase()
      .replaceAll('&', ' and ')
      .replaceAll(RegExp(r"['’]"), '')
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim();
  return _venueAliases[key] ?? value;
}

const _venueAliases = {
  'volcanic theater pub': 'Volcanic Theatre Pub',
  'volcanic theatre pub': 'Volcanic Theatre Pub',
  'volcanic theatre': 'Volcanic Theatre Pub',
  'volcanic theater': 'Volcanic Theatre Pub',
  'the domino room': 'Domino Room',
  'domino room': 'Domino Room',
  'midtown ballroom': 'Midtown Ballroom',
  'midtown ballroom and domino room': 'Midtown Ballroom',
  'midtown ballroom domino room': 'Midtown Ballroom',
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
  'bend teal': 'TEAL Tea + Art Lounge',
  'bend tea and art lounge': 'TEAL Tea + Art Lounge',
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
