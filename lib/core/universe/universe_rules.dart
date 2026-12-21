/// Built-in franchise rules, genres and chronology tables used by the
/// Universe Map. Ported from the original custom page so existing libraries
/// map to the same galaxies without any server-side metadata.
library;

import 'dart:math' as math;

import 'universe_models.dart';

const String kArcSeparator = ' | ';

const Set<String> _stopWords = {
  'the',
  'collection',
  'saga',
  'franchise',
  'series',
  'film',
  'films',
  'trilogy',
};

const Map<String, String> _diacritics = {
  'à': 'a',
  'á': 'a',
  'â': 'a',
  'ã': 'a',
  'ä': 'a',
  'å': 'a',
  'ā': 'a',
  'ă': 'a',
  'ą': 'a',
  'ç': 'c',
  'ć': 'c',
  'č': 'c',
  'ď': 'd',
  'è': 'e',
  'é': 'e',
  'ê': 'e',
  'ë': 'e',
  'ē': 'e',
  'ė': 'e',
  'ę': 'e',
  'ě': 'e',
  'ğ': 'g',
  'ì': 'i',
  'í': 'i',
  'î': 'i',
  'ï': 'i',
  'ī': 'i',
  'į': 'i',
  'ł': 'l',
  'ñ': 'n',
  'ń': 'n',
  'ň': 'n',
  'ò': 'o',
  'ó': 'o',
  'ô': 'o',
  'õ': 'o',
  'ö': 'o',
  'ø': 'o',
  'ō': 'o',
  'ő': 'o',
  'ř': 'r',
  'ś': 's',
  'š': 's',
  'ş': 's',
  'ť': 't',
  'ù': 'u',
  'ú': 'u',
  'û': 'u',
  'ü': 'u',
  'ū': 'u',
  'ů': 'u',
  'ű': 'u',
  'ý': 'y',
  'ÿ': 'y',
  'ž': 'z',
  'ź': 'z',
  'ż': 'z',
  'ß': 'ss',
  'æ': 'ae',
  'œ': 'oe',
  'þ': 'th',
  'ð': 'd',
  '²': '2',
  '³': '3',
  '¹': '1',
};

String norm(String? raw) {
  final lower = (raw ?? '').toLowerCase();
  final b = StringBuffer();
  for (final rune in lower.runes) {
    final ch = String.fromCharCode(rune);
    b.write(_diacritics[ch] ?? ch);
  }
  var v = b.toString().replaceAll('&', ' and ');
  v = v.replaceAll(RegExp("['\u2019]"), '');
  v = v.replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
  return v;
}

List<String> toks(String raw) {
  final v = raw
      .toLowerCase()
      .replaceAll('&', ' and ')
      .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ');
  return v
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty && !_stopWords.contains(w))
      .toList();
}

String cleanName(String raw) => raw
    .replaceAll(
        RegExp(r'\s*(collection|saga|franchise|film series)\s*$',
            caseSensitive: false),
        '')
    .trim();

int yearOf(UniverseItem item) => item.releaseYear;

int _dateKey(UniverseItem i) =>
    i.premiereDate?.millisecondsSinceEpoch ?? (i.year ?? 0) * 31500000000;

int byDate(UniverseItem a, UniverseItem b) =>
    _dateKey(a).compareTo(_dateKey(b));

int hashOf(String s) {
  var h = 7;
  for (final c in s.codeUnits) {
    h = (h * 31 + c) & 0xFFFFFFFF;
  }
  return h;
}

String arcName(String full, String universe) {
  var a = cleanName(full);
  if (a.toLowerCase().startsWith(universe.toLowerCase())) {
    a = a.substring(universe.length);
  }
  a = a.replaceAll(RegExp(r'[()]'), ' ').replaceAll(RegExp(r'^[\s:\-\u2013]+'), '');
  return a.trim().isEmpty ? 'Original' : a.trim();
}

final RegExp _apart = RegExp(
  r'alien nation|aliens in the attic|cowboys and aliens|monsters vs aliens|ancient aliens|alien abduction|alien autopsy|prey for the|saw mill|rocky mountain|fast times|scream queens',
  caseSensitive: false,
);

bool isApart(String joined) => _apart.hasMatch(joined);

