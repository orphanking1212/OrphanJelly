sub init()
  m.nav = m.top.findNode("nav")
  m.rows = m.top.findNode("rows")
  m.grid = m.top.findNode("grid")
  m.subs = m.top.findNode("subs")
  m.status = m.top.findNode("status")
  m.hint = m.top.findNode("hint")
  m.sess = invalid
  m.entries = []
  m.tabs = []
  m.open = "stream"
  m.libs = []
  m.viewsLoaded = false
  m.loadingViews = false
  m.homeResults = {}
  m.homePending = 0
  m.currentSection = 0
  m.inContent = false
  m.allOpen = false
  m.reqSeq = 0
  m.sectionSeq = 0
  m.tasks = []
  m.sessionKey = ""
  m.orders = {}
  m.lastVisit = CreateObject("roTimespan")

  m.rows.itemSize = [1200, 304]
  m.rows.rowItemSize = [[148, 268], [148, 268], [148, 268]]
  m.rows.rowItemSpacing = [[6, 0], [6, 0], [6, 0]]
  m.rows.rowLabelOffset = [[4, 10], [4, 10], [4, 10]]
  m.rows.itemSpacing = [0, 0]
  m.rows.drawFocusFeedback = false
  m.rows.showRowLabel = [true, true, true]
  m.rows.rowLabelFont = "font:SmallBoldSystemFont"
  m.rows.rowLabelColor = "0xFFFFFFFF"
  m.rows.numRows = 3
  m.rows.variableWidthItems = [true, true, true]
  m.rows.vertFocusAnimationStyle = "fixedFocus"
  m.rows.rowFocusAnimationStyle = "floatingFocus"

  m.nav.observeField("itemSelected", "onNavSelected")
  m.nav.observeField("itemFocused", "paintProfile")
  m.nav.observeField("focusedChild", "paintProfile")
  m.subs.observeField("itemSelected", "onSubSelected")
  m.rows.observeField("rowItemSelected", "onRowSelected")
  m.grid.observeField("itemSelected", "onGridSelected")
  m.top.observeField("activate", "onActivate")
end sub

function sessionKey(sess)
  if sess = invalid then return ""
  k = ojLoadKids()
  return ojStr(ojField(sess, "server", "")) + "|" + ojStr(ojField(sess, "userId", "")) + "|" + ojStr(ojField(sess, "token", "")) + "|" + ojStr(k.on) + "|" + ojStr(k.age) + "|" + ojStr(k.unrated)
end function

sub onActivate()
  payload = m.top.activate
  if payload = invalid then payload = {}
  doRefresh = ojField(payload, "refresh", true) <> false
  sess = ojLoadSession()
  if not ojIsLoggedIn(sess) then
    m.top.viewEvent = { "action": "signedOut" }
    return
  end if
  ' Half an hour away counts as a new start: the titles get a new order.
  if m.lastVisit.TotalSeconds() > 1800 then m.orders = {}
  m.lastVisit.Mark()
  m.kids = ojLoadKids()
  key = sessionKey(sess)
  if key <> m.sessionKey then
    m.sessionKey = key
    m.viewsLoaded = false
    m.loadingViews = false
    m.libs = []
    m.entries = [homeEntry(), favoritesEntry()]
    m.open = "stream"
    m.currentSection = 0
    m.homeResults = {}
    m.homePending = 0
    m.rows.visible = false
    m.grid.visible = false
    m.onTop = false
    doRefresh = true
    refreshSubs(0)
  end if
  m.sess = sess
  buildTabs()
  m.inContent = false
  focusMenu()

  if not m.viewsLoaded and not m.loadingViews then loadLibraryViews()
  if doRefresh then loadSection()
end sub

function homeEntry()
  return { "kind": "home", "title": "Home" }
end function

function favoritesEntry()
  return { "kind": "favorites", "title": "Favorites" }
end function

