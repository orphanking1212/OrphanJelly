' Kids mode: the same rules as lib/core/kids.dart in the main app.

function ojKidsAges()
  return [
    { age: 0, label: "all ages (G, TV-G)" }
    { age: 7, label: "up to 7 (TV-Y7)" }
    { age: 10, label: "up to 10 (PG, TV-PG)" }
    { age: 13, label: "up to 13 (PG-13, 12)" }
    { age: 15, label: "up to 15 (TV-14, 15)" }
    { age: 17, label: "up to 17 (R, TV-MA)" }
  ]
end function

function ojLoadKids()
  sec = CreateObject("roRegistrySection", "OrphanJelly")
  k = {}
  k.on = ojStr(sec.Read("kidsOn")) = "1"
  k.age = ojInt(ojStr(sec.Read("kidsAge")), 10)
  k.unrated = ojStr(sec.Read("kidsUnrated")) = "1"
  k.pin = ojStr(sec.Read("kidsPin"))
  return k
end function

sub ojSaveKids(k)
  sec = CreateObject("roRegistrySection", "OrphanJelly")
  sec.Write("kidsOn", ojFlag(k.on))
  sec.Write("kidsAge", ojStr(k.age))
  sec.Write("kidsUnrated", ojFlag(k.unrated))
  sec.Write("kidsPin", ojStr(k.pin))
  sec.Flush()
end sub

function ojFlag(yes)
  if yes = true then return "1"
  return "0"
end function

function ojKnownAges()
  ages = {}
  rows = [
    [0, "G,TV-G,TV-Y,U,E,AL,A,L,T,ALL,ALL AGES,TP,ATP,APTA,TE,BTL"]
    [7, "TV-Y7,TV-Y7-FV"]
    [10, "PG,TV-PG,GP"]
    [13, "PG-13"]
    [14, "TV-14"]
    [15, "M"]
    [17, "MA,R,TV-MA"]
    [18, "NC-17,X,XX,XXX,AO,R18,R18+,X18+"]
  ]
  for each row in rows
    for each name in ojSplit(row[1], ",")
      ages[name] = row[0]
    end for
  end for
  return ages
end function

' the age a rating is meant for, or -1 when it says nothing
function ojRatingAge(rating, ages)
  r = UCase(ojTrim(ojStr(rating)))
  if r = "" then return -1
  if ages.DoesExist(r) then return ages[r]
  r = CreateObject("roRegex", "^(FSK|[A-Z]{2})[-: /]+", "").Replace(r, "")
  if ages.DoesExist(r) then return ages[r]
  hit = CreateObject("roRegex", "^[A-Z]{0,4}[- ]?(\d{1,2})[A-Z+]{0,3}$", "").Match(r)
  if hit.Count() > 1 then return ojInt(hit[1], -1)
  return -1
end function

function ojIsGroup(item)
  t = ojStr(ojField(item, "Type", ""))
  return t = "BoxSet" or t = "Playlist"
end function

function ojIsJudged(item)
  if item = invalid or type(item) <> "roAssociativeArray" then return false
  if ojStr(ojField(item, "Id", "")) = "" then return false
  t = "," + ojStr(ojField(item, "Type", "")) + ","
  if t = ",," then return false
  return ojIndexOf(",Movie,Series,Season,Episode,Video,MusicVideo,Trailer,Program,Recording,TvChannel,BoxSet,Playlist,", t) >= 0
end function

' the strictest of the title's own rating and its show's, which episodes
' rarely repeat
function ojKidsAllows(item, kids, shows, ages, keepGroups)
  if not ojIsJudged(item) then return true
  age = ojRatingAge(ojField(item, "OfficialRating", ""), ages)
  series = ojStr(ojField(item, "SeriesId", ""))
  if series <> "" then
    other = ojRatingAge(ojField(shows, series, ""), ages)
    if other > age then age = other
  end if
  if age < 0 then return kids.unrated or (keepGroups and ojIsGroup(item))
  return age <= kids.age
end function

' short lists ask for more, so that hidden titles leave no gaps
function ojKidsLimit(url)
  hit = CreateObject("roRegex", "[?&]limit=(\d+)", "i").Match(url)
  if hit.Count() < 2 then return 0
  n = ojInt(hit[1], 0)
  if n > 20 then return 0
  return n
end function

function ojKidsUrl(url, limit)
  return CreateObject("roRegex", "([?&]limit=)\d+", "i").Replace(url, "\1" + ojStr(limit * 6))