bool related(List<String> a, List<String> b) {
  if (_apart.hasMatch(a.join(' ')) || _apart.hasMatch(b.join(' '))) {
    return false;
  }
  var i = 0;
  while (i < a.length && i < b.length && a[i] == b[i]) {
    i++;
  }
  return i >= 2 || (i > 0 && i == math.min(a.length, b.length));
}

// ---------------------------------------------------------------------------
// Franchise rules
// ---------------------------------------------------------------------------

class SharedRule {
  final String name;
  final RegExp? re;
  final RegExp? not;
  final List<String> studios;
  final int? from;
  final bool Function(String normalizedName, UniverseItem item)? item;

  const SharedRule(
    this.name, {
    this.re,
    this.not,
    this.studios = const [],
    this.from,
    this.item,
  });
}

RegExp _rx(String pattern) => RegExp(pattern, caseSensitive: false);

final List<SharedRule> sharedRules = [
  SharedRule(
    'Marvel Universe',
    not: _rx(r'logan lucky|marvelous|hulk hogan|blades? of|blade runner'),
    studios: const ['Marvel Studios'],
    re: _rx(
        r'iron man|incredible hulk|\bthor\b|captain america|avengers|guardians of the galaxy|ant-?man|black panther|doctor strange|captain marvel|the marvels|shang-chi|eternals|black widow|\bmcu\b|marvel|spider-?man|spider-verse|venom|morbius|kraven|madame web|x-men|wolverine|deadpool|new mutants|fantastic four|\bblade\b(?! runner)|punisher|daredevil|ghost rider|spider-?noir|\bhulk\b|\blogan\b|infinity saga'),
  ),
  SharedRule(
    'DC Universe',
    not: _rx(r'jokers? wild|flash gordon'),
    re: _rx(
        r'man of steel|batman|superman|dark knight|justice league|wonder woman|aquaman|shazam|suicide squad|black adam|blue beetle|static shock|clayface|supergirl|creature commandos|\bdceu\b|\bjoker\b|green lantern|the flash|birds of prey|peacemaker'),
  ),
  SharedRule(
    'Star Wars',
    re: _rx(
        r'star wars|clone wars|mandalorian|rogue one|solo: a|\bandor\b|ahsoka|boba fett|obi-wan|bad batch|skeleton crew'),
  ),
  SharedRule(
    'Star Trek',
    re: _rx(r'star trek|strange new worlds|lower decks|picard'),
  ),
  SharedRule(
    'Alien & Predator Universe',
    re: _rx(
        r'^(the )?(alien|aliens|predator|predators|prometheus|prey|avp)\b|^alien[: ]|alien vs\.? predator|aliens vs\.? predator|alien earth|alien: ?romulus'),
    not: _rx(
        r'alien nation|in the attic|cowboys|monsters vs|ancient aliens|abduction|autopsy|invasion|alienoid|attic'),
    item: (n, i) {
      final direct = RegExp(
              r'^(alien|aliens|alien ?3|alien resurrection|alien earth|alien romulus|alien covenant|prometheus|alien vs predator|aliens vs predator requiem|avp alien vs predator|avp requiem|predators?|predator 2|the predator|predator (killer of killers|badlands))$')
          .hasMatch(n);
      return direct || (n == 'prey' && yearOf(i) == 2022);
    },
  ),
  SharedRule(
    'Jurassic Universe',
    re: _rx(r'jurassic'),
    not: _rx(
        r'jurassic (shark|city|hunters?|dead|predator|attack|thunder|punk|galaxy|party)'),
  ),
  SharedRule(
    'Monsterverse',
    re: _rx(r'godzilla|\bkong\b|monsterverse'),
    not: _rx(
        r'king kong|hong kong|minus one|shin godzilla|heisei|showa|millennium|toho|ultraman|1954'),
    from: 2014,
  ),
  SharedRule(
    'The Conjuring Universe',
    re: _rx(r'conjuring|annabelle|\bthe nun\b'),
    not: _rx(r"nun'?s story|the nuns\b"),
  ),
  SharedRule(
    'View Askewniverse',
    re: _rx(r'^clerks|jay and silent bob|mallrats|chasing amy|jersey girl'),
    item: (n, i) => RegExp(
            r'^(clerks( ii| iii)?|mallrats|chasing amy|dogma|jersey girl|jay and silent bob( .*)?)$')
        .hasMatch(n),
  ),
  SharedRule(
    'Reacher',
    re: _rx(r'^(jack )?reacher'),
    item: (n, i) =>
        RegExp(r'^(jack )?reacher( never go back)?$').hasMatch(n),
  ),
  SharedRule(
    'John Wick',
    re: _rx(r'john wick'),
    item: (n, i) =>
        RegExp(r'^john wick|^the continental').hasMatch(n) ||
        (n == 'ballerina' && yearOf(i) >= 2025),
  ),
  SharedRule(
    'The Vampire Chronicles',
    re: _rx(r'vampire chronicles'),
    item: (n, i) =>
        RegExp(r'^(interview with the vampire|queen of the damned)$').hasMatch(n),
  ),
  SharedRule(
    'Gnomeo & Juliet',
    re: _rx(r'gnomeo'),
    item: (n, i) =>
        RegExp(r'^(gnomeo and juliet|sherlock gnomes)$').hasMatch(n),
  ),
  SharedRule(
    'Hannibal Lecter',
    re: _rx(r'hannibal lecter|silence of the lambs|^hannibal\b'),
    item: (n, i) => RegExp(
            r'^(manhunter|the silence of the lambs|hannibal|hannibal rising|red dragon)$')
        .hasMatch(n),
  ),
  SharedRule(
    'Wizarding World',
    re: _rx(r'harry potter|fantastic beasts|wizarding'),
  ),
  SharedRule(
    'Middle-earth',
    re: _rx(r'lord of the rings|hobbit|middle-earth|rings of power'),
  ),
];