' The top bar. Without a Seerr server Movie Orphanage has nothing to do, so it
' stays away until one is connected in Settings.
sub buildTabs()
  t = [{ "kind": "stream", "title": "Stream" }]
  if not m.kids.on then t.Push({ "kind": "kids", "title": "Kids" })
  if not m.kids.on and ojSeerrConnected(ojLoadSeerr()) then t.Push({ "kind": "seerr", "title": "Movie Orphanage" })
  t.Push({ "kind": "universe", "title": "Multiverse" })
  t.Push({ "kind": "search", "title": "Search" })
  t.Push({ "kind": "sync", "title": "SyncPlay" })
  if not m.kids.on then t.Push({ "kind": "settings", "title": "Settings" })
  t.Push({ "kind": "profile", "title": "" })
  m.tabs = t
  root = CreateObject("roSGNode", "ContentNode")
  for each e in t
    root.createChild("ContentNode").title = e.title
  end for
  m.nav.content = root
  m.nav.openItem = openTab()
  m.nav.jumpToItem = openTab()
  paintProfile()
end sub

function openTab()
  for i = 0 to m.tabs.Count() - 1
    if m.tabs[i].kind = m.open then return i
  end for
  return 0
end function

' the round picture of whoever is watching
sub paintProfile()
  if m.kids = invalid then return
  c = ojThemesUi()[ojThemeIndex()].c
  ring = m.top.findNode("profileRing")
  ring.blendColor = c[2]
  ring.visible = m.nav.hasFocus() and m.nav.itemFocused = m.tabs.Count() - 1
  mark = m.top.findNode("profileMark")
  letter = m.top.findNode("profileLetter")
  if m.kids.on then
    mark.blendColor = "0xFBBF24FF"
    letter.color = "0x1F1300FF"
    letter.text = "K"
  else
    mark.blendColor = c[1]
    letter.color = ojInkOn(c)
    letter.text = UCase(Left(ojStr(m.sess.userName), 1))
    if letter.text = "" then letter.text = "?"
  end if
end sub

' the menu row the cursor belongs to when it is not on the titles
sub focusMenu()
  if m.onTop = true or m.open <> "stream" then
    m.nav.setFocus(true)
  else
    m.subs.setFocus(true)
  end if
end sub

sub loadLibraryViews()
  if m.sess = invalid then return
  m.loadingViews = true
  params = {}
  params.AddReplace("userId", ojStr(ojField(m.sess, "userId", "")))
  req = ojApiRequest(m.sess, "GET", "/UserViews", params, invalid)
  startTask(req, "views", -1)
end sub

sub onViewsLoaded(task)
  m.loadingViews = false
  if task.ok <> true then
    if ojInt(task.status, 0) = 401 then emitSignedOut()
    return
  end if
  m.viewsLoaded = true
  data = ojParseJson(task.response)
  items = ojParseItems(data)
  m.libs = []
  counts = {}
  for each lib in items
    ct = LCase(ojStr(ojField(lib, "CollectionType", "")))
    if ct <> "music" and ct <> "books" then
      m.libs.Push({ "kind": "library", "id": ojStr(ojField(lib, "Id", "")), "title": ojStr(ojField(lib, "Name", "Library")), "collectionType": ct })
      counts[ct + "-"] = ojInt(counts[ct + "-"], 0) + 1
    end if
  end for
  ' Movies first, then shows. The only library of its kind is simply called
  ' Movies or TV Shows; several keep their own names.
  entries = [homeEntry()]
  for each want in ["movies", "tvshows", ""]
    for each lib in m.libs
      ct = lib.collectionType
      known = ct = "movies" or ct = "tvshows"
      if ct = want or (want = "" and not known) then
        if known and counts[ct + "-"] = 1 then
          lib.title = "Movies"
          if ct = "tvshows" then lib.title = "TV Shows"
        end if
        entries.Push(lib)
      end if
    end for
  end for
  entries.Push(favoritesEntry())
  ' What is open and what is under the cursor stay so when libraries arrive.
  at = ojClampInt(m.subs.itemFocused, 0, m.entries.Count() - 1)
  onEntry = m.entries[at]
  openEntry = m.entries[ojClampInt(m.currentSection, 0, m.entries.Count() - 1)]
  m.entries = entries
  cursor = 0
  m.currentSection = 0
  for i = 0 to entries.Count() - 1
    if sameEntry(entries[i], onEntry) then cursor = i
    if sameEntry(entries[i], openEntry) then m.currentSection = i
  end for
  refreshSubs(cursor)
end sub

