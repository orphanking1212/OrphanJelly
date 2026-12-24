' Shared utility helpers for the OrphanJelly Roku channel.

function ojLog(msg)
  print "OJ: " + ojStr(msg)
end function

' Slices with a start counted from 0. (The global Mid() counts from 1.)
function ojMid(s, start, count)
  if s = invalid or count <= 0 or start < 0 then return ""
  return s.Mid(start, count)
end function

' Values taken from JSON and nodes can be boxed ("roString", "roInt", ...).
function ojIsString(v)
  return ojType(v) = "String"
end function

function ojIsBool(v)
  return ojType(v) = "Boolean"
end function

function ojIsNumber(v)
  t = ojType(v)
  return t = "Integer" or t = "LongInteger" or t = "Float" or t = "Double"
end function

function ojTrim(s)
  t = ojRawStr(s)
  n = Len(t)
  a = 0
  while a < n
    if Asc(ojMid(t, a, 1)) <= 32 then
      a = a + 1
    else
      exit while
    end if
  end while
  b = n
  while b > a
    if Asc(ojMid(t, b - 1, 1)) <= 32 then
      b = b - 1
    else
      exit while
    end if
  end while
  if b <= a then return ""
  return ojMid(t, a, b - a)
end function

function ojRawStr(v)
  if v = invalid then return ""
  t = ojType(v)
  if t = "String" then return v
  if t = "Boolean" then
    if v then return "true" else return "false"
  end if
  if ojIsNumber(v) then
    return Str(v)
  end if
  return ""
end function

function ojStr(v)
  if v = invalid then return ""
  t = ojType(v)
  if t = "String" then return v
  if t = "Boolean" then
    if v then return "true" else return "false"
  end if
  if ojIsNumber(v) then
    return ojTrim(Str(v))
  end if
  if t = "roArray" then
    out = ""
    for each item in v
      if out <> "" then out = out + ","
      out = out + ojStr(item)
    end for
    return out
  end if
  return ""
end function

function ojInt(v, def)
  if v = invalid then return def
  t = ojType(v)
  if t = "Integer" or t = "LongInteger" or t = "Float" or t = "Double" then
    return Int(v)
  end if
  if ojIsBool(v) then
    if v then return 1 else return 0
  end if
  s = ojTrim(ojStr(v))
  if s = "" then return def
  return Int(Val(s))
end function

function ojNum(v, def)
  if v = invalid then return def
  t = ojType(v)
  if t = "Integer" or t = "LongInteger" or t = "Float" or t = "Double" then
    return v
  end if
  s = ojTrim(ojStr(v))
  if s = "" then return def
  return Val(s)
end function

function ojBool(v)
  if v = invalid then return false
  t = ojType(v)
  if t = "Boolean" then return v
  s = LCase(ojTrim(ojStr(v)))
  if s = "true" or s = "1" or s = "yes" then return true
  return false
end function

function ojClampInt(v, lo, hi)
  n = ojInt(v, lo)
  if n < lo then n = lo
  if n > hi then n = hi
  return n
end function

function ojField(aa, key, def)
  if aa = invalid then return def
  t = type(aa)
  if t = "roSGNode" then
    if aa.hasField(key) then
      v = aa.getField(key)
      if v <> invalid then return v
    end if
    return def
  end if
  if t <> "roAssociativeArray" then return def
  if not aa.DoesExist(key) then return def
  v = aa[key]
  if v = invalid then return def
  return v
end function

function ojArg(args, name, def)
  n = ojStr(name)
  v = ojField(args, n, invalid)
  if v <> invalid then return v
  v = ojField(args, LCase(n), invalid)
  if v <> invalid then return v
  v = ojField(args, UCase(n), invalid)
  if v <> invalid then return v
  return def
end function

function ojHasField(aa, key)
  if aa = invalid then return false
  t = type(aa)
  if t = "roSGNode" then return aa.hasField(key)
  if t <> "roAssociativeArray" then return false
  if not aa.DoesExist(key) then return false
  v = aa[key]
  return v <> invalid
end function

function ojIndexOfFrom(s, needle, startAt)
  if s = invalid or needle = invalid then return -1
  n = Len(s)
  nLen = Len(needle)
  if nLen = 0 then return startAt
  if startAt < 0 then startAt = 0
  if startAt + nLen > n then return -1
  for i = startAt to n - nLen
    if ojMid(s, i, nLen) = needle then return i
  end for
  return -1
end function