bool hitName(SharedRule r, String name) =>
    (r.re?.hasMatch(name) ?? false) &&
    !(r.not?.hasMatch(name) ?? false);

bool hitItem(SharedRule r, UniverseItem item) {
  final n = norm(item.name);
  final y = yearOf(item);
  final not = r.not;
  if (not != null && (not.hasMatch(item.name) || not.hasMatch(n))) return false;
  if (r.from != null && y != 0 && y < r.from!) return false;
  final matcher = r.item;
  if (matcher != null) return matcher(n, item);
  return r.re?.hasMatch(item.name) ?? false;
}

// ---------------------------------------------------------------------------
// Genres / galaxy palettes
// ---------------------------------------------------------------------------

class UniverseTheme {
  final String id;
  final String label;
  final List<String> genres;
  final List<String> colors;
  const UniverseTheme(this.id, this.label, this.genres, this.colors);
}

final List<UniverseTheme> universeThemes = [
  const UniverseTheme('scifi', 'Sci-Fi Nebula', ['Science Fiction', 'Sci-Fi & Fantasy'],
      ['#0891b2', '#04202b', '#67e8f9']),
  const UniverseTheme('horror', 'Horror Wastes', ['Horror'],
      ['#be123c', '#1a0509', '#fda4af']),
  const UniverseTheme('anim', 'Animation Archipelago', ['Animation', 'Kids'],
      ['#f59e0b', '#2a1405', '#fde68a']),
  const UniverseTheme(
      'action',
      'Action Arena',
      ['Action', 'Adventure', 'War', 'Western', 'Action & Adventure', 'War & Politics'],
      ['#ea580c', '#1c0f05', '#fdba74']),
  const UniverseTheme('fantasy', 'Fantasy Realms', ['Fantasy'],
      ['#7c3aed', '#1b1040', '#c4b5fd']),
  const UniverseTheme('comedy', 'Comedy Cluster', ['Comedy', 'Family'],
      ['#eab308', '#241c03', '#fef08a']),
  const UniverseTheme(
      'crime', 'Crime Underworld', ['Crime', 'Thriller', 'Mystery'],
      ['#64748b', '#0b0f14', '#cbd5e1']),
  const UniverseTheme(
      'doc', 'Documentary Deep Space', ['Documentary', 'Reality', 'News', 'Talk'],
      ['#0d9488', '#031a18', '#5eead4']),
  const UniverseTheme(
      'drama', 'Drama Drift', ['Drama', 'Romance', 'History', 'Music'],
      ['#059669', '#04201a', '#6ee7b7']),
];