function sameEntry(a, b)
  return a.kind = b.kind and ojStr(a.id) = ojStr(b.id)
end function

sub refreshSubs(cursor)
  root = CreateObject("roSGNode", "ContentNode")
  for each e in m.entries
    root.createChild("ContentNode").title = ojStr(e.title)
  end for
  m.subs.content = root
  m.subs.openItem = m.currentSection
  m.subs.jumpToItem = cursor
end sub

sub onNavSelected()
  idx = ojInt(m.nav.itemSelected, 0)
  if idx < 0 or idx >= m.tabs.Count() then return
  kind = m.tabs[idx].kind
  if kind = "stream" or kind = "kids" then
    m.open = kind
    m.nav.openItem = idx
    loadSection()
  else
    m.top.viewEvent = { "action": kind }
  end if
end sub

sub onSubSelected()
  idx = ojInt(m.subs.itemSelected, 0)
  if idx < 0 or idx >= m.entries.Count() then return
  m.currentSection = idx
  m.subs.openItem = idx
  loadSection()
end sub

function kidsLabel()
  for each a in ojKidsAges()
    if a.age = m.kids.age then
      if Left(a.label, 6) = "up to " then return "kids " + a.label
      return a.label
    end if
  end for
  return "kids"
end function

sub loadSection()
  if m.sess = invalid then return
  e = { "kind": "kids", "title": "Kids" }
  if m.open = "stream" then e = m.entries[ojClampInt(m.currentSection, 0, m.entries.Count() - 1)]
  m.subs.visible = m.open = "stream"
  note = m.top.findNode("kidsNote")
  note.visible = m.open = "kids"
  note.text = "Titles for " + kidsLabel() + ". The Kids profile shows only these."
  ' The libraries may have failed to load, e.g. when the TV woke up before its network did.
  if not m.viewsLoaded and not m.loadingViews then loadLibraryViews()
  m.allOpen = false
  m.sectionSeq = m.sectionSeq + 1
  seq = m.sectionSeq
  kind = ojStr(ojField(e, "kind", ""))
  m.rows.visible = false
  m.grid.visible = false
  m.status.text = "Loading..."
  if kind = "home" then
    loadHome(seq)
  else if kind = "favorites" then
    params = {}
    params.AddReplace("userId", ojStr(ojField(m.sess, "userId", "")))
    params.AddReplace("recursive", "true")
    params.AddReplace("filters", "IsFavorite")
    params.AddReplace("includeItemTypes", "Movie,Series,Episode,BoxSet")
    params.AddReplace("sortBy", "SortName")
    params.AddReplace("sortOrder", "Ascending")
    params.AddReplace("limit", 120)
    params.AddReplace("fields", "PrimaryImageAspectRatio,Overview")
    req = ojApiRequest(m.sess, "GET", "/Items", params, invalid)
    startTask(req, "grid", seq)
  else if kind = "kids" then
    params = { "userId": ojStr(m.sess.userId), "recursive": "true", "includeItemTypes": "Movie,Series", "sortBy": "SortName", "sortOrder": "Ascending", "limit": 3000 }
    req = ojApiRequest(m.sess, "GET", "/Items", params, invalid)
    req.timeout = 60000
    req.forKids = true
    startTask(req, "kidslist", seq)
  else if kind = "library" then
    loadLibrary(ojStr(ojField(e, "id", "")), ojStr(ojField(e, "collectionType", "")), seq)
  end if
end sub

sub loadHome(seq)
  m.homeResults = {}
  m.homePending = 3
  uid = ojStr(ojField(m.sess, "userId", ""))
  params = {}
  params.AddReplace("userId", uid)
  params.AddReplace("recursive", "true")
  params.AddReplace("filters", "IsResumable")
  params.AddReplace("mediaTypes", "Video")
  params.AddReplace("includeItemTypes", "Movie,Episode")
  params.AddReplace("sortBy", "DatePlayed")
  params.AddReplace("sortOrder", "Descending")
  params.AddReplace("limit", 12)
  params.AddReplace("fields", "PrimaryImageAspectRatio,Overview")
  startTask(ojApiRequest(m.sess, "GET", "/Items", params, invalid), "home_resume", seq)

  params2 = {}
  params2.AddReplace("userId", uid)
  params2.AddReplace("limit", 12)
  params2.AddReplace("fields", "PrimaryImageAspectRatio,Overview")
  startTask(ojApiRequest(m.sess, "GET", "/Shows/NextUp", params2, invalid), "home_nextup", seq)

  params3 = {}
  params3.AddReplace("userId", uid)
  params3.AddReplace("limit", 48)
  params3.AddReplace("fields", "PrimaryImageAspectRatio,Overview")
  startTask(ojApiRequest(m.sess, "GET", "/Items/Latest", params3, invalid), "home_latest", seq)
