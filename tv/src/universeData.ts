// Generated from roku-build/source/oj_universe.brs and oj_timelines.brs.
export type Rule = { n: string; re: string; no: string; st: string[]; yr: number };
export type Era = { n: string; movie: boolean; alts: { re: string; lt: number; ge: number }[] };
export const rules: Rule[] = [
    { "n": "Marvel Universe", "re": "iron man|incredible hulk|\\bthor\\b|captain america|avengers|guardians of the galaxy|ant-?man|black panther|doctor strange|captain marvel|the marvels|shang-chi|eternals|black widow|\\bmcu\\b|marvel|spider-?man|spider-verse|venom|morbius|kraven|madame web|x-men|wolverine|deadpool|new mutants|fantastic four|\\bblade\\b(?! runner)|punisher|daredevil|ghost rider|spider-?noir|\\bhulk\\b|\\blogan\\b|infinity saga", "no": "logan lucky|marvelous|hulk hogan|blades? of|blade runner", "st": ["Marvel Studios"], "yr": 0 },
    { "n": "DC Universe", "re": "man of steel|batman|superman|dark knight|justice league|wonder woman|aquaman|shazam|suicide squad|black adam|blue beetle|static shock|clayface|supergirl|creature commandos|\\bdceu\\b|\\bjoker\\b|green lantern|the flash|birds of prey|peacemaker", "no": "jokers? wild|flash gordon", "st": [], "yr": 0 },
    { "n": "Star Wars", "re": "star wars|clone wars|mandalorian|rogue one|solo: a|\\bandor\\b|ahsoka|boba fett|obi-wan|bad batch|skeleton crew", "no": "", "st": [], "yr": 0 },
    { "n": "Star Trek", "re": "star trek|strange new worlds|lower decks|picard", "no": "", "st": [], "yr": 0 },
    { "n": "Alien & Predator Universe", "re": "^(the )?(alien|aliens|predator|predators|prometheus|prey|avp)\\b|^alien[: ]|alien vs\\.? predator|aliens vs\\.? predator|alien earth|alien: ?romulus", "no": "alien nation|in the attic|cowboys|monsters vs|ancient aliens|abduction|autopsy|invasion|alienoid|attic", "st": [], "yr": 0 },
    { "n": "Jurassic Universe", "re": "jurassic", "no": "jurassic (shark|city|hunters?|dead|predator|attack|thunder|punk|galaxy|party)", "st": [], "yr": 0 },
    { "n": "Monsterverse", "re": "godzilla|\\bkong\\b|monsterverse", "no": "king kong|hong kong|minus one|shin godzilla|heisei|showa|millennium|toho|ultraman|1954", "st": [], "yr": 2014 },
    { "n": "The Conjuring Universe", "re": "conjuring|annabelle|\\bthe nun\\b", "no": "", "st": [], "yr": 0 },
    { "n": "View Askewniverse", "re": "^clerks|jay and silent bob|mallrats|chasing amy|jersey girl", "no": "", "st": [], "yr": 0 },
    { "n": "Reacher", "re": "^(jack )?reacher", "no": "", "st": [], "yr": 0 },
    { "n": "John Wick", "re": "john wick", "no": "", "st": [], "yr": 0 },
    { "n": "The Vampire Chronicles", "re": "vampire chronicles", "no": "", "st": [], "yr": 0 },
    { "n": "Gnomeo & Juliet", "re": "gnomeo", "no": "", "st": [], "yr": 0 },
    { "n": "Hannibal Lecter", "re": "hannibal lecter|silence of the lambs|^hannibal\\b", "no": "", "st": [], "yr": 0 },
    { "n": "Wizarding World", "re": "harry potter|fantastic beasts|wizarding", "no": "", "st": [], "yr": 0 },
    { "n": "Middle-earth", "re": "lord of the rings|hobbit|middle-earth|rings of power", "no": "", "st": [], "yr": 0 }
  ];

export const genreThemes: { n: string; g: string[] }[] = [
    { "n": "Sci-Fi Nebula", "g": ["Science Fiction", "Sci-Fi & Fantasy"] },
    { "n": "Horror Wastes", "g": ["Horror"] },
    { "n": "Animation Archipelago", "g": ["Animation", "Kids"] },
    { "n": "Action Arena", "g": ["Action", "Adventure", "War", "Western", "Action & Adventure", "War & Politics"] },
    { "n": "Fantasy Realms", "g": ["Fantasy"] },
    { "n": "Comedy Cluster", "g": ["Comedy", "Family"] },
    { "n": "Crime Underworld", "g": ["Crime", "Thriller", "Mystery"] },
    { "n": "Documentary Deep Space", "g": ["Documentary", "Reality", "News", "Talk"] },
    { "n": "Drama Drift", "g": ["Drama", "Romance", "History", "Music"] }
  ];