const Map<String, String> galaxyNames = {
  'Action Arena': 'The Valor Expanse',
  'Animation Archipelago': 'The Inkwell Cloud',
  'Comedy Cluster': 'The Laughing Cluster',
  'Horror Wastes': 'The Dread Nebula',
  'Drama Drift': 'The Heartland Reach',
  'Crime Underworld': 'The Noir Sector',
  'Fantasy Realms': 'The Enchanted Veil',
  'Sci-Fi Nebula': 'The Frontier Nebula',
  'Documentary Deep Space': 'The Observatory',
  'The Fast and the Furious': 'Fast & Furious',
  'Unbreakable Trilogy': 'Unbreakable',
  'South Park the Streaming Wars': 'South Park',
  'South Park: Post COVID': 'South Park',
  "National Lampoon's Van Wilder": 'Van Wilder',
};

const Map<String, List<String>> _voiceRaw = {
  'Action Arena': [
    'Lost Legends|Old-School Grit|Explosive Nineties|Millennium Mayhem|Adrenaline Years|New Vanguard',
    'Wild Cards|Serial Heroes|Cliffhanger Alley|Frontline Sagas|Manhunt Era|Survival Protocol',
  ],
  'Animation Archipelago': [
    'Curious Sketches|Painted Classics|Hand-Drawn Harbor|Pixel Dawn Isles|Wonder Lagoon|Neon Toybox',
    'Doodle Reef|Rerun Cove|After-School Atoll|Late-Night Shallows|Portal Keys|Fever Dream Bay',
  ],
  'Comedy Cluster': [
    'Guilty Pleasures|Retro Riot|Slacker Central|Frat Pack Orbit|Awkward Age|Fresh Punchlines',
    'Running Gags|Laugh Track Legends|Couch Classics|Water Cooler Row|Binge-Worthy Chaos|Sharp Tongues',
  ],
  'Horror Wastes': [
    'Forbidden Tapes|Midnight Matinee|Video Nasty Vault|Cursed Millennium|Haunted Frequencies|Fresh Graves',
    'Restless Spirits|Campfire Tales|Creeping Shadows|Things in the Static|The Long Night|Whispering Town',
  ],
  'Drama Drift': [
    'Quiet Treasures|Golden Memories|Indie Heartbeats|Turning Points|Bittersweet Horizon|Modern Echoes',
    'Human Nature|Family Ties|Prime Time Hearts|Diagnosis & Destiny|Slow Burns|Small Town Secrets',
  ],
  'Crime Underworld': [
    'Cold Cases|Smoke & Trenchcoats|Pulp Alley|Double-Cross District|Big Score Boulevard|Loose Ends',
    'Open Files|The Old Precinct|Beat & Badge|Most Wanted Row|Kingpin Territory|Dead Drop Lane',
  ],
  'Fantasy Realms': [
    'Forgotten Spellbooks|Age of Puppets & Magic|Fabled Nineties|Twilight Kingdoms|Mythic Frontier|New Enchantments',
    'Wandering Tales|Old Lore|Hearthside Myths|Hidden Doorways|Crown & Prophecy|Strange Thresholds',
  ],
  'Sci-Fi Nebula': [
    "Uncharted Signals|Analog Futures|Cyber Dawn|Parallel Horizons|Deep Space Questions|Tomorrow's Edge",
    'Stray Transmissions|Retro Starlight|Signal Nineties|Temporal Drift|Simulation Era|Vault Frontiers',
  ],
  'Documentary Deep Space': [
    'Field Notes|Archive Reels|Time Capsules|True Accounts|The Long Look|Living History',
    'Ongoing Inquiries|Broadcast Archive|Public Record|Testing Grounds|Deep Dives|Unfolding Now',
  ],
};

String? voiceName(String theme, bool shows, int era) {
  final raw = _voiceRaw[theme];
  if (raw == null) return null;
  final group = raw[shows ? 1 : 0].split('|');
  if (era < 0 || era >= group.length) return group.last;
  return group[era];
}