function ojIndexOf(s, needle)
  return ojIndexOfFrom(s, needle, 0)
end function

function ojLastIndexOf(s, needle)
  if s = invalid or needle = invalid then return -1
  n = Len(s)
  nLen = Len(needle)
  if nLen = 0 then return n
  idx = -1
  i = 0
  while i + nLen <= n
    if ojMid(s, i, nLen) = needle then idx = i
    i = i + 1
  end while
  return idx
end function

function ojStartsWith(s, prefix)
  s = ojStr(s)
  prefix = ojStr(prefix)
  if Len(s) < Len(prefix) then return false
  return ojMid(s, 0, Len(prefix)) = prefix
end function

function ojEndsWith(s, suffix)
  s = ojStr(s)
  suffix = ojStr(suffix)
  n = Len(s)
  nLen = Len(suffix)
  if n < nLen then return false
  return ojMid(s, n - nLen, nLen) = suffix
end function

function ojSplit(s, sep)
  out = []
  if s = invalid then return out
  s = ojStr(s)
  if sep = "" then
    out.Push(s)
    return out
  end if
  start = 0
  while true
    idx = ojIndexOfFrom(s, sep, start)
    if idx < 0 then
      out.Push(ojMid(s, start, Len(s) - start))
      exit while
    end if
    out.Push(ojMid(s, start, idx - start))
    start = idx + Len(sep)
  end while
  return out
end function

function ojPad2(n)
  s = ojStr(n)
  if Len(s) < 2 then return "0" + s
  return s
end function

function ojFormatTime(seconds)
  total = Int(ojNum(seconds, 0))
  if total < 0 then total = 0
  h = Int(total / 3600)
  remSec = total - h * 3600
  mins = Int(remSec / 60)
  sec = remSec - mins * 60
  if h > 0 then
    return ojStr(h) + ":" + ojPad2(mins) + ":" + ojPad2(sec)
  end if
  return ojStr(mins) + ":" + ojPad2(sec)
end function

function ojTicksToSeconds(ticks)
  if ticks = invalid then return 0.0
  return ojNum(ticks, 0) / 10000000.0
end function

function ojSecondsToTicks(seconds)
  secs = Int(ojNum(seconds, 0) + 0.5)
  if secs < 0 then secs = 0
  return secs * 10000000&
end function

function ojHexDigit(v)
  hexChars = "0123456789ABCDEF"
  idx = Int(v)
  if idx < 0 then idx = 0
  if idx > 15 then idx = 15
  return ojMid(hexChars, idx, 1)
end function

function ojUrlEncode(s)
  s = ojStr(s)
  out = ""
  for i = 0 to Len(s) - 1
    c = ojMid(s, i, 1)
    a = Asc(c)
    safe = false
    if (a >= 48 and a <= 57) or (a >= 65 and a <= 90) or (a >= 97 and a <= 122) then
      safe = true
    end if
    if c = "-" or c = "_" or c = "." or c = "~" then safe = true
    if safe then
      out = out + c
    else
      hi = Int(a / 16)
      lo = a - hi * 16
      out = out + "%" + ojHexDigit(hi) + ojHexDigit(lo)
    end if
  end for
  return out
end function

function ojHexNibble(ch)
  hexChars = "0123456789ABCDEF"
  up = UCase(ch)
  for i = 0 to 15
    if ojMid(hexChars, i, 1) = up then return i
  end for
  return -1
end function

function ojUrlDecode(s)
  s = ojStr(s)
  out = ""
  i = 0
  n = Len(s)
  while i < n
    c = ojMid(s, i, 1)
    if c = "+" then
      out = out + " "
      i = i + 1
    else if c = "%" and i + 2 < n
      hi = ojHexNibble(ojMid(s, i + 1, 1))
      lo = ojHexNibble(ojMid(s, i + 2, 1))
      if hi >= 0 and lo >= 0 then
        out = out + Chr(hi * 16 + lo)
        i = i + 3
      else
        out = out + c
        i = i + 1
      end if
    else
      out = out + c
      i = i + 1
    end if
  end while
  return out
end function

function ojBuildQuery(params)
  if params = invalid then return ""
  t = type(params)
  if t <> "roAssociativeArray" then return ""
  out = ""
  for each k in params
    v = params[k]
    if v <> invalid then
      part = ojStr(k) + "=" + ojUrlEncode(ojStr(v))
      if out = "" then
        out = part
      else
        out = out + "&" + part
      end if
    end if
  end for
  return out
end function