export const chrono: { n: string; p: string[] }[] = [
  { "n": "Marvel Universe", "p": ["captain america the first avenger", "^captain marvel$", "^iron man$", "^iron man 2$", "incredible hulk", "^thor$", "^(marvels )?the avengers$|^avengers assemble$", "thor the dark world", "^iron man 3$", "captain america the winter soldier", "^guardians of the galaxy$", "guardians of the galaxy vol(ume)? 2", "age of ultron", "^ant man$", "captain america civil war", "^black widow$", "^black panther$", "spider man homecoming", "^doctor strange$", "thor ragnarok", "^ant man and the wasp$", "infinity war", "endgame", "^loki$", "wandavision", "falcon and the winter soldier", "shang chi", "far from home", "^eternals$", "^hawkeye$", "no way home", "multiverse of madness", "^moon knight$", "^ms marvel$", "love and thunder", "she hulk", "wakanda forever", "^secret invasion$", "guardians of the galaxy holiday special", "quantumania", "guardians of the galaxy vol(ume)? 3", "^the marvels$", "^echo$", "agatha all along", "deadpool and wolverine", "brave new world", "daredevil born again", "thunderbolts", "ironheart", "fantastic four first steps", "avengers doomsday", "spider man brand new day", "avengers secret wars"] },
  { "n": "Star Wars", "p": ["phantom menace", "attack of the clones", "^(star wars )?the clone wars$", "revenge of the sith", "bad batch", "^solo", "obi wan kenobi", "andor$", "rebels$", "rogue one", "^star wars$|a new hope", "empire strikes back", "return of the jedi", "mandalorian", "book of boba fett", "ahsoka$", "skeleton crew", "force awakens", "last jedi", "rise of skywalker"] },
  { "n": "X-Men", "p": ["first class", "origins wolverine", "days of future past", "^x men apocalypse$", "dark phoenix", "^x men$", "^x2|^x men 2$|x men united", "last stand", "^the wolverine$", "^deadpool$", "^deadpool 2$|once upon a deadpool", "new mutants", "^logan$", "deadpool and wolverine"] },
  { "n": "Wizarding World", "p": ["fantastic beasts and where to find them", "crimes of grindelwald", "secrets of dumbledore", "(philosophers|sorcerers) stone", "chamber of secrets", "prisoner of azkaban", "goblet of fire", "order of the phoenix", "half blood prince", "deathly hallows part (1|i|one)$", "deathly hallows part (2|ii|two)$"] },
  { "n": "Middle-earth", "p": ["rings of power", "war of the rohirrim", "unexpected journey", "desolation of smaug", "five armies", "fellowship of the ring", "two towers", "return of the king", "hunt for gollum"] },
  { "n": "DC Universe", "p": ["^wonder woman$", "wonder woman 1984", "man of steel", "batman v superman", "^suicide squad$", "justice league", "^aquaman$", "^shazam$", "birds of prey", "^the suicide squad$", "^peacemaker$", "black adam", "fury of the gods", "^the flash$", "blue beetle", "lost kingdom"] },
  { "n": "Monsterverse", "p": ["skull island", "^godzilla$", "monarch legacy of monsters", "king of the monsters", "^godzilla vs kong$", "godzilla x kong"] },
  { "n": "Conjuring", "p": ["^the nun$", "annabelle creation", "^the nun (ii|2)$", "^annabelle$", "^the conjuring$", "annabelle comes home", "la llorona", "^the conjuring 2$", "devil made me do it", "last rites"] },
  { "n": "Alien", "p": ["^prometheus$", "covenant", "^alien earth$", "^alien$", "romulus", "^aliens$", "^alien ?3$", "resurrection"] },
  { "n": "Predator", "p": ["^prey$", "killer of killers", "^predator$", "^predator 2$", "^predators$", "^the predator$", "badlands"] },
  { "n": "Fast Saga", "p": ["^the fast and the furious$", "2 fast 2 furious", "^fast and furious$", "fast five", "fast and furious 6", "tokyo drift", "furious 7", "fate of the furious|^f8$", "hobbs and shaw", "^f9|fast saga", "^fast x"] },
  { "n": "John Wick", "p": ["continental", "^john wick$", "john wick chapter 2", "john wick chapter 3|parabellum", "ballerina", "john wick chapter 4"] },
  { "n": "Indiana Jones", "p": ["temple of doom", "raiders of the lost ark", "last crusade", "crystal skull", "dial of destiny"] },
  { "n": "Hunger Games", "p": ["songbirds", "sunrise on the reaping", "^the hunger games$", "catching fire", "mockingjay part (1|i)$", "mockingjay part (2|ii)$"] },
  { "n": "Mad Max", "p": ["^mad max$", "road warrior|^mad max 2", "thunderdome", "^furiosa", "fury road"] },
  { "n": "Hannibal Lecter", "p": ["hannibal rising", "red dragon|^manhunter$", "silence of the lambs", "^hannibal$"] },
  { "n": "Underworld", "p": ["rise of the lycans", "^underworld$", "underworld evolution", "awakening", "blood wars"] },
  { "n": "Final Destination", "p": ["final destination 5", "^final destination$", "final destination 2", "final destination 3", "^the final destination$", "bloodlines"] },
  { "n": "Insidious", "p": ["insidious chapter 3", "last key", "^insidious$", "insidious chapter 2", "red door"] },
  { "n": "Saw", "p": ["^saw$", "^saw x$", "^saw ii$", "^saw iii$", "^saw iv$", "^saw v$", "^saw vi$", "saw 3d|final chapter", "^jigsaw$", "^spiral"] },
  { "n": "Despicable Me", "p": ["^minions$", "rise of gru", "^despicable me$", "despicable me 2", "despicable me 3", "despicable me 4"] },
  { "n": "Kingsman", "p": ["the kings man", "secret service", "golden circle"] },
  { "n": "Transformers", "p": ["transformers one", "^bumblebee$", "rise of the beasts", "^transformers$", "revenge of the fallen", "dark of the moon", "age of extinction", "last knight"] },
];