const Map<String, String> systemNames = {
  'Pet Sematary|Original': 'Ludlow Burials',
  'Pet Sematary|Reboot': 'Ludlow Reawakened',
  'South Park the Streaming Wars|Original': 'Streaming Wars',
  'South Park the Streaming Wars|South Park: Post COVID': 'Post COVID',
  'South Park: Post COVID|South Park the Streaming Wars': 'Streaming Wars',
  'South Park: Post COVID|Original': 'Post COVID',
  'South Park the Streaming Wars|Other titles': 'South Park Chronicles',
  'South Park: Post COVID|Other titles': 'South Park Chronicles',
};

// ---------------------------------------------------------------------------
// Branch prunes used by the Timeline Stabilizer animation
// ---------------------------------------------------------------------------

class BranchRule {
  final String name;
  final RegExp re;
  const BranchRule(this.name, this.re);
}

final Map<String, List<BranchRule>> branchRules = {
  'Marvel Universe': [
    BranchRule(
        'Fox X-Men',
        _rx(
            r'^(?!.*deadpool and wolverine)(.*(x men|wolverine|deadpool|new mutants)|logan)')),
    BranchRule('Raimi Spider-Man', _rx(r'^spider man( 2| 3)?$')),
    BranchRule('Amazing Spider-Man', _rx(r'amazing spider man')),
    BranchRule('Sony Spider-Man Universe',
        _rx(r'venom|morbius|kraven|madame web')),
    BranchRule('Spider-Verse', _rx(r'spider verse')),
  ],
  'DC Universe': [
    BranchRule('Dark Knight', _rx(r'dark knight|batman begins')),
    BranchRule('Burton-Schumacher',
        _rx(r'^batman( returns| forever| and robin)?$')),
    BranchRule('Reeves Batverse', _rx(r'^the batman')),
    BranchRule('Joker', _rx(r'joker')),
  ],
};

// ---------------------------------------------------------------------------
// World palettes
// ---------------------------------------------------------------------------

class WorldRule {
  final RegExp re;
  final List<String> colors;
  const WorldRule(this.re, this.colors);
}

final List<WorldRule> worldRules = [
  WorldRule(_rx(r'marvel|avengers|\bmcu\b'),
      ['#d4202a', '#4a0508', '#ffd166']),
  WorldRule(_rx(r'\bdc\b|dceu|batman|superman|justice'),
      ['#2563eb', '#0a1a40', '#93c5fd']),
  WorldRule(_rx(r'star wars'), ['#1e3a8a', '#030617', '#ffe81f']),
  WorldRule(_rx(r'star trek'), ['#2563eb', '#1a1405', '#fbbf24']),
  WorldRule(_rx(r'resident evil'), ['#9f1239', '#14230f', '#86efac']),
  WorldRule(_rx(r'fast|furious'), ['#ea580c', '#1c1917', '#fcd34d']),
  WorldRule(_rx(r'wizarding|harry potter'),
      ['#7c1d1d', '#1e1b4b', '#f2c94c']),
  WorldRule(_rx(r'middle-earth|lord of the rings|hobbit'),
      ['#2f7d32', '#2b1b08', '#e6c35c']),
  WorldRule(_rx(r'monsterverse|godzilla|kong'),
      ['#0e7490', '#04202b', '#fb923c']),
  WorldRule(_rx(r'conjuring'), ['#475569', '#0b0f14', '#d6a5a5']),
  WorldRule(_rx(r'x-men|wolverine'), ['#1d4ed8', '#0a1030', '#fde047']),
  WorldRule(_rx(r'spider-man'), ['#b91c1c', '#0b1230', '#60a5fa']),
  WorldRule(_rx(r'transformers'), ['#dc2626', '#0b2a6b', '#cbd5e1']),
  WorldRule(_rx(r'alien|predator'), ['#0f766e', '#021510', '#bef264']),
  WorldRule(_rx(r'jurassic'), ['#c2410c', '#14301a', '#fde68a']),
  WorldRule(_rx(r'matrix'), ['#15803d', '#021006', '#86efac']),
  WorldRule(_rx(r'pirates'), ['#0e7490', '#2a1706', '#f5c26b']),
  WorldRule(_rx(r'terminator'), ['#64748b', '#0b0b12', '#f87171']),
];

// ---------------------------------------------------------------------------
// Chronology tables
// ---------------------------------------------------------------------------

class ChronoTable {
  final String name;
  final List<RegExp> patterns;
  const ChronoTable(this.name, this.patterns);

