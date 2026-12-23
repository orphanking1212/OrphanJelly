' Generated from lib/core/universe/universe_rules.dart
function ojChrono()
  t = []
  t.Push({ "n": "Marvel Universe", "p": ["captain america the first avenger", "^captain marvel$", "^iron man$", "^iron man 2$", "incredible hulk", "^thor$", "^(marvels )?the avengers$|^avengers assemble$", "thor the dark world", "^iron man 3$", "captain america the winter soldier", "^guardians of the galaxy$", "guardians of the galaxy vol(ume)? 2", "age of ultron", "^ant man$", "captain america civil war", "^black widow$", "^black panther$", "spider man homecoming", "^doctor strange$", "thor ragnarok", "^ant man and the wasp$", "infinity war", "endgame", "^loki$", "wandavision", "falcon and the winter soldier", "shang chi", "far from home", "^eternals$", "^hawkeye$", "no way home", "multiverse of madness", "^moon knight$", "^ms marvel$", "love and thunder", "she hulk", "wakanda forever", "^secret invasion$", "guardians of the galaxy holiday special", "quantumania", "guardians of the galaxy vol(ume)? 3", "^the marvels$", "^echo$", "agatha all along", "deadpool and wolverine", "brave new world", "daredevil born again", "thunderbolts", "ironheart", "fantastic four first steps", "avengers doomsday", "spider man brand new day", "avengers secret wars"] })
  t.Push({ "n": "Star Wars", "p": ["phantom menace", "attack of the clones", "^(star wars )?the clone wars$", "revenge of the sith", "bad batch", "^solo", "obi wan kenobi", "andor$", "rebels$", "rogue one", "^star wars$|a new hope", "empire strikes back", "return of the jedi", "mandalorian", "book of boba fett", "ahsoka$", "skeleton crew", "force awakens", "last jedi", "rise of skywalker"] })
  t.Push({ "n": "X-Men", "p": ["first class", "origins wolverine", "days of future past", "^x men apocalypse$", "dark phoenix", "^x men$", "^x2|^x men 2$|x men united", "last stand", "^the wolverine$", "^deadpool$", "^deadpool 2$|once upon a deadpool", "new mutants", "^logan$", "deadpool and wolverine"] })
  t.Push({ "n": "Wizarding World", "p": ["fantastic beasts and where to find them", "crimes of grindelwald", "secrets of dumbledore", "(philosophers|sorcerers) stone", "chamber of secrets", "prisoner of azkaban", "goblet of fire", "order of the phoenix", "half blood prince", "deathly hallows part (1|i|one)$", "deathly hallows part (2|ii|two)$"] })
  t.Push({ "n": "Middle-earth", "p": ["rings of power", "war of the rohirrim", "unexpected journey", "desolation of smaug", "five armies", "fellowship of the ring", "two towers", "return of the king", "hunt for gollum"] })
  t.Push({ "n": "DC Universe", "p": ["^wonder woman$", "wonder woman 1984", "man of steel", "batman v superman", "^suicide squad$", "justice league", "^aquaman$", "^shazam$", "birds of prey", "^the suicide squad$", "^peacemaker$", "black adam", "fury of the gods", "^the flash$", "blue beetle", "lost kingdom"] })
  t.Push({ "n": "Monsterverse", "p": ["skull island", "^godzilla$", "monarch legacy of monsters", "king of the monsters", "^godzilla vs kong$", "godzilla x kong"] })
  t.Push({ "n": "Conjuring", "p": ["^the nun$", "annabelle creation", "^the nun (ii|2)$", "^annabelle$", "^the conjuring$", "annabelle comes home", "la llorona", "^the conjuring 2$", "devil made me do it", "last rites"] })
  t.Push({ "n": "Alien", "p": ["^prometheus$", "covenant", "^alien earth$", "^alien$", "romulus", "^aliens$", "^alien ?3$", "resurrection"] })
  t.Push({ "n": "Predator", "p": ["^prey$", "killer of killers", "^predator$", "^predator 2$", "^predators$", "^the predator$", "badlands"] })
  t.Push({ "n": "Fast Saga", "p": ["^the fast and the furious$", "2 fast 2 furious", "^fast and furious$", "fast five", "fast and furious 6", "tokyo drift", "furious 7", "fate of the furious|^f8$", "hobbs and shaw", "^f9|fast saga", "^fast x"] })
  t.Push({ "n": "John Wick", "p": ["continental", "^john wick$", "john wick chapter 2", "john wick chapter 3|parabellum", "ballerina", "john wick chapter 4"] })
  t.Push({ "n": "Indiana Jones", "p": ["temple of doom", "raiders of the lost ark", "last crusade", "crystal skull", "dial of destiny"] })
  t.Push({ "n": "Hunger Games", "p": ["songbirds", "sunrise on the reaping", "^the hunger games$", "catching fire", "mockingjay part (1|i)$", "mockingjay part (2|ii)$"] })
  t.Push({ "n": "Mad Max", "p": ["^mad max$", "road warrior|^mad max 2", "thunderdome", "^furiosa", "fury road"] })
  t.Push({ "n": "Hannibal Lecter", "p": ["hannibal rising", "red dragon|^manhunter$", "silence of the lambs", "^hannibal$"] })
  t.Push({ "n": "Underworld", "p": ["rise of the lycans", "^underworld$", "underworld evolution", "awakening", "blood wars"] })
  t.Push({ "n": "Final Destination", "p": ["final destination 5", "^final destination$", "final destination 2", "final destination 3", "^the final destination$", "bloodlines"] })
  t.Push({ "n": "Insidious", "p": ["insidious chapter 3", "last key", "^insidious$", "insidious chapter 2", "red door"] })
  t.Push({ "n": "Saw", "p": ["^saw$", "^saw x$", "^saw ii$", "^saw iii$", "^saw iv$", "^saw v$", "^saw vi$", "saw 3d|final chapter", "^jigsaw$", "^spiral"] })
  t.Push({ "n": "Despicable Me", "p": ["^minions$", "rise of gru", "^despicable me$", "despicable me 2", "despicable me 3", "despicable me 4"] })
  t.Push({ "n": "Kingsman", "p": ["the kings man", "secret service", "golden circle"] })
  t.Push({ "n": "Transformers", "p": ["transformers one", "^bumblebee$", "rise of the beasts", "^transformers$", "revenge of the fallen", "dark of the moon", "age of extinction", "last knight"] })
  return t