export const eras: { [k: string]: Era[] } = {
  "Marvel Universe": [
    { "n": "Marvel Cinematic Universe", "movie": false, "alts": [{ "re": "deadpool and wolverine|x men 97", "lt": 0, "ge": 0 }] },
    { "n": "Sony Spider-Verse", "movie": false, "alts": [{ "re": "venom|morbius|kraven|madame web|spider verse|spider noir", "lt": 0, "ge": 0 }] },
    { "n": "Spider-Man · Raimi", "movie": false, "alts": [{ "re": "^spider man( 2| 3)?$", "lt": 2010, "ge": 0 }] },
    { "n": "Amazing Spider-Man · Webb", "movie": false, "alts": [{ "re": "amazing spider man", "lt": 0, "ge": 0 }] },
    { "n": "Fantastic Four · Fox", "movie": false, "alts": [{ "re": "fantastic four", "lt": 2016, "ge": 0 }] },
    { "n": "Ghost Rider · Cage", "movie": false, "alts": [{ "re": "ghost rider", "lt": 0, "ge": 0 }] },
    { "n": "X-Men · Fox Universe", "movie": false, "alts": [{ "re": "^x men|^x2$|dark phoenix|wolverine|^logan$|^deadpool( 2)?$|new mutants|once upon a deadpool", "lt": 0, "ge": 0 }] },
    { "n": "Marvel Cinematic Universe", "movie": false, "alts": [] }
  ],
  "DC Universe": [
    { "n": "Bricks & Ink", "movie": false, "alts": [{ "re": "lego batman|static shock|teen titans|animated|young justice|harley quinn", "lt": 0, "ge": 0 }] },
    { "n": "DC Universe · Gunn", "movie": false, "alts": [{ "re": "clayface|supergirl|creature commandos|lanterns|^peacemaker$", "lt": 0, "ge": 0 }, { "re": "^superman$", "lt": 0, "ge": 2024 }] },
    { "n": "The Dark Knight Trilogy", "movie": false, "alts": [{ "re": "batman begins|dark knight", "lt": 0, "ge": 0 }] },
    { "n": "Burton & Schumacher Batman", "movie": false, "alts": [{ "re": "^batman( returns| forever| and robin)?$", "lt": 0, "ge": 0 }] },
    { "n": "The Batman · Reeves", "movie": false, "alts": [{ "re": "^the batman", "lt": 0, "ge": 0 }] },
    { "n": "Joker", "movie": false, "alts": [{ "re": "joker", "lt": 0, "ge": 0 }] },
    { "n": "Superman · Classic", "movie": false, "alts": [{ "re": "^superman|supergirl", "lt": 2012, "ge": 0 }] },
    { "n": "DC Extended Universe", "movie": false, "alts": [{ "re": "man of steel|batman v superman|suicide squad|justice league|wonder woman|aquaman|shazam|black adam|blue beetle|^the flash$|birds of prey|dceu", "lt": 0, "ge": 0 }] },
    { "n": "Elseworlds", "movie": false, "alts": [] }
  ],
  "Star Wars": [
    { "n": "Outer Rim Chronicles", "movie": false, "alts": [{ "re": "clone wars|bad batch|rebels|andor|obi wan|ahsoka|skeleton crew|acolyte|visions|resistance|boba fett", "lt": 0, "ge": 0 }] },
    { "n": "The Mandalorian Era", "movie": false, "alts": [{ "re": "mandalorian|grogu", "lt": 0, "ge": 0 }] },
    { "n": "Rogue Tales", "movie": false, "alts": [{ "re": "rogue one|^solo", "lt": 0, "ge": 0 }] },
    { "n": "Skywalker Saga", "movie": false, "alts": [{ "re": "^star wars$|empire strikes|return of the jedi|phantom menace|attack of the clones|revenge of the sith|force awakens|last jedi|rise of skywalker|star wars episode|new hope", "lt": 0, "ge": 0 }] },
    { "n": "Cantina Stories", "movie": false, "alts": [] }
  ],
  "Middle-earth": [
    { "n": "The Lord of the Rings", "movie": false, "alts": [{ "re": "lord of the rings", "lt": 0, "ge": 0 }] },
    { "n": "The Hobbit", "movie": false, "alts": [{ "re": "hobbit", "lt": 0, "ge": 0 }] },
    { "n": "The Second Age", "movie": false, "alts": [] }
  ],
  "Wizarding World": [
    { "n": "Harry Potter", "movie": false, "alts": [{ "re": "harry potter", "lt": 0, "ge": 0 }] },
    { "n": "Fantastic Beasts", "movie": false, "alts": [{ "re": "fantastic beasts", "lt": 0, "ge": 0 }] },
    { "n": "Beyond Hogwarts", "movie": false, "alts": [] }
  ],
  "Alien & Predator Universe": [
    { "n": "When Hunters Collide", "movie": false, "alts": [{ "re": " vs |avp", "lt": 0, "ge": 0 }] },
    { "n": "The Yautja Hunts", "movie": false, "alts": [{ "re": "predator|^prey$|badlands|killer of killers", "lt": 0, "ge": 0 }] },
    { "n": "The Xenomorph Saga", "movie": false, "alts": [] }
  ],
  "Star Trek": [
    { "n": "Enterprise Missions", "movie": true, "alts": [] },
    { "n": "Lower Decks & Voyages", "movie": false, "alts": [] }
  ],
  "View Askewniverse": [
    { "n": "Clerks", "movie": false, "alts": [{ "re": "^clerks", "lt": 0, "ge": 0 }] },
    { "n": "Jay and Silent Bob", "movie": false, "alts": [{ "re": "jay and silent bob", "lt": 0, "ge": 0 }] },
    { "n": "New Jersey Stories", "movie": false, "alts": [] }
  ],
  "Hannibal Lecter": [
    { "n": "The Lecter Case Files", "movie": true, "alts": [] },
    { "n": "At Hannibal's Table", "movie": false, "alts": [] }
  ],
  "Reacher": [
    { "n": "The Drifter's Road", "movie": true, "alts": [] },
    { "n": "Margrave & Beyond", "movie": false, "alts": [] }
  ],
  "John Wick": [
    { "n": "The Baba Yaga Saga", "movie": false, "alts": [{ "re": "^john wick", "lt": 0, "ge": 0 }] },
    { "n": "From the World of John Wick", "movie": false, "alts": [] }
  ],
  "The Vampire Chronicles": [
    { "n": "Lestat & Louis", "movie": false, "alts": [] }
  ],
  "Gnomeo & Juliet": [
    { "n": "The Garden Gnomes", "movie": false, "alts": [] }
  ],
};