  bool matches(String normalizedName) =>
      patterns.any((r) => r.hasMatch(normalizedName));
}

ChronoTable _table(String name, List<String> patterns) =>
    ChronoTable(name, patterns.map(_rx).toList());

final List<ChronoTable> chronoTables = [
  _table('Marvel Universe', [
    r'captain america the first avenger',
    r'^captain marvel$',
    r'^iron man$',
    r'^iron man 2$',
    r'incredible hulk',
    r'^thor$',
    r'^(marvels )?the avengers$|^avengers assemble$',
    r'thor the dark world',
    r'^iron man 3$',
    r'captain america the winter soldier',
    r'^guardians of the galaxy$',
    r'guardians of the galaxy vol(ume)? 2',
    r'age of ultron',
    r'^ant man$',
    r'captain america civil war',
    r'^black widow$',
    r'^black panther$',
    r'spider man homecoming',
    r'^doctor strange$',
    r'thor ragnarok',
    r'^ant man and the wasp$',
    r'infinity war',
    r'endgame',
    r'^loki$',
    r'wandavision',
    r'falcon and the winter soldier',
    r'shang chi',
    r'far from home',
    r'^eternals$',
    r'^hawkeye$',
    r'no way home',
    r'multiverse of madness',
    r'^moon knight$',
    r'^ms marvel$',
    r'love and thunder',
    r'she hulk',
    r'wakanda forever',
    r'^secret invasion$',
    r'guardians of the galaxy holiday special',
    r'quantumania',
    r'guardians of the galaxy vol(ume)? 3',
    r'^the marvels$',
    r'^echo$',
    r'agatha all along',
    r'deadpool and wolverine',
    r'brave new world',
    r'daredevil born again',
    r'thunderbolts',
    r'ironheart',
    r'fantastic four first steps',
    r'avengers doomsday',
    r'spider man brand new day',
    r'avengers secret wars',
  ]),
  _table('Star Wars', [
    r'phantom menace',
    r'attack of the clones',
    r'^(star wars )?the clone wars$',
    r'revenge of the sith',
    r'bad batch',
    r'^solo',
    r'obi wan kenobi',
    r'andor$',
    r'rebels$',
    r'rogue one',
    r'^star wars$|a new hope',
    r'empire strikes back',
    r'return of the jedi',
    r'mandalorian',
    r'book of boba fett',
    r'ahsoka$',
    r'skeleton crew',
    r'force awakens',
    r'last jedi',
    r'rise of skywalker',
  ]),
  _table('X-Men', [
    r'first class',
    r'origins wolverine',
    r'days of future past',
    r'^x men apocalypse$',
    r'dark phoenix',
    r'^x men$',
    r'^x2|^x men 2$|x men united',
    r'last stand',
    r'^the wolverine$',
    r'^deadpool$',
    r'^deadpool 2$|once upon a deadpool',
    r'new mutants',
    r'^logan$',
    r'deadpool and wolverine',
  ]),
  _table('Wizarding World', [
    r'fantastic beasts and where to find them',
    r'crimes of grindelwald',
    r'secrets of dumbledore',
    r'(philosophers|sorcerers) stone',
    r'chamber of secrets',
    r'prisoner of azkaban',
    r'goblet of fire',
    r'order of the phoenix',
    r'half blood prince',
    r'deathly hallows part (1|i|one)$',
    r'deathly hallows part (2|ii|two)$',
  ]),
  _table('Middle-earth', [
    r'rings of power',
    r'war of the rohirrim',
    r'unexpected journey',
    r'desolation of smaug',
    r'five armies',
    r'fellowship of the ring',
    r'two towers',
    r'return of the king',
    r'hunt for gollum',
  ]),
  _table('DC Universe', [
    r'^wonder woman$',
    r'wonder woman 1984',
    r'man of steel',
    r'batman v superman',
    r'^suicide squad$',
    r'justice league',
    r'^aquaman$',
    r'^shazam$',
    r'birds of prey',
    r'^the suicide squad$',
    r'^peacemaker$',
    r'black adam',
    r'fury of the gods',
    r'^the flash$',
    r'blue beetle',
    r'lost kingdom',
  ]),
  _table('Monsterverse', [
    r'skull island',
    r'^godzilla$',
    r'monarch legacy of monsters',
    r'king of the monsters',
    r'^godzilla vs kong$',
    r'godzilla x kong',
  ]),
  _table('Conjuring', [
    r'^the nun$',
    r'annabelle creation',
    r'^the nun (ii|2)$',
    r'^annabelle$',
    r'^the conjuring$',
    r'annabelle comes home',
    r'la llorona',
    r'^the conjuring 2$',
    r'devil made me do it',
    r'last rites',
  ]),
  _table('Alien', [
    r'^prometheus$',
    r'covenant',
    r'^alien earth$',
    r'^alien$',
    r'romulus',
    r'^aliens$',
    r'^alien ?3$',
    r'resurrection',
  ]),
  _table('Predator', [
    r'^prey$',
    r'killer of killers',
    r'^predator$',
    r'^predator 2$',
    r'^predators$',
    r'^the predator$',
    r'badlands',
  ]),
  _table('Fast Saga', [
    r'^the fast and the furious$',
    r'2 fast 2 furious',
    r'^fast and furious$',
    r'fast five',
    r'fast and furious 6',
    r'tokyo drift',
    r'furious 7',
    r'fate of the furious|^f8$',
    r'hobbs and shaw',
    r'^f9|fast saga',
    r'^fast x',
  ]),
  _table('John Wick', [
    r'continental',
    r'^john wick$',
    r'john wick chapter 2',
    r'john wick chapter 3|parabellum',
    r'ballerina',
    r'john wick chapter 4',
  ]),
  _table('Indiana Jones', [
    r'temple of doom',
    r'raiders of the lost ark',
    r'last crusade',
    r'crystal skull',
    r'dial of destiny',
  ]),
  _table('Hunger Games', [
    r'songbirds',
    r'sunrise on the reaping',
    r'^the hunger games$',
    r'catching fire',
    r'mockingjay part (1|i)$',
    r'mockingjay part (2|ii)$',
  ]),
  _table('Mad Max', [
    r'^mad max$',
    r'road warrior|^mad max 2',
    r'thunderdome',
    r'^furiosa',
    r'fury road',
  ]),
  _table('Hannibal Lecter', [
    r'hannibal rising',
    r'red dragon|^manhunter$',
    r'silence of the lambs',
    r'^hannibal$',
  ]),
  _table('Underworld', [
    r'rise of the lycans',
    r'^underworld$',
    r'underworld evolution',
    r'awakening',
    r'blood wars',
  ]),
  _table('Final Destination', [
    r'final destination 5',
    r'^final destination$',
    r'final destination 2',
    r'final destination 3',
    r'^the final destination$',
    r'bloodlines',
  ]),
  _table('Insidious', [
    r'insidious chapter 3',
    r'last key',
    r'^insidious$',
    r'insidious chapter 2',
    r'red door',
  ]),
  _table('Saw', [
    r'^saw$',
    r'^saw x$',
    r'^saw ii$',
    r'^saw iii$',
    r'^saw iv$',
    r'^saw v$',
    r'^saw vi$',
    r'saw 3d|final chapter',
    r'^jigsaw$',
    r'^spiral',
  ]),
  _table('Despicable Me', [
    r'^minions$',
    r'rise of gru',
    r'^despicable me$',
    r'despicable me 2',
    r'despicable me 3',
    r'despicable me 4',
  ]),
  _table('Kingsman', [
    r'the kings man',
    r'secret service',
    r'golden circle',
  ]),
  _table('Transformers', [
    r'transformers one',
    r'^bumblebee$',
    r'rise of the beasts',
    r'^transformers$',
    r'revenge of the fallen',
    r'dark of the moon',
    r'age of extinction',
    r'last knight',
  ]),
];