end function

' where the server's own address ends, or "" when this is no list of titles
function ojKidsServer(url)
  for each part in ["/Items", "/Shows/"]
    at = ojIndexOf(url, part)
    if at > 0 then return ojMid(url, 0, at)
  end for
  return ""
end function

' what is left of an answer in kids mode; "" when it was one hidden title
function ojKidsFilter(body, url, headers, kids, limit)
  data = ojParseJson(body)
  if data = invalid then return body
  list = invalid
  if type(data) = "roArray" then
    list = data
  else if type(data) = "roAssociativeArray" and type(ojField(data, "Items", invalid)) = "roArray" then
    list = ojField(data, "Items", invalid)
  end if
  some = list
  if some = invalid then some = [data]
  wanted = {}
  ids = []
  any = false
  for each item in some
    if ojIsJudged(item) then
      any = true
      series = ojStr(ojField(item, "SeriesId", ""))
      if series <> "" and not wanted.DoesExist(series) then
        wanted[series] = true
        ids.Push(series)
      end if
    end if
  end for
  if not any then return body
  shows = {}
  at = 0
  while at < ids.Count()
    part = ""
    for i = at to at + 49
      if i < ids.Count() then part = part + ids[i] + ","
    end for
    at = at + 50
    found = ojHttpRequest("GET", ojKidsServer(url) + "/Items?ids=" + ojMid(part, 0, Len(part) - 1), headers, "", 15000)
    for each show in ojParseItems(ojParseJson(ojStr(ojField(found, "body", ""))))
      shows[ojStr(ojField(show, "Id", ""))] = ojStr(ojField(show, "OfficialRating", ""))
    end for
  end while
  ages = ojKnownAges()
  keepGroups = ojIndexOf(LCase(url), "includeitemtypes=boxset%2cplaylist") >= 0
  if list = invalid then
    if ojKidsAllows(data, kids, shows, ages, keepGroups) then return body
    return ""
  end if
  kept = []
  for each item in list
    if ojKidsAllows(item, kids, shows, ages, keepGroups) and (limit = 0 or kept.Count() < limit) then kept.Push(item)
  end for
  return FormatJson({ "Items": kept })
end function

' ---- the PIN window. The screen that opens it has a sub onPin(step, text).

sub ojAskPin(step, title, message)
  dlg = CreateObject("roSGNode", "StandardPinPadDialog")
  dlg.title = title
  dlg.message = [message]
  dlg.buttons = ["Cancel"]
  dlg.textEditBox.maxTextLength = 4
  dlg.textEditBox.secureMode = true
  dlg.observeField("pin", "ojPinTyped")
  ojShowPinDialog(dlg, step)
end sub

sub ojAskPassword(step, title, message)
  dlg = CreateObject("roSGNode", "StandardKeyboardDialog")
  dlg.title = title
  dlg.message = [message]
  dlg.buttons = ["Done", "Cancel"]
  dlg.textEditBox.maxTextLength = 200
  dlg.textEditBox.secureMode = true
  ojShowPinDialog(dlg, step)
end sub

sub ojAskButtons(step, title, message, buttons)
  dlg = CreateObject("roSGNode", "StandardMessageDialog")
  dlg.title = title
  dlg.message = [message]
  dlg.buttons = buttons
  ojShowPinDialog(dlg, step)
end sub

sub ojShowPinDialog(dlg, step)
  m.pinStep = step
  m.pinText = ""
  dlg.observeField("buttonSelected", "ojPinButton")
  dlg.observeField("wasClosed", "ojPinClosed")
  m.pinDialog = dlg
  m.top.getScene().dialog = dlg
end sub

sub ojPinTyped()
  if m.pinDialog = invalid then return
  if Len(ojStr(m.pinDialog.pin)) < 4 then return
  m.pinText = ojStr(m.pinDialog.pin)
  m.pinDialog.close = true
end sub

sub ojPinButton()
  dlg = m.pinDialog
  if dlg = invalid then return
  choice = ojStr(dlg.buttons[dlg.buttonSelected])
  if choice = "Done" then
    m.pinText = ojStr(dlg.textEditBox.text)
  else if choice <> "Cancel" then
    m.pinText = choice
  end if
  dlg.close = true
end sub

sub ojPinClosed()
  if m.pinDialog = invalid then return
  m.pinDialog = invalid
  if m.pinText <> "" then onPin(m.pinStep, m.pinText)
end sub