end sub

sub loadLibrary(libId, collectionType, seq)
  params = {}
  params.AddReplace("userId", ojStr(ojField(m.sess, "userId", "")))
  params.AddReplace("parentId", libId)
  params.AddReplace("sortBy", "SortName")
  params.AddReplace("sortOrder", "Ascending")
  params.AddReplace("limit", 3000)
  params.AddReplace("fields", "Genres")
  if collectionType = "movies" then
    params.AddReplace("recursive", "true")
    params.AddReplace("includeItemTypes", "Movie")
  else if collectionType = "tvshows" then
    params.AddReplace("recursive", "true")
    params.AddReplace("includeItemTypes", "Series")
  else if collectionType = "boxsets" then
    params.AddReplace("recursive", "true")
    params.AddReplace("includeItemTypes", "BoxSet")
  else
    params.AddReplace("recursive", "true")
    params.AddReplace("includeItemTypes", "Movie,Series,BoxSet")
  end if
  req = ojApiRequest(m.sess, "GET", "/Items", params, invalid)
  req.timeout = 60000
  m.libKind = collectionType
  startTask(req, "lib", seq)
end sub

sub startTask(req, tag, seq)
  m.reqSeq = m.reqSeq + 1
  reqId = tag + "|" + ojStr(seq) + "|" + ojStr(m.reqSeq)
  task = CreateObject("roSGNode", "ApiTask")
  task.tag = tag
  task.reqId = reqId
  task.method = ojStr(ojField(req, "method", "GET"))
  task.url = ojStr(ojField(req, "url", ""))
  h = ojField(req, "headers", invalid)
  if h = invalid then h = {}
  task.headers = h
  task.body = ojStr(ojField(req, "body", ""))
  task.timeout = ojInt(ojField(req, "timeout", 15000), 15000)
  task.forKids = req.forKids = true
  task.afterSave = true
  task.flush = (tag = "home_resume")
  task.observeField("done", "onTaskDone")
  m.tasks.Push(task)
  task.control = "RUN"
end sub

sub onTaskDone(ev)
  task = ev.getRoSGNode()
  if task = invalid then return
  rid = ojStr(task.reqId)
  remaining = []
  for each t in m.tasks
    if ojStr(t.reqId) <> rid then remaining.Push(t)
  end for
  m.tasks = remaining
  parts = ojSplit(rid, "|")
  seq = -1
  if parts.Count() >= 2 then seq = ojInt(parts[1], -1)
  if seq >= 0 and seq <> m.sectionSeq then return
  tag = ojStr(task.tag)
  if tag = "views" then
    onViewsLoaded(task)
  else if tag = "home_resume" or tag = "home_nextup" or tag = "home_latest" then
    onHomeRow(task, tag)
  else if Left(tag, 4) = "rec_" then
    onRecommended(task, tag)
  else if tag = "kidslist" then
    onKidsList(task)
  else if tag = "lib" then
    onLibrary(task, seq)
  else if tag = "boxgenre" then
    onBoxGenre(task, rid, seq)
  else if tag = "grid" then
    onGridLoaded(task)
  end if
end sub

sub onHomeRow(task, tag)
  if task.ok <> true then
    if ojInt(task.status, 0) = 401 then
      emitSignedOut()
      return
    end if
    items = []
  else
    items = ojParseItems(ojParseJson(task.response))
  end if
  m.homeResults.AddReplace(tag, items)
  m.homePending = m.homePending - 1
  if m.homePending <= 0 then buildHomeRows()
end sub

