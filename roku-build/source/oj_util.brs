' Shared utility helpers for the OrphanJelly Roku channel.

function ojLog(msg)
  print "OJ: " + ojStr(msg)
end function

function ojTrim(s)
  t = ojRawStr(s)
  n = Len(t)
  a = 0
  while a < n
    if Asc(Mid(t, a, 1)) <= 32 then
      a = a + 1
    else
      exit while
    end if
  end while
  b = n
  while b > a
    if Asc(Mid(t, b - 1, 1)) <= 32 then
      b = b - 1
    else
      exit while
    end if
  end while
  if b <= a then return ""
  return Mid(t, a, b - a)
end function

function ojRawStr(v)
  if v = invalid then return ""
  t = type(v)
  if t = "String" then return v
  if t = "Boolean" then
    if v then return "true" else return "false"
  end if
  if t = "Integer" or t = "LongInteger" or t = "Float" or t = "Double" then
    return Str(v)
  end if
  return ""
end function

function ojStr(v)
  if v = invalid then return ""
  t = type(v)
  if t = "String" then return v
  if t = "Boolean" then
    if v then return "true" else return "false"
  end if
  if t = "Integer" or t = "LongInteger" or t = "Float" or t = "Double" then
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
  t = type(v)
  if t = "Integer" or t = "LongInteger" or t = "Float" or t = "Double" then
    return Int(v)
  end if
  if t = "Boolean" then
    if v then return 1 else return 0
  end if
  s = ojTrim(ojStr(v))
  if s = "" then return def
  return Int(Val(s))
end function

function ojNum(v, def)
  if v = invalid then return def
  t = type(v)
  if t = "Integer" or t = "LongInteger" or t = "Float" or t = "Double" then
    return v
  end if
  s = ojTrim(ojStr(v))
  if s = "" then return def
  return Val(s)
end function

function ojBool(v)
  if v = invalid then return false
  t = type(v)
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
  m = Len(needle)
  if m = 0 then return startAt
  if startAt < 0 then startAt = 0
  if startAt + m > n then return -1
  for i = startAt to n - m
    if Mid(s, i, m) = needle then return i
  end for
  return -1
end function

function ojIndexOf(s, needle)
  return ojIndexOfFrom(s, needle, 0)
end function

function ojLastIndexOf(s, needle)
  if s = invalid or needle = invalid then return -1
  n = Len(s)
  m = Len(needle)
  if m = 0 then return n
  idx = -1
  i = 0
  while i + m <= n
    if Mid(s, i, m) = needle then idx = i
    i = i + 1
  end while
  return idx
end function

function ojStartsWith(s, prefix)
  s = ojStr(s)
  prefix = ojStr(prefix)
  if Len(s) < Len(prefix) then return false
  return Mid(s, 0, Len(prefix)) = prefix
end function

function ojEndsWith(s, suffix)
  s = ojStr(s)
  suffix = ojStr(suffix)
  n = Len(s)
  m = Len(suffix)
  if n < m then return false
  return Mid(s, n - m, m) = suffix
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
      out.Push(Mid(s, start, Len(s) - start))
      exit while
    end if
    out.Push(Mid(s, start, idx - start))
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
  return Mid(hexChars, idx, 1)
end function

function ojUrlEncode(s)
  s = ojStr(s)
  out = ""
  for i = 0 to Len(s) - 1
    c = Mid(s, i, 1)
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
    if Mid(hexChars, i, 1) = up then return i
  end for
  return -1
end function

function ojUrlDecode(s)
  s = ojStr(s)
  out = ""
  i = 0
  n = Len(s)
  while i < n
    c = Mid(s, i, 1)
    if c = "+" then
      out = out + " "
      i = i + 1
    else if c = "%" and i + 2 < n
      hi = ojHexNibble(Mid(s, i + 1, 1))
      lo = ojHexNibble(Mid(s, i + 2, 1))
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
    u = Mid(u, 0, Len(u) - 1)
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
  return Mid(u, 0, slash)
end function

function ojParseQuery(url)
  out = {}
  u = ojStr(url)
  qpos = ojIndexOf(u, "?")
  if qpos < 0 then return out
  q = Mid(u, qpos + 1, Len(u) - qpos - 1)
  hash = ojIndexOf(q, "#")
  if hash >= 0 then q = Mid(q, 0, hash)
  parts = ojSplit(q, "&")
  for each part in parts
    if part <> "" then
      eq = ojIndexOf(part, "=")
      if eq < 0 then
        k = ojUrlDecode(part)
        v = ""
      else
        k = ojUrlDecode(Mid(part, 0, eq))
        v = ojUrlDecode(Mid(part, eq + 1, Len(part) - eq - 1))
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
    c = Mid(t, i, 1)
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