function ojNormalizeServer(url)
  u = ojTrim(ojStr(url))
  if u = "" then return ""
  low = LCase(u)
  if not ojStartsWith(low, "http://") and not ojStartsWith(low, "https://") then
    u = "http://" + u
  end if
  while Len(u) > 1 and ojEndsWith(u, "/")
    low2 = LCase(u)
    if low2 = "http://" or low2 = "https://" then exit while
    u = ojMid(u, 0, Len(u) - 1)
  end while
  return u
end function

function ojUrlOrigin(url)
  u = ojStr(url)
  p = ojIndexOf(u, "://")
  if p < 0 then return ""
  hostStart = p + 3
  slash = ojIndexOfFrom(u, "/", hostStart)
  if slash < 0 then return u
  return ojMid(u, 0, slash)
end function

function ojParseQuery(url)
  out = {}
  u = ojStr(url)
  qpos = ojIndexOf(u, "?")
  if qpos < 0 then return out
  q = ojMid(u, qpos + 1, Len(u) - qpos - 1)
  hash = ojIndexOf(q, "#")
  if hash >= 0 then q = ojMid(q, 0, hash)
  parts = ojSplit(q, "&")
  for each part in parts
    if part <> "" then
      eq = ojIndexOf(part, "=")
      if eq < 0 then
        k = ojUrlDecode(part)
        v = ""
      else
        k = ojUrlDecode(ojMid(part, 0, eq))
        v = ojUrlDecode(ojMid(part, eq + 1, Len(part) - eq - 1))
      end if
      if k <> "" then out.AddReplace(k, v)
    end if
  end for
  return out
end function

function ojQueryGet(q, name)
  if q = invalid then return ""
  target = LCase(ojStr(name))
  for each k in q
    if LCase(ojStr(k)) = target then return ojStr(q[k])
  end for
  return ""
end function

function ojParseItems(data)
  out = []
  if data = invalid then return out
  t = type(data)
  if t = "roArray" then return data
  if t = "roAssociativeArray" then
    items = data["Items"]
    if items <> invalid and type(items) = "roArray" then return items
  end if
  return out
end function

function ojItemType(item)
  if item = invalid then return ""
  return ojStr(ojField(item, "Type", ""))
end function

function ojItemMediaSource(item)
  if item = invalid then return invalid
  sources = ojField(item, "MediaSources", invalid)
  if sources <> invalid and type(sources) = "roArray" and sources.Count() > 0 then
    return sources[0]
  end if
  return invalid
end function

function ojUserData(item)
  if item = invalid then return invalid
  ud = ojField(item, "UserData", invalid)
  if ud <> invalid and type(ud) = "roAssociativeArray" then return ud
  return invalid
end function

function ojItemPlayed(item)
  ud = ojUserData(item)
  if ud = invalid then return false
  return ojBool(ojField(ud, "Played", false))
end function

function ojItemFavorite(item)
  ud = ojUserData(item)
  if ud = invalid then return false
  return ojBool(ojField(ud, "IsFavorite", false))
end function

function ojItemPositionTicks(item)
  ud = ojUserData(item)
  if ud = invalid then return 0&
  return ojField(ud, "PlaybackPositionTicks", 0&)
end function

function ojCompressSpace(s)
  t = ojTrim(ojStr(s))
  out = ""
  prevSpace = false
  for i = 0 to Len(t) - 1
    c = ojMid(t, i, 1)
    if c = " " or c = Chr(9) or c = Chr(10) or c = Chr(13) then
      if not prevSpace then out = out + " "
      prevSpace = true
    else
      out = out + c
      prevSpace = false
    end if
  end for
  return ojTrim(out)
end function

function ojSecondsFloatToTicks(seconds)
  s = ojNum(seconds, 0.0)
  if s < 0 then s = 0.0
  whole = Int(s)
  frac = s - whole
  return whole * 10000000& + Int(frac * 10000000.0)
end function

function ojItemSubtitle(item)
  t = ojItemType(item)
  if t = "Episode" then
    season = ojInt(ojField(item, "ParentIndexNumber", 0), 0)
    ep = ojInt(ojField(item, "IndexNumber", 0), 0)
    if season > 0 or ep > 0 then
      return "S" + ojStr(season) + " E" + ojStr(ep)
    end if
    series = ojStr(ojField(item, "SeriesName", ""))
    if series <> "" then return series
  end if
  year = ojField(item, "ProductionYear", invalid)
  if year <> invalid then return ojStr(year)
  return t
end function