sub buildHomeRows()
  m.rows.content = CreateObject("roSGNode", "ContentNode")
  m.homeHeights = []
  m.homeEmpty = true
  addHomeRow("Continue Watching", m.homeResults["home_resume"])
  addHomeRow("Next Up", m.homeResults["home_nextup"])
  addHomeRow("Recently Added", ojFirst(ojShuffled(m.homeResults["home_latest"], m.orders, "latest"), 16))
  loadRecommended()
end sub

' One more line of titles under the others.
sub addHomeRow(title, items)
  if items = invalid then return
  if items.Count() = 0 then return
  row = CreateObject("roSGNode", "ContentNode")
  row.title = title
  tall = 135
  for each item in items
    c = row.createChild("ContentNode")
    fillItemNode(c, item)
    shape = { "HDItemWidth": 148.0, "cardW": 140, "cardH": 210, "progress": 0.0 }
    if item.Type = "Episode" then
      shape.HDItemWidth = 248.0
      shape.cardW = 240
      shape.cardH = 135
      c.posterUrl = ojImageUrl(m.sess, item.Id, 500)
      c.title = ojStr(item.SeriesName)
      c.description = ojItemSubtitle(item) + "  ·  " + ojStr(item.Name)
    end if
    if item.UserData <> invalid then
      if item.UserData.PlayedPercentage <> invalid then shape.progress = item.UserData.PlayedPercentage
    end if
    c.addFields(shape)
    if shape.cardH > tall then tall = shape.cardH
  end for
  m.homeHeights.Push(tall + 112)
  labels = []
  sizes = []
  spaces = []
  offsets = []
  for each h in m.homeHeights
    labels.Push(true)
    sizes.Push([220, 370])
    spaces.Push([14, 0])
    offsets.Push([4, 10])
  end for
  m.rows.rowHeights = m.homeHeights
  m.rows.showRowLabel = labels
  m.rows.rowItemSize = sizes
  m.rows.rowItemSpacing = spaces
  m.rows.rowLabelOffset = offsets
  m.rows.content.appendChild(row)
  if m.homeEmpty then
    m.homeEmpty = false
    m.status.text = ""
    m.grid.visible = false
    m.rows.visible = true
    m.rows.jumpToRowItem = [0, 0]
    keepFocus()
  end if
end sub

' Titles like the ones watched last, best first, filled up with the highest
' rated unwatched ones; and those like the very last one.
sub loadRecommended()
  m.rec = { "seeds": [], "names": {}, "like": [], "best": [], "left": 2 }
  uid = ojStr(m.sess.userId)
  params = { "userId": uid, "recursive": "true", "includeItemTypes": "Movie,Episode", "filters": "IsPlayed", "sortBy": "DatePlayed", "sortOrder": "Descending", "limit": 20 }
  startTask(ojApiRequest(m.sess, "GET", "/Items", params, invalid), "rec_seen", m.sectionSeq)
  params = { "userId": uid, "recursive": "true", "includeItemTypes": "Movie,Series", "filters": "IsUnplayed", "sortBy": "CommunityRating", "sortOrder": "Descending", "limit": 120, "fields": "PrimaryImageAspectRatio" }
  startTask(ojApiRequest(m.sess, "GET", "/Items", params, invalid), "rec_best", m.sectionSeq)
end sub

sub onRecommended(task, tag)
  r = m.rec
  if r = invalid then return
  r.left = r.left - 1
  items = []
  if task.ok = true then items = ojParseItems(ojParseJson(task.response))
  if tag = "rec_seen" then
    for each it in items
      id = ojStr(it.SeriesId)
      name = ojStr(it.SeriesName)
      if id = "" then
        id = ojStr(it.Id)
        name = ojStr(it.Name)
      end if
      if not r.names.DoesExist(id) then
        r.names[id] = name
        r.seeds.Push(id)
      end if
    end for
    ' The last one watched, and three others of the last twenty.
    others = []
    for i = 1 to r.seeds.Count() - 1
      others.Push({ "Id": r.seeds[i] })
    end for
    if r.seeds.Count() > 0 then r.seeds = [r.seeds[0]]
    for each o in ojFirst(ojShuffled(others, m.orders), 3)
      r.seeds.Push(o.Id)
    end for
    for i = 0 to 3
      if i < r.seeds.Count() then
        params = { "userId": ojStr(m.sess.userId), "limit": 30, "fields": "PrimaryImageAspectRatio" }
        startTask(ojApiRequest(m.sess, "GET", "/Items/" + r.seeds[i] + "/Similar", params, invalid), "rec_" + ojStr(i), m.sectionSeq)
        r.left = r.left + 1
      end if
    end for
  else if tag = "rec_best" then
    r.best = items
  else
    r.like[ojInt(ojMid(tag, 4, 1), 0)] = items
  end if
  if r.left <= 0 then showRecommended()
