' Generated from lib/core/universe/universe_rules.dart
function ojUniverseRules()
  return [
    { "n": "Marvel Universe", "re": "iron man|incredible hulk|\bthor\b|captain america|avengers|guardians of the galaxy|ant-?man|black panther|doctor strange|captain marvel|the marvels|shang-chi|eternals|black widow|\bmcu\b|marvel|spider-?man|spider-verse|venom|morbius|kraven|madame web|x-men|wolverine|deadpool|new mutants|fantastic four|\bblade\b(?! runner)|punisher|daredevil|ghost rider|spider-?noir|\bhulk\b|\blogan\b|infinity saga", "no": "logan lucky|marvelous|hulk hogan|blades? of|blade runner", "st": ["Marvel Studios"], "yr": 0 }
    { "n": "DC Universe", "re": "man of steel|batman|superman|dark knight|justice league|wonder woman|aquaman|shazam|suicide squad|black adam|blue beetle|static shock|clayface|supergirl|creature commandos|\bdceu\b|\bjoker\b|green lantern|the flash|birds of prey|peacemaker", "no": "jokers? wild|flash gordon", "st": [], "yr": 0 }
    { "n": "Star Wars", "re": "star wars|clone wars|mandalorian|rogue one|solo: a|\bandor\b|ahsoka|boba fett|obi-wan|bad batch|skeleton crew", "no": "", "st": [], "yr": 0 }
    { "n": "Star Trek", "re": "star trek|strange new worlds|lower decks|picard", "no": "", "st": [], "yr": 0 }
    { "n": "Alien & Predator Universe", "re": "^(the )?(alien|aliens|predator|predators|prometheus|prey|avp)\b|^alien[: ]|alien vs\.? predator|aliens vs\.? predator|alien earth|alien: ?romulus", "no": "alien nation|in the attic|cowboys|monsters vs|ancient aliens|abduction|autopsy|invasion|alienoid|attic", "st": [], "yr": 0 }
    { "n": "Jurassic Universe", "re": "jurassic", "no": "jurassic (shark|city|hunters?|dead|predator|attack|thunder|punk|galaxy|party)", "st": [], "yr": 0 }
    { "n": "Monsterverse", "re": "godzilla|\bkong\b|monsterverse", "no": "king kong|hong kong|minus one|shin godzilla|heisei|showa|millennium|toho|ultraman|1954", "st": [], "yr": 2014 }
    { "n": "The Conjuring Universe", "re": "conjuring|annabelle|\bthe nun\b", "no": "", "st": [], "yr": 0 }
    { "n": "View Askewniverse", "re": "^clerks|jay and silent bob|mallrats|chasing amy|jersey girl", "no": "", "st": [], "yr": 0 }
    { "n": "Reacher", "re": "^(jack )?reacher", "no": "", "st": [], "yr": 0 }
    { "n": "John Wick", "re": "john wick", "no": "", "st": [], "yr": 0 }
    { "n": "The Vampire Chronicles", "re": "vampire chronicles", "no": "", "st": [], "yr": 0 }
    { "n": "Gnomeo & Juliet", "re": "gnomeo", "no": "", "st": [], "yr": 0 }
    { "n": "Hannibal Lecter", "re": "hannibal lecter|silence of the lambs|^hannibal\b", "no": "", "st": [], "yr": 0 }
    { "n": "Wizarding World", "re": "harry potter|fantastic beasts|wizarding", "no": "", "st": [], "yr": 0 }
    { "n": "Middle-earth", "re": "lord of the rings|hobbit|middle-earth|rings of power", "no": "", "st": [], "yr": 0 }
  ]
end function