// ---------------------------------------------------------------------------
// Continuity tables (Marvel phases, DC eras, Star Wars eras, ...)
// ---------------------------------------------------------------------------

typedef SystemPredicate = bool Function(
    String normalizedName, UniverseItem item, int year);

class SystemRule {
  final String name;
  final SystemPredicate test;
  const SystemRule(this.name, this.test);
}

SystemRule _match(String name, String pattern) =>
    SystemRule(name, (n, i, y) => _rx(pattern).hasMatch(n));

SystemRule _all(String name) => SystemRule(name, (n, i, y) => true);

final Map<String, List<SystemRule>> continuityTables = {
  'Marvel Universe': [
    _match('Marvel Cinematic Universe', r'deadpool and wolverine|x men 97'),
    _match('Sony Spider-Verse',
        r'venom|morbius|kraven|madame web|spider verse|spider noir'),
    SystemRule('Spider-Man · Raimi',
        (n, i, y) => RegExp(r'^spider man( 2| 3)?$').hasMatch(n) && y < 2010),
    _match('Amazing Spider-Man · Webb', r'amazing spider man'),
    SystemRule('Fantastic Four · Fox',
        (n, i, y) => RegExp(r'fantastic four').hasMatch(n) && y < 2016),
    _match('Ghost Rider · Cage', r'ghost rider'),
    _match('X-Men · Fox Universe',
        r'^x men|^x2$|dark phoenix|wolverine|^logan$|^deadpool( 2)?$|new mutants|once upon a deadpool'),
    _all('Marvel Cinematic Universe'),
  ],
  'DC Universe': [
    _match('Bricks & Ink',
        r'lego batman|static shock|teen titans|animated|young justice|harley quinn'),
    SystemRule('DC Universe · Gunn', (n, i, y) {
      return RegExp(r'clayface|supergirl|creature commandos|lanterns|^peacemaker$')
              .hasMatch(n) ||
          (n == 'superman' && y >= 2024);
    }),
    _match('The Dark Knight Trilogy', r'batman begins|dark knight'),
    _match('Burton & Schumacher Batman',
        r'^batman( returns| forever| and robin)?$'),
    _match('The Batman · Reeves', r'^the batman'),
    _match('Joker', r'joker'),
    SystemRule('Superman · Classic',
        (n, i, y) => y < 2012 && RegExp(r'^superman|supergirl').hasMatch(n)),
    _match('DC Extended Universe',
        r'man of steel|batman v superman|suicide squad|justice league|wonder woman|aquaman|shazam|black adam|blue beetle|^the flash$|birds of prey|dceu'),
    _all('Elseworlds'),
  ],
  'Star Wars': [
    _match('Outer Rim Chronicles',
        r'clone wars|bad batch|rebels|andor|obi wan|ahsoka|skeleton crew|acolyte|visions|resistance|boba fett'),
    _match('The Mandalorian Era', r'mandalorian|grogu'),
    _match('Rogue Tales', r'rogue one|^solo'),
    _match('Skywalker Saga',
        r'^star wars$|empire strikes|return of the jedi|phantom menace|attack of the clones|revenge of the sith|force awakens|last jedi|rise of skywalker|star wars episode|new hope'),
    _all('Cantina Stories'),
  ],
  'Middle-earth': [
    _match('The Lord of the Rings', r'lord of the rings'),
    _match('The Hobbit', r'hobbit'),
    _all('The Second Age'),
  ],
  'Wizarding World': [
    _match('Harry Potter', r'harry potter'),
    _match('Fantastic Beasts', r'fantastic beasts'),
    _all('Beyond Hogwarts'),
  ],
  'Alien & Predator Universe': [
    _match('When Hunters Collide', r' vs |avp'),
    _match('The Yautja Hunts',
        r'predator|^prey$|badlands|killer of killers'),
    _all('The Xenomorph Saga'),
  ],
  'Star Trek': [
    SystemRule('Enterprise Missions', (n, i, y) => i.type != 'Series'),
    _all('Lower Decks & Voyages'),
  ],
  'View Askewniverse': [
    _match('Clerks', r'^clerks'),
    _match('Jay and Silent Bob', r'jay and silent bob'),
    _all('New Jersey Stories'),
  ],
  'Hannibal Lecter': [
    SystemRule('The Lecter Case Files', (n, i, y) => i.type != 'Series'),
    _all("At Hannibal's Table"),
  ],
  'Reacher': [
    SystemRule("The Drifter's Road", (n, i, y) => i.type != 'Series'),
    _all('Margrave & Beyond'),
  ],
  'John Wick': [
    _match('The Baba Yaga Saga', r'^john wick'),
    _all('From the World of John Wick'),
  ],
  'The Vampire Chronicles': [_all('Lestat & Louis')],
  'Gnomeo & Juliet': [_all('The Garden Gnomes')],
};