end function

function ojEras()
  t = {}
  t["Marvel Universe"] = [
    { "n": "Marvel Cinematic Universe", "movie": false, "alts": [{ "re": "deadpool and wolverine|x men 97", "lt": 0, "ge": 0 }] }
    { "n": "Sony Spider-Verse", "movie": false, "alts": [{ "re": "venom|morbius|kraven|madame web|spider verse|spider noir", "lt": 0, "ge": 0 }] }
    { "n": "Spider-Man · Raimi", "movie": false, "alts": [{ "re": "^spider man( 2| 3)?$", "lt": 2010, "ge": 0 }] }
    { "n": "Amazing Spider-Man · Webb", "movie": false, "alts": [{ "re": "amazing spider man", "lt": 0, "ge": 0 }] }
    { "n": "Fantastic Four · Fox", "movie": false, "alts": [{ "re": "fantastic four", "lt": 2016, "ge": 0 }] }
    { "n": "Ghost Rider · Cage", "movie": false, "alts": [{ "re": "ghost rider", "lt": 0, "ge": 0 }] }
    { "n": "X-Men · Fox Universe", "movie": false, "alts": [{ "re": "^x men|^x2$|dark phoenix|wolverine|^logan$|^deadpool( 2)?$|new mutants|once upon a deadpool", "lt": 0, "ge": 0 }] }
    { "n": "Marvel Cinematic Universe", "movie": false, "alts": [] }
  ]
  t["DC Universe"] = [
    { "n": "Bricks & Ink", "movie": false, "alts": [{ "re": "lego batman|static shock|teen titans|animated|young justice|harley quinn", "lt": 0, "ge": 0 }] }
    { "n": "DC Universe · Gunn", "movie": false, "alts": [{ "re": "clayface|supergirl|creature commandos|lanterns|^peacemaker$", "lt": 0, "ge": 0 }, { "re": "^superman$", "lt": 0, "ge": 2024 }] }
    { "n": "The Dark Knight Trilogy", "movie": false, "alts": [{ "re": "batman begins|dark knight", "lt": 0, "ge": 0 }] }
    { "n": "Burton & Schumacher Batman", "movie": false, "alts": [{ "re": "^batman( returns| forever| and robin)?$", "lt": 0, "ge": 0 }] }
    { "n": "The Batman · Reeves", "movie": false, "alts": [{ "re": "^the batman", "lt": 0, "ge": 0 }] }
    { "n": "Joker", "movie": false, "alts": [{ "re": "joker", "lt": 0, "ge": 0 }] }
    { "n": "Superman · Classic", "movie": false, "alts": [{ "re": "^superman|supergirl", "lt": 2012, "ge": 0 }] }
    { "n": "DC Extended Universe", "movie": false, "alts": [{ "re": "man of steel|batman v superman|suicide squad|justice league|wonder woman|aquaman|shazam|black adam|blue beetle|^the flash$|birds of prey|dceu", "lt": 0, "ge": 0 }] }
    { "n": "Elseworlds", "movie": false, "alts": [] }
  ]
  t["Star Wars"] = [
    { "n": "Outer Rim Chronicles", "movie": false, "alts": [{ "re": "clone wars|bad batch|rebels|andor|obi wan|ahsoka|skeleton crew|acolyte|visions|resistance|boba fett", "lt": 0, "ge": 0 }] }
    { "n": "The Mandalorian Era", "movie": false, "alts": [{ "re": "mandalorian|grogu", "lt": 0, "ge": 0 }] }
    { "n": "Rogue Tales", "movie": false, "alts": [{ "re": "rogue one|^solo", "lt": 0, "ge": 0 }] }
    { "n": "Skywalker Saga", "movie": false, "alts": [{ "re": "^star wars$|empire strikes|return of the jedi|phantom menace|attack of the clones|revenge of the sith|force awakens|last jedi|rise of skywalker|star wars episode|new hope", "lt": 0, "ge": 0 }] }
    { "n": "Cantina Stories", "movie": false, "alts": [] }
  ]
  t["Middle-earth"] = [
    { "n": "The Lord of the Rings", "movie": false, "alts": [{ "re": "lord of the rings", "lt": 0, "ge": 0 }] }
    { "n": "The Hobbit", "movie": false, "alts": [{ "re": "hobbit", "lt": 0, "ge": 0 }] }
    { "n": "The Second Age", "movie": false, "alts": [] }
  ]
  t["Wizarding World"] = [
    { "n": "Harry Potter", "movie": false, "alts": [{ "re": "harry potter", "lt": 0, "ge": 0 }] }
    { "n": "Fantastic Beasts", "movie": false, "alts": [{ "re": "fantastic beasts", "lt": 0, "ge": 0 }] }
    { "n": "Beyond Hogwarts", "movie": false, "alts": [] }
  ]
  t["Alien & Predator Universe"] = [
    { "n": "When Hunters Collide", "movie": false, "alts": [{ "re": " vs |avp", "lt": 0, "ge": 0 }] }
    { "n": "The Yautja Hunts", "movie": false, "alts": [{ "re": "predator|^prey$|badlands|killer of killers", "lt": 0, "ge": 0 }] }
    { "n": "The Xenomorph Saga", "movie": false, "alts": [] }
  ]
  t["Star Trek"] = [
    { "n": "Enterprise Missions", "movie": true, "alts": [] }
    { "n": "Lower Decks & Voyages", "movie": false, "alts": [] }
  ]
  t["View Askewniverse"] = [
    { "n": "Clerks", "movie": false, "alts": [{ "re": "^clerks", "lt": 0, "ge": 0 }] }
    { "n": "Jay and Silent Bob", "movie": false, "alts": [{ "re": "jay and silent bob", "lt": 0, "ge": 0 }] }
    { "n": "New Jersey Stories", "movie": false, "alts": [] }
  ]
  t["Hannibal Lecter"] = [
    { "n": "The Lecter Case Files", "movie": true, "alts": [] }
    { "n": "At Hannibal's Table", "movie": false, "alts": [] }
  ]
  t["Reacher"] = [
    { "n": "The Drifter's Road", "movie": true, "alts": [] }
    { "n": "Margrave & Beyond", "movie": false, "alts": [] }
  ]
  t["John Wick"] = [
    { "n": "The Baba Yaga Saga", "movie": false, "alts": [{ "re": "^john wick", "lt": 0, "ge": 0 }] }
    { "n": "From the World of John Wick", "movie": false, "alts": [] }
  ]
  t["The Vampire Chronicles"] = [
    { "n": "Lestat & Louis", "movie": false, "alts": [] }
  ]
  t["Gnomeo & Juliet"] = [
    { "n": "The Garden Gnomes", "movie": false, "alts": [] }
  ]
  return t