end sub

sub showRecommended()
  r = m.rec
  m.rec = invalid
  points = {}
  known = {}
  because = []
  for i = 0 to r.like.Count() - 1
    n = 0
    if r.like[i] <> invalid then
      for each it in r.like[i]
        if isFresh(it, r.names) then
          if not known.DoesExist(it.Id) then
            known[it.Id] = it
            points[it.Id] = 0
          end if
          points[it.Id] = points[it.Id] + 30 - n
          n = n + 1
          if i = 0 then because.Push(it)
        end if
      end for
    end if
  end for
  order = []
  for each id in points
    order.Push({ "id": id, "n": points[id] })
  end for
  order.SortBy("n", "r")
  list = []
  for each o in order
    if list.Count() < 36 then list.Push(known[o.id])
  end for
  list = ojFirst(ojShuffled(list, m.orders), 11)
  best = []
  for each it in r.best
    if isFresh(it, r.names) and not known.DoesExist(it.Id) then best.Push(it)
  end for
  list.Append(ojShuffled(best, m.orders))
  because = ojFirst(ojShuffled(because, m.orders, "because"), 12)
  addHomeRow("Recommended for You", ojShuffled(ojFirst(list, 16), m.orders, "for you"))
  if because.Count() >= 3 then addHomeRow("Because You Watched " + r.names[r.seeds[0]], because)
  if m.homeEmpty then
    m.status.text = "Nothing here yet. Open a library from the menu or try Search."
    m.rows.visible = false
    m.grid.visible = false
    if m.top.visible and m.inContent then focusMenu()
    m.inContent = false
  end if
end sub

function isFresh(it, seen)
  t = ojStr(it.Type)
  if t <> "Movie" and t <> "Series" then return false
  if seen.DoesExist(it.Id) then return false
  if it.UserData <> invalid then
    if it.UserData.Played = true then return false
    if ojNum(it.UserData.PlaybackPositionTicks, 0) > 0 then return false
  end if
  return true
end function

sub onKidsList(task)
  if task.ok <> true then
    m.status.text = ojTaskError(task)
    return
  end if
  items = ojParseItems(ojParseJson(task.response))
  if items.Count() = 0 then
    m.status.text = "Nothing here for " + kidsLabel() + ". Change the age in Settings > Kids profile."
    m.inContent = false
    if m.top.visible then focusMenu()
    return
  end if
  root = CreateObject("roSGNode", "ContentNode")
  items = ojShuffled(items, m.orders)
  for each part in [["Movies", "Movie"], ["TV Shows", "Series"]]
    row = CreateObject("roSGNode", "ContentNode")
    row.title = part[0]
    for each it in items
      if ojStr(it.Type) = part[1] then cardNode(row, it)
    end for
    if row.getChildCount() > 0 then root.appendChild(row)
  end for
  m.status.text = ""
  showCardRows(root)
end sub

sub onGridLoaded(task)
  if task.ok <> true then
    if ojInt(task.status, 0) = 401 then
      emitSignedOut()
      return
    end if
    m.status.text = ojTaskError(task)
    return
  end if
  items = ojParseItems(ojParseJson(task.response))
  root = CreateObject("roSGNode", "ContentNode")
  for each item in items
    c = root.createChild("ContentNode")
    fillItemNode(c, item)
  end for
  m.grid.translation = [190, 170]
  m.grid.numColumns = 4
  m.grid.itemSize = [220, 370]
  m.grid.itemSpacing = [12, 12]
  m.grid.content = root
  if items.Count() = 0 then
    m.status.text = "No titles found here yet."
  else
    m.status.text = ""
  end if
  m.rows.visible = false
  m.grid.visible = true
  keepFocus()
end sub

