' How close a title is to what somebody typed, mistakes included: the same
' steps as lib/core/search_rank.dart and tv/src/match.ts. test/search.json
' checks all three. Runs in SearchTask, never on the screen's own thread.

function ojSearchSetup()
  s = {}
  s.other = CreateObject("roRegex", "[^a-z0-9 ]", "")
  s.digits = CreateObject("roRegex", "^\d+$", "")
  s.numbers = { "one": "1", "two": "2", "three": "3", "four": "4", "five": "5", "six": "6", "seven": "7", "eight": "8", "nine": "9", "ten": "10", "eleven": "11", "twelve": "12", "ii": "2", "iii": "3", "iv": "4", "vi": "6", "vii": "7", "viii": "8", "ix": "9" }
  s.small = { "the": true, "a": true, "an": true, "of": true, "and": true }
  s.lead = { "the": true, "a": true, "an": true }
  s.letters = {}
  s.known = {}
  return s
end function

' the plain letter for an accented one, by its number
function ojPlainLetter(n)
  if n >= 192 and n <= 222 and n <> 215 then n = n + 32
  if n >= 224 and n <= 229 then return "a"
  if n = 231 then return "c"
  if n >= 232 and n <= 235 then return "e"
  if n >= 236 and n <= 239 then return "i"
  if n = 241 then return "n"
  if (n >= 242 and n <= 246) or n = 248 then return "o"
  if n >= 249 and n <= 252 then return "u"
  if n = 253 or n = 255 then return "y"
  return ""
end function

' lower case words without accents or signs; "Two", "II" and "2" are the same
function ojWords(s, setup)
  text = LCase(ojStr(s))
  if setup.other.IsMatch(text) then
    out = ""
    for each c in text.Split("")
      if not setup.other.IsMatch(c) then
        out = out + c
      else if c = "&" then
        out = out + " and "
      else
        n = Asc(c)
        plain = ojPlainLetter(n)
        if plain <> "" then
          out = out + plain
        else if n = 39 or n = 8217 or n = 183 then
          out = out + ""
        else if n < 128 or (n >= 8192 and n <= 8303) or (n >= 12288 and n <= 12351) then
          out = out + " "
        else
          out = out + c
        end if
      end if
    end for
    text = out
  end if
  list = []
  for each w in text.Split(" ")
    if w <> "" then
      if setup.numbers.DoesExist(w) then w = setup.numbers[w]
      list.Push(w)
    end if
  end for
  return list
end function

function ojNoLead(list, setup)
  if list.Count() < 2 then return list
  if not setup.lead.DoesExist(list[0]) then return list
  out = []
  for i = 1 to list.Count() - 1
    out.Push(list[i])
  end for
  return out
end function

function ojLetters(word, setup)
  hit = setup.letters[word]
  if hit = invalid then
    hit = word.Split("")
    setup.letters[word] = hit
  end if
  return hit
end function

' wrong, missing, extra and swapped letters between two lists of letters, or
' more than max. Cells further than max off the diagonal cannot matter.
function ojMistakes(a, b, lenB, max)
  lenA = a.Count()
  over = max + 1
  if Abs(lenA - lenB) > max then return over
  before = []
  last = []
  for j = 0 to lenB
    last[j] = j
  end for
  for i = 1 to lenA
    row = []
    row[0] = i
    first = i - max
    if first < 1 then first = 1
    final = i + max
    if final > lenB then final = lenB
    if first > 1 then row[first - 1] = over
    best = over
    if first = 1 then best = i
    letter = a[i - 1]
    for j = first to final
      d = last[j - 1]
      if letter <> b[j - 1] then d = d + 1
      if j < i + max and last[j] + 1 < d then d = last[j] + 1
      if row[j - 1] + 1 < d then d = row[j - 1] + 1
      if i > 1 and j > 1 then
        if letter = b[j - 2] and a[i - 2] = b[j - 1] then
          if before[j - 2] <> invalid and before[j - 2] + 1 < d then d = before[j - 2] + 1
        end if
      end if
      row[j] = d
      if d < best then best = d
    end for
    if best > max then return over
    before = last
    last = row
  end for
  if last[lenB] > max then return over
  return last[lenB]
end function

function ojAllowed(n)
  if n < 4 then return 0
  if n < 8 then return 1
  return 2
end function