end function

function ojClean(s)
  t = LCase(ojStr(s)).Replace("&", " and ").Replace("'", "")
  t = CreateObject("roRegex", "[^a-z0-9]+", "").ReplaceAll(t, " ")
  return t.Trim()
end function

function ojEraHit(rule, it) as boolean
  if rule.movie then return it.Type <> "Series"
  if rule.alts.Count() = 0 then return true
  n = ojClean(it.Name)
  y = ojInt(it.ProductionYear, 0)
  for each a in rule.alts
    ok = true
    if a.re <> "" then ok = CreateObject("roRegex", a.re, "").IsMatch(n)
    if a.lt > 0 and y >= a.lt then ok = false
    if a.ge > 0 and y < a.ge then ok = false
    if ok then return true
  end for
  return false
end function

function ojSorted(items, ranks)
  keyed = []
  for each it in items
    r = 999999
    if ranks <> invalid then
      if ranks[it.Id] <> invalid then r = ranks[it.Id]
    end if
    keyed.Push({ "k": Right("000000" + r.ToStr(), 6) + ojStr(it.PremiereDate) + ojStr(it.ProductionYear), "v": it })
  end for
  keyed.SortBy("k")
  out = []
  for each e in keyed
    out.Push(e.v)
  end for
  return out
end function