sub fillItemNode(c, item)
  if item = invalid then return
  if not ojHasField(c, "posterUrl") then c.addField("posterUrl", "string", false)
  if not ojHasField(c, "ojId") then c.addField("ojId", "string", false)
  if not ojHasField(c, "ojType") then c.addField("ojType", "string", false)
  c.title = ojStr(ojField(item, "Name", "Untitled"))
  c.description = ojItemSubtitle(item)
  c.posterUrl = ojItemPoster(m.sess, item)
  c.ojId = ojStr(ojField(item, "Id", ""))
  c.ojType = ojStr(ojField(item, "Type", ""))
end sub

function contentCount(node)
  c = node.content
  if c = invalid then return 0
  return c.getChildCount()
end function

' New content arrived. Stay where the viewer is, and never take the focus
' from another screen.
sub keepFocus()
  if m.top.visible and m.inContent then focusContent()
end sub

sub focusContent()
  if m.grid.visible and contentCount(m.grid) > 0 then
    m.grid.setFocus(true)
    m.inContent = true
  else if m.rows.visible and contentCount(m.rows) > 0 then
    m.rows.setFocus(true)
    m.inContent = true
  else
    focusMenu()
    m.inContent = false
  end if
end sub

sub onRowSelected()
  sel = m.rows.rowItemSelected
  if sel = invalid then return
  if type(sel) <> "roArray" then return
  if sel.Count() < 2 then return
  root = m.rows.content
  if root = invalid then return
  row = root.getChild(ojInt(sel[0], 0))
  if row = invalid then return
  item = row.getChild(ojInt(sel[1], 0))
  if item = invalid then return
  if item.ojType = "All" then
    showAll()
    return
  end if
  openDetails(item)
end sub

sub onGridSelected()
  root = m.grid.content
  if root = invalid then return
  idx = ojInt(m.grid.itemSelected, -1)
  item = root.getChild(idx)
  if item = invalid then return
  openDetails(item)
end sub

sub openDetails(itemNode)
  item = {}
  item.id = ojStr(itemNode.ojId)
  item.title = ojStr(itemNode.title)
  item.type = ojStr(itemNode.ojType)
  ev = {}
  ev.action = "details"
  ev.item = item
  m.top.viewEvent = ev
end sub

sub emitSignedOut()
  ojClearSession()
  ev = {}
  ev.action = "signedOut"
  m.top.viewEvent = ev
end sub

function onKeyEvent(key as string, press as boolean) as boolean
  k = LCase(ojStr(key))
  if not press then return false
  if k = "down" and m.nav.hasFocus() then
    m.onTop = false
    m.nav.jumpToItem = openTab()
    if m.open = "stream" then
      m.subs.setFocus(true)
    else
      focusContent()
    end if
    return true
  end if
  if m.subs.hasFocus() then
    if k = "down" then
      focusContent()
      if m.inContent then m.subs.jumpToItem = m.currentSection
      return true
    else if k = "up" or k = "back" then
      m.onTop = true
      m.subs.jumpToItem = m.currentSection
      m.nav.setFocus(true)
      return true
    end if
  end if
  if k = "back" and m.allOpen = true and m.inContent = true then
    m.allOpen = false
    m.grid.visible = false
    m.rows.visible = true
    m.rows.setFocus(true)
    m.inContent = true
    return true
  end if
  if (k = "up" or k = "back") and m.inContent = true then
    m.inContent = false
    focusMenu()
    return true
  end if
  return false
end function

sub onLibrary(task, seq)
  if task.ok <> true then
    m.status.text = ojTaskError(task)
    return
  end if
  m.libItems = ojParseItems(ojParseJson(task.response))
  m.boxQueue = []
  m.boxWait = {}
  ' collections often carry no genre, so borrow the commonest one inside
  if m.libKind = "boxsets" then
    for each it in m.libItems
      if it.Genres = invalid then
        m.boxQueue.Push(it)
      else if it.Genres.Count() = 0 then
        m.boxQueue.Push(it)
      end if
    end for
  end if
  pumpBoxes(seq)
end sub