' Type name that is the same for plain and boxed values (String / roString, etc.)
function ojType(v)
  pairs = [["ifString","String"],["ifBoolean","Boolean"],["ifInt","Integer"],["ifLongInt","LongInteger"],["ifFloat","Float"],["ifDouble","Double"],["ifArray","roArray"]]
  for each pair in pairs
    if GetInterface(v, pair[0]) <> invalid then return pair[1]
  end for
  return type(v)
end function

' The main app's looks, in its order: background, accent, text, muted, card,
' heading. ojApplyTheme swaps colors by value, so no color may have two roles.
function ojThemesUi()
  return [
    { "n": "System (dark)", "b": "OrphanJelly", "c": [&h111014FF, &hB9A7FFFF, &hF2EFF8FF, &hB3ACC4FF, &h1C1A24FF, &hE9D5FFFF] },
    { "n": "UwU Japanese", "b": "UwUFlix", "c": [&hFFF2F7FF, &hD6427AFF, &h3A2230FF, &h866273FF, &hFFFFFEFF, &hA82A5CFF] },
    { "n": "Mockflix", "b": "MOCKFLIX", "c": [&h050505FF, &hE50914FF, &hF5F5F5FF, &hA9A9A9FF, &h141414FF, &hFFFFFDFF] },
    { "n": "OrphanStyle", "b": "ORPHANFLIX", "c": [&h0B0B10FF, &h673AB7FF, &hF3EFFFFF, &hB0A8C8FF, &h1B1430FF, &hE9D5FFFF] },
    { "n": "Matrix Rain", "b": "THE ORPHANAGE", "c": [&h020603FF, &h22E06BFF, &hD6FFE1FF, &h7DB38DFF, &h07150BFF, &h85EEAEFF] },
    { "n": "Neon Grid", "b": "ORPHANGRID", "c": [&h04070FFF, &h22D3EEFF, &hE8FBFFFF, &h8FB0C2FF, &h0B1424FF, &h85E7F6FF] },
    { "n": "Mouse Plus", "b": "MOUSE+", "c": [&h0A1030FF, &h5B8CFFFF, &hF5F8FFFF, &hA7B4DAFF, &h161F4AFF, &hA5C0FFFF] },
    { "n": "Hoola", "b": "hoola", "c": [&h0B0C0FFF, &h1CE783FF, &hF4F6F8FF, &hA3A9B4FF, &h17191FFF, &h82F2BBFF] },
    { "n": "Maxxed", "b": "MAXXED", "c": [&h0B0618FF, &h9B5CFFFF, &hF6F1FFFF, &hB0A3CFFF, &h1A1036FF, &hC8A5FFFF] },
    { "n": "PrimeTime", "b": "primetime", "c": [&h0D1720FF, &h35B2F2FF, &hF2F7FAFF, &h9DB1C0FF, &h182634FF, &h90D5F8FF] },
    { "n": "Far Galaxy", "b": "FAR GALAXY", "c": [&h030306FF, &hFFD43BFF, &hFBF8ECFF, &hB1AD9CFF, &h12131AFF, &hFFE793FF] },
    { "n": "Hero Assembly", "b": "ASSEMBLE", "c": [&h0E0B10FF, &hE23B3BFF, &hFBF3EFFF, &hBCA6A4FF, &h1E171DFF, &hEF9393FF] },
    { "n": "Dark City", "b": "DARK CITY", "c": [&h090B0EFF, &hF0A92EFF, &hEEF1F4FF, &h9AA4AEFF, &h15191EFF, &hF7D08CFF] },
    { "n": "Wizard School", "b": "WIZARDRY", "c": [&h14080BFF, &hD9A441FF, &hFBF0DCFF, &hC3A892FF, &h271217FF, &hEACD96FF] },
    { "n": "Ring Quest", "b": "RING QUEST", "c": [&h0A100BFF, &hC9A24BFF, &hF3EEDCFF, &hA9B39BFF, &h182118FF, &hE1CC9CFF] }
  ]
end function

' Letters on the accent: white or the background's color, whichever is easier to read.
function ojInkOn(c)
  a = ojLight(c[1])
  b = ojLight(c[0])
  near = a / b
  if near < 1 then near = b / a
  if 1.05 / a >= near then return &hFFFFFFFF
  return c[0]
end function

function ojLight(c) as float
  total = 0.05
  weight = [0.2126, 0.7152, 0.0722]
  for i = 0 to 2
    total = total + weight[i] * (((c >> (24 - 8 * i)) and &hFF) / 255) ^ 2.2
  end for
  return total