' one typed word against one word of a title; answers are kept, because
' titles share their words and typing repeats them
function ojWordScore(q, t, setup)
  if q = t then return 100
  if Left(t, Len(q)) = q then return 90
  mine = setup.known[q]
  if mine = invalid then
    mine = {}
    setup.known[q] = mine
  end if
  hit = mine[t]
  if hit <> invalid then return hit
  score = 0
  max = ojAllowed(Len(q))
  if max > 0 then
    if not setup.digits.IsMatch(q) then
      a = ojLetters(q, setup)
      b = ojLetters(t, setup)
      d = ojMistakes(a, b, b.Count(), max)
      if d <= max then
        score = 85 - d * 10
      else if b.Count() > a.Count() then
        if ojMistakes(a, b, a.Count(), max) <= max then score = 60
      end if
    end if
  end if
  if score = 0 and Len(q) >= 3 then
    if Instr(1, t, q) > 0 then score = 50
  end if
  mine[t] = score
  return score
end function

' what a title needs for searching, prepared once
function ojSearchEntry(name, setup)
  t = ojNoLead(ojWords(name, setup), setup)
  e = { words: t, spaced: t.Join(" "), joined: t.Join(""), count: t.Count() }
  heads = ""
  for each w in t
    heads = heads + Left(w, 1)
  end for
  e.heads = heads
  return e
end function

' 100 for the title itself down to 0 for something else
function ojSearchScore(q, e, year, setup)
  if q.count = 0 or e.count = 0 then return 0
  if q.spaced = e.spaced then return 100
  if q.joined = e.joined then return 97
  if Left(e.spaced, Len(q.spaced)) = q.spaced then return 90
  size = Len(q.joined)
  if size >= 3 and Left(e.joined, size) = q.joined then return 86
  if Instr(1, " " + e.spaced, " " + q.spaced) > 0 then return 80
  sum = 0
  weight = 0
  missed = 0
  for each w in q.words
    best = 0
    for each t in e.words
      s = ojWordScore(w, t, setup)
      if s > best then best = s
    end for
    if best = 0 and year <> "" and w = year then best = 100
    if best > 0 or not setup.small.DoesExist(w) then
      if best = 0 then missed = missed + 1
      sum = sum + best * Len(w)
      weight = weight + Len(w)
    end if
  end for
  score = 0
  if weight > 0 then
    if missed = 0 then
      score = 35 + sum / weight * 0.4
    else if missed = 1 and q.count >= 3 then
      score = 15 + sum / weight * 0.25
    end if
  end if
  if size >= 5 and score < 55 then
    max = ojAllowed(size)
    a = ojLetters(q.joined, setup)
    if e.letters = invalid then e.letters = e.joined.Split("")
    n = e.letters.Count()
    if ojMistakes(a, e.letters, n, max) <= max then
      score = 55
    else if score < 45 and n > a.Count() then
      if ojMistakes(a, e.letters, a.Count(), max) <= max then score = 45
    end if
  end if
  if score < 40 and size >= 4 then
    if Instr(1, e.joined, q.joined) > 0 then score = 40
  end if
  if score < 38 and q.count = 1 and size >= 3 then
    if Left(e.heads, size) = q.joined then score = 38
  end if
  return Int(score)
end function

' the best matches first; far weaker ones are left out. Each entry carries
' its item: { item, entry }
function ojSearchRank(query, index, setup)
  q = ojSearchEntry(query, setup)
  genre = ""
  if q.count = 1 and Len(q.joined) >= 4 then genre = q.joined
  hits = []
  best = 0
  at = 0
  for each k in index
    at = at + 1
    score = ojSearchScore(q, k.entry, ojStr(k.item.ProductionYear), setup)
    if score < 30 and genre <> "" and k.item.Genres <> invalid then
      for each g in k.item.Genres
        if Left(ojWords(g, setup).Join(""), Len(genre)) = genre then score = 30
      end for
    end if
    if score > 0 and ojStr(k.item.Type) = "BoxSet" then score = score - 5
    if score > 0 then
      ' closest first, then the shorter title, then the order it came in
      hits.Push({ item: k.item, score: score, order: ((100 - score) * 50 + ojClampInt(k.entry.count, 0, 49)) * 20000 + at })
      if score > best then best = score
    end if
  end for
  hits.SortBy("order")
  out = []
  for each h in hits
    if h.score >= best - 50 then out.Push(h)
  end for
  return out
end function