' saved or playlist order wins, then the universe's own timeline, then release
function ojTimeline(key, name, branches, items, saved)
  ranks = {}
  if saved <> invalid then
    for i = 0 to saved.Count() - 1
      ranks[saved[i]] = i
    end for
  else
    best = invalid
    score = 1
    for each t in ojChrono()
      rx = []
      for each p in t.p
        rx.Push(CreateObject("roRegex", p, ""))
      end for
      found = {}
      hits = 0
      if t.n = key then hits = 99
      for each it in items
        n = ojClean(it.Name)
        for i = 0 to rx.Count() - 1
          if rx[i].IsMatch(n) then
            found[it.Id] = i
            hits = hits + 1
            exit for
          end if
        end for
      end for
      if hits > score then score = hits : best = found
    end for
    if best <> invalid then ranks = best
  end if
  timeline = ojSorted(items, ranks)
  eras = ojEras()[key]
  if eras <> invalid then
    kept = []
    loose = []
    for each b in branches
      if b.list then
        kept.Push(b)
      else
        loose.Append(b.items)
      end if
    end for
    for each rule in eras
      mine = []
      rest = []
      for each it in loose
        if ojEraHit(rule, it) then
          mine.Push(it)
        else
          rest.Push(it)
        end if
      end for
      loose = rest
      if mine.Count() > 0 then kept.Push({ "title": rule.n, "items": mine, "list": false })
    end for
    if loose.Count() > 0 then kept.Push({ "title": "Other", "items": loose, "list": false })
    branches = kept
  end if
  place = {}
  for i = 0 to timeline.Count() - 1
    place[timeline[i].Id] = i
  end for
  order = []
  for each b in branches
    if not b.list then b.items = ojSorted(b.items, place)
    first = 999999
    for each it in b.items
      if place[it.Id] <> invalid then
        if place[it.Id] < first then first = place[it.Id]
      end if
    end for
    b.k = Right("000000" + first.ToStr(), 6)
    order.Push(b)
  end for
  order.SortBy("k")
  return { "name": name, "items": timeline, "release": ojSorted(items, invalid), "arcs": order }
end function