end function

' Themes keep their number for good: the choice is stored as a number.
function ojMatrixTheme()
  return 4
end function

function ojLookValue(name, count) as integer
  reg = CreateObject("roRegistrySection", "ojLook")
  i = 0
  if reg.Exists(name) then i = Val(reg.Read(name), 10)
  if i < 0 or i >= count then i = 0
  return i
end function

sub ojSaveLook(name, value)
  reg = CreateObject("roRegistrySection", "ojLook")
  reg.Write(name, value.ToStr())
  reg.Flush()
end sub

function ojThemeIndex() as integer
  return ojLookValue("theme", ojThemesUi().Count())
end function

' amount is 1 for the next theme, -1 for the one before
sub ojChangeTheme(amount)
  count = ojThemesUi().Count()
  ojSaveLook("theme", (ojThemeIndex() + amount + count) mod count)
end sub

function ojRainNames()
  return ["Classic green", "Green and teal", "Cool mix", "Neon mix", "Full spectrum"]
end function

function ojRainIndex() as integer
  return ojLookValue("rain", ojRainNames().Count())
end function

sub ojChangeRain(amount)
  count = ojRainNames().Count()
  ojSaveLook("rain", (ojRainIndex() + amount + count) mod count)
end sub

function ojBackgroundImage()
  i = ojThemeIndex()
  name = "bg" + i.ToStr()
  if i = ojMatrixTheme() then name = name + "_" + ojRainIndex().ToStr()
  return "pkg:/images/" + name + ".jpg"
end function

' swaps any theme's colors in a view for the chosen theme's
sub ojApplyTheme(node)
  themes = ojThemesUi()
  cur = themes[ojThemeIndex()].c
  map = {}
  for each t in themes
    for i = 0 to 5
      map[t.c[i].ToStr()] = cur[i]
    end for
  end for
  white = &hFFFFFFFF
  grey = &hB5B0C4FF
  hint = &h918CA3FF
  map[white.ToStr()] = cur[2]
  map[grey.ToStr()] = cur[3]
  map[hint.ToStr()] = cur[3]
  posterBack = &h16213EFF
  map[posterBack.ToStr()] = cur[4]
  ojPaint(node, map)
  art = node.findNode("themeBg")
  if art <> invalid then art.uri = ojBackgroundImage()
  brand = node.findNode("brand")
  if brand <> invalid then
    brand.text = themes[ojThemeIndex()].b
    brand.color = cur[1]
  end if
end sub

sub ojPaint(node, map)
  for each f in ["color", "focusedColor"]
    if node.hasField(f) then
      c = node.getField(f)
      if c <> invalid then
        if map.DoesExist(c.ToStr()) then node.setField(f, map[c.ToStr()])
      end if
    end if
  end for
  for i = 0 to node.getChildCount() - 1
    ojPaint(node.getChild(i), map)
  end for
end sub

' Time of day, some seconds from now, in the viewer's own clock format.
function ojClock(offsetSec)
  dt = CreateObject("roDateTime")
  dt.FromSeconds(dt.AsSeconds() + Int(offsetSec))
  dt.ToLocalTime()
  h = dt.GetHours()
  mins = ojPad2(dt.GetMinutes())
  if CreateObject("roDeviceInfo").GetClockFormat() = "24h" then return ojStr(h) + ":" + mins
  suffix = " AM"
  if h >= 12 then suffix = " PM"
  h = h mod 12
  if h = 0 then h = 12
  return ojStr(h) + ":" + mins + suffix
end function

' A server message without its HTML tags. Link addresses are kept, since
' they cannot be opened on a TV.
function ojPlainText(html)
  text = ojStr(html)
  links = CreateObject("roRegex", "<a[^>]*href=[""']([^""']+)[""'][^>]*>(.*?)</a>", "is")
  for i = 1 to 5
    found = links.Match(text)
    if found.Count() < 3 then exit for
    text = text.Replace(found[0], found[2] + " (" + found[1] + ")")
  end for
  text = CreateObject("roRegex", "<[^>]*>", "s").ReplaceAll(text, " ")
  text = CreateObject("roRegex", "&nbsp;", "i").ReplaceAll(text, " ")
  text = CreateObject("roRegex", "&amp;", "i").ReplaceAll(text, "&")
  text = CreateObject("roRegex", "\s+", "").ReplaceAll(text, " ")
  return ojTrim(text)
end function