sub pumpBoxes(seq)
  while m.boxQueue.Count() > 0 and m.boxWait.Count() < 4
    box_ = m.boxQueue.Shift()
    params = { "userId": ojStr(m.sess.userId), "parentId": box_.Id, "fields": "Genres" }
    startTask(ojApiRequest(m.sess, "GET", "/Items", params, invalid), "boxgenre", seq)
    m.boxWait["boxgenre|" + ojStr(seq) + "|" + ojStr(m.reqSeq)] = box_
  end while
  if m.boxWait.Count() = 0 then
    buildGenreRows()
  else
    m.status.text = "Sorting collections by genre, " + ojStr(m.boxQueue.Count() + m.boxWait.Count()) + " left..."
  end if
end sub

sub onBoxGenre(task, rid, seq)
  target = m.boxWait[rid]
  if target = invalid then return
  m.boxWait.Delete(rid)
  if task.ok = true then
    counts = {}
    best = ""
    top = 0
    for each child in ojParseItems(ojParseJson(task.response))
      if child.Genres <> invalid then
        for each g in child.Genres
          n = 1
          if counts[g] <> invalid then n = counts[g] + 1
          counts[g] = n
          if n > top then
            top = n
            best = g
          end if
        end for
      end if
    end for
    if best <> "" then target.Genres = [best]
  end if
  pumpBoxes(seq)
end sub

function cardNode(row, item)
  c = row.createChild("ContentNode")
  fillItemNode(c, item)
  c.addFields({ "HDItemWidth": 148.0, "cardW": 140, "cardH": 210 })
  return c
end function

sub buildGenreRows()
  m.status.text = ""
  if m.libItems.Count() = 0 then
    m.status.text = "No titles found here yet."
    return
  end if
  groups = {}
  groups.SetModeCaseSensitive()
  for each it in m.libItems
    g = "Other"
    if it.Genres <> invalid then
      if it.Genres.Count() > 0 then g = it.Genres[0]
    end if
    if not groups.DoesExist(g) then groups[g] = []
    groups[g].Push(it)
  end for
  label = "All Collections"
  if m.libKind = "movies" then label = "All Movies"
  if m.libKind = "tvshows" then label = "All Shows"
  root = CreateObject("roSGNode", "ContentNode")
  row = root.createChild("ContentNode")
  row.title = label
  tile = row.createChild("ContentNode")
  tile.title = "All titles"
  tile.description = ojStr(m.libItems.Count()) + " titles"
  tile.addFields({ "posterUrl": "", "ojType": "All", "HDItemWidth": 148.0, "cardW": 140, "cardH": 210 })
  for each it in ojFirst(ojShuffled(m.libItems, m.orders, "all"), 20)
    cardNode(row, it)
  end for
  names = groups.Keys()
  names.Sort()
  for each g in names
    row = root.createChild("ContentNode")
    row.title = g
    for each it in ojShuffled(groups[g], m.orders, g)
      cardNode(row, it)
    end for
  end for
  showCardRows(root)
end sub

' rows of upright cards, all the same size
sub showCardRows(root)
  sizes = []
  heights = []
  gaps = []
  offsets = []
  labels = []
  for i = 0 to root.getChildCount() - 1
    sizes.Push([148, 268])
    heights.Push(322)
    gaps.Push([6, 0])
    offsets.Push([4, 10])
    labels.Push(true)
  end for
  m.rows.rowItemSize = sizes
  m.rows.rowHeights = heights
  m.rows.rowItemSpacing = gaps
  m.rows.rowLabelOffset = offsets
  m.rows.showRowLabel = labels
  m.rows.content = root
  m.grid.visible = false
  m.rows.visible = true
  keepFocus()
end sub

' every title at once: two rows of seven
sub showAll()
  root = CreateObject("roSGNode", "ContentNode")
  for each it in m.libItems
    c = root.createChild("ContentNode")
    fillItemNode(c, it)
    c.addFields({ "cardW": 136, "cardH": 204 })
  end for
  m.grid.translation = [56, 164]
  m.grid.numColumns = 7
  m.grid.numRows = 2
  m.grid.itemSize = [144, 260]
  m.grid.itemSpacing = [26, 4]
  m.grid.content = root
  m.rows.visible = false
  m.grid.visible = true
  m.allOpen = true
  m.grid.setFocus(true)
  m.inContent = true
end sub