function ojGroupUniverses(items, config, boxes, lists)
  rules = ojUniverseRules()
  for each r in rules
    if r.re <> "" then r.rx = CreateObject("roRegex", r.re, "i")
    if r.no <> "" then r.nx = CreateObject("roRegex", r.no, "i")
  end for
  arcs = []
  used = {}
  ' "Universe | Arc" playlists claim titles first; chronology playlists only set order
  orders = {}
  plain = []
  for each pl in lists
    parts = pl.Name.Split(" | ")
    if parts.Count() > 1 then
      home = parts[0].Trim()
      for each r in rules
        if ojNorm(r.n) = ojNorm(home) then home = r.n : exit for
      end for
      if CreateObject("roRegex", "chrono|timeline|in.?universe", "i").IsMatch(parts[1]) then
        ids = []
        for each it in pl.items
          ids.Push(it.Id)
        end for
        orders[home] = ids
      else
        ojAddArc(arcs, used, "p:" + pl.Id, parts[1].Trim(), home, pl.items)
      end if
    else
      plain.Push(pl)
    end if
  end for
  ' collections
  for each col in boxes
    home = ""
    for each r in rules
      if ojRuleHit(r, col) then home = r.n : exit for
    end for
    if home = "" and col.items.Count() > 0 then
      best = 0.0
      for each r in rules
        hits = 0
        for each it in col.items
          if ojRuleHit(r, it) then hits = hits + 1
        end for
        score = hits / col.items.Count()
        if score >= 0.6 and score > best then best = score : home = r.n
      end for
    end if
    if home = "" then home = col.Name.Replace(" Collection", "")
    ojAddArc(arcs, used, "b:" + col.Id, col.Name, home, col.items)
  end for
  for each pl in plain
    ojAddArc(arcs, used, "p:" + pl.Id, "Main", pl.Name, pl.items)
  end for
  ' shared title and studio rules
  for each r in rules
    found = []
    for each it in items
      if not used.DoesExist(it.Id) and ojRuleHit(r, it) then found.Push(it)
    end for
    ojAddArc(arcs, used, "s:" + r.n, "More titles", r.n, found)
  end for
  ' everything left goes to a genre universe, so nothing is dropped
  themes = ojThemes()
  for each t in themes
    found = []
    for each it in items
      if not used.DoesExist(it.Id) and ojThemeOf(it, themes) = t.n then found.Push(it)
    end for
    ojAddArc(arcs, used, "x:" + t.n, "Stand-alone", t.n, found)
  end for

  byKey = {}
  order = []
  for each arc in arcs
    key = arc.home
    if config <> invalid then
      if config.moves <> invalid then
        if config.moves[arc.key] <> invalid then key = config.moves[arc.key]
      end if
    end if
    if not byKey.DoesExist(key) then
      byKey[key] = []
      order.Push(key)
    end if
    byKey[key].Push(arc)
  end for

  out = []
  for each key in order
    name = key
    hidden = false
    saved = invalid
    if config <> invalid then
      if config.names <> invalid then
        if config.names[key] <> invalid then name = config.names[key]
      end if
      if config.hidden <> invalid then hidden = config.hidden.DoesExist(key)
      if config.chrono <> invalid then saved = config.chrono[key]
    end if
    if saved = invalid then saved = orders[key]
    if not hidden then
      list = []
      branches = []
      ' no "More titles" branches unless that is all the universe has
      own = []
      for each arc in byKey[key]
        if Left(arc.key, 2) <> "s:" then own.Push(arc)
      end for
      if own.Count() = 0 then
        own = byKey[key]
        own[0].title = "Main"
      end if
      for each arc in own
        sorted = []
        for each it in arc.items
          it.arc = arc.title
          sorted.Push({ "k": ojStr(it.PremiereDate) + ojStr(it.ProductionYear), "v": it })
        end for
        sorted.SortBy("k")
        ' playlist arcs keep the order you gave them
        if Left(arc.key, 2) = "p:" then
          branchRun = arc.items
        else
          branchRun = []
          for each entry in sorted
            branchRun.Push(entry.v)
          end for
        end if
        list.Append(branchRun)
        first = "9999"
        if sorted.Count() > 0 and sorted[0].k <> "" then first = sorted[0].k
        branches.Push({ "k": first, "title": arc.title, "items": branchRun, "list": Left(arc.key, 2) = "p:" })
      end for
      out.Push(ojTimeline(key, name, branches, list, saved))
    end if
  end for
  return out
end function

sub ojAddArc(arcs, used, key, title, home, items)
  fresh = []
  for each it in items
    if not used.DoesExist(it.Id) then
      used[it.Id] = true
      fresh.Push(it)
    end if
  end for
  if fresh.Count() > 0 then arcs.Push({ "key": key, "title": title, "home": home, "items": fresh })
end sub

function ojRuleHit(r, it)
  title = ojStr(it.Name)
  hit = false
  if r.rx <> invalid then hit = r.rx.IsMatch(title)
  if not hit and it.Studios <> invalid then
    for each s in it.Studios
      for each wanted in r.st
        if LCase(ojStr(s.Name)) = LCase(wanted) then hit = true
      end for
    end for
  end if
  if hit and r.nx <> invalid then hit = not r.nx.IsMatch(title)
  if hit and r.yr > 0 then hit = ojInt(it.ProductionYear, 0) >= r.yr
  return hit
end function

function ojThemeOf(it, themes)
  best = themes[themes.Count() - 1].n
  top = 0.0
  genres = it.Genres
  if genres = invalid then return best
  for each t in themes
    score = 0.0
    for i = 0 to genres.Count() - 1
      for each g in t.g
        if genres[i] = g then
          score = score + 1
          if i = 0 then score = score + 0.5
        end if
      end for
    end for
    if t.n = "Animation Archipelago" then score = score * 1.8
    if t.n = "Horror Wastes" then score = score * 1.3
    if t.n = "Documentary Deep Space" then score = score * 1.5
    if score > top then top = score : best = t.n
  end for
  return best
end function


' Generated from universeThemes
function ojThemes()
  return [
    { "n": "Sci-Fi Nebula", "g": ["Science Fiction", "Sci-Fi & Fantasy"] }
    { "n": "Horror Wastes", "g": ["Horror"] }
    { "n": "Animation Archipelago", "g": ["Animation", "Kids"] }
    { "n": "Action Arena", "g": ["Action", "Adventure", "War", "Western", "Action & Adventure", "War & Politics"] }
    { "n": "Fantasy Realms", "g": ["Fantasy"] }
    { "n": "Comedy Cluster", "g": ["Comedy", "Family"] }
    { "n": "Crime Underworld", "g": ["Crime", "Thriller", "Mystery"] }
    { "n": "Documentary Deep Space", "g": ["Documentary", "Reality", "News", "Talk"] }
    { "n": "Drama Drift", "g": ["Drama", "Romance", "History", "Music"] }
  ]
end function

function ojNorm(s)
  t = " " + LCase(s) + " "
  return t.Replace(" the ", " ").Replace(" universe ", " ").Trim()
end function
