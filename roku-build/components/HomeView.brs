sub init()
  m.nav = m.top.findNode("nav")
  m.rows = m.top.findNode("rows")
  m.grid = m.top.findNode("grid")
  m.header = m.top.findNode("header")
  m.status = m.top.findNode("status")
  m.userInfo = m.top.findNode("userInfo")
  m.hint = m.top.findNode("hint")
  m.sess = invalid
  m.entries = []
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
  m.rows.observeField("rowItemSelected", "onRowSelected")
  m.grid.observeField("itemSelected", "onGridSelected")
  m.top.observeField("activate", "onActivate")
end sub

function sessionKey(sess)
  if sess = invalid then return ""
  return ojStr(ojField(sess, "server", "")) + "|" + ojStr(ojField(sess, "userId", "")) + "|" + ojStr(ojField(sess, "token", ""))
end function

sub onActivate()
  payload = m.top.activate
  if payload = invalid then payload = {}
  doRefresh = true
  if ojField(payload, "refresh", true) = false then doRefresh = false
  sess = ojLoadSession()
  if not ojIsLoggedIn(sess) then
    ev = {}
    ev.action = "signedOut"
    m.top.viewEvent = ev
    return
  end if
  key = sessionKey(sess)
  if key <> m.sessionKey then
    m.sessionKey = key
    m.viewsLoaded = false
    m.loadingViews = false
    m.libs = []
    m.entries = []
    m.currentSection = 0
    m.homeResults = {}
    m.homePending = 0
  end if
  m.sess = sess
  m.userInfo.text = ojStr(ojField(sess, "userName", "")) + " · " + ojStr(ojField(sess, "server", ""))

  if m.entries.Count() = 0 then buildDefaultEntries()
  updateSeerrTab()
  m.nav.setFocus(true)
  m.inContent = false

  if not m.viewsLoaded and not m.loadingViews then
    loadLibraryViews()
  end if

  if not doRefresh then
    return
  end if

  if m.currentSection < 0 or m.currentSection >= m.entries.Count() then m.currentSection = 0
  loadSection(m.entries[m.currentSection])
end sub

function seerrTab()
  return { "kind": "seerr", "title": "Movie Orphanage" }
end function

' Without a Seerr server Movie Orphanage has nothing to do, so it stays away
' until one is connected in Settings.
sub updateSeerrTab()
  has = false
  for each e in m.entries
    if e.kind = "seerr" then has = true
  end for
  want = ojSeerrConnected(ojLoadSeerr())
  if want = has then return
  cursor = ojClampInt(m.nav.itemFocused, 0, m.entries.Count() - 1)
  entries = []
  at = 0
  for i = 0 to m.entries.Count() - 1
    e = m.entries[i]
    if e.kind <> "seerr" then
      if i = cursor then at = entries.Count()
      entries.Push(e)
      if e.kind = "search" and want then entries.Push(seerrTab())
    end if
  end for
  m.entries = entries
  refreshNav()
  m.nav.jumpToItem = at
end sub

sub buildDefaultEntries()
  m.entries = []
  e0 = {}
  e0.kind = "home"
  e0.title = "Stream"
  m.entries.Push(e0)
  e1 = {}
  e1.kind = "favorites"
  e1.title = "Favorites"
  m.entries.Push(e1)
  e2 = {}
  e2.kind = "search"
  e2.title = "Search"
  m.entries.Push(e2)
  if ojSeerrConnected(ojLoadSeerr()) then m.entries.Push(seerrTab())
  m.entries.Push({ "kind": "sync", "title": "SyncPlay" })
  m.entries.Push({ "kind": "universe", "title": "Multiverse" })
  e3 = {}
  e3.kind = "settings"
  e3.title = "Settings"
  m.entries.Push(e3)
  refreshNav()
  m.nav.jumpToItem = 0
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
  for each lib in items
    ct = LCase(ojStr(ojField(lib, "CollectionType", "")))
    if ct <> "music" and ct <> "books" then
      m.libs.Push(lib)
    end if
  end for
  oldEntries = m.entries
  oldSection = -1
  if m.currentSection >= 0 and m.currentSection < oldEntries.Count() then
    oldSection = m.currentSection
  end if
  oldKind = ""
  oldId = ""
  if oldSection >= 0 then
    oldKind = ojStr(ojField(oldEntries[oldSection], "kind", ""))
    oldId = ojStr(ojField(oldEntries[oldSection], "id", ""))
  end if
  ' The tab under the cursor keeps the cursor when libraries are added.
  at = ojClampInt(m.nav.itemFocused, 0, oldEntries.Count() - 1)
  onKind = ojStr(ojField(oldEntries[at], "kind", ""))
  onId = ojStr(ojField(oldEntries[at], "id", ""))
  newEntries = []
  for each e in oldEntries
    k = ojStr(ojField(e, "kind", ""))
    if k = "home" or k = "favorites" then newEntries.Push(e)
  end for
  for each lib in m.libs
    e = {}
    e.kind = "library"
    e.id = ojStr(ojField(lib, "Id", ""))
    e.title = ojStr(ojField(lib, "Name", "Library"))
    e.collectionType = LCase(ojStr(ojField(lib, "CollectionType", "")))
    newEntries.Push(e)
  end for
  for each e in oldEntries
    k = ojStr(ojField(e, "kind", ""))
    if k = "search" or k = "seerr" or k = "sync" or k = "universe" or k = "settings" then newEntries.Push(e)
  end for
  m.entries = newEntries
  newIndex = 0
  cursor = 0
  for i = 0 to m.entries.Count() - 1
    e = m.entries[i]
    if ojStr(ojField(e, "kind", "")) = oldKind and ojStr(ojField(e, "id", "")) = oldId then newIndex = i
    if ojStr(ojField(e, "kind", "")) = onKind and ojStr(ojField(e, "id", "")) = onId then cursor = i
  end for
  if oldKind = "library" and oldId = "" then newIndex = 0
  m.currentSection = newIndex
  refreshNav()
  m.nav.jumpToItem = cursor
end sub

sub refreshNav()
  root = CreateObject("roSGNode", "ContentNode")
  for each e in m.entries
    child = root.createChild("ContentNode")
    child.title = ojStr(ojField(e, "title", ""))
  end for
  m.nav.content = root
end sub

sub onNavSelected()
  idx = ojInt(m.nav.itemSelected, 0)
  if idx < 0 or idx >= m.entries.Count() then return
  e = m.entries[idx]
  kind = ojStr(ojField(e, "kind", ""))
  if kind = "search" then
    ev = {}
    ev.action = "search"
    m.top.viewEvent = ev
    return
  end if
  if kind = "universe" then
    m.top.viewEvent = { "action": "universe" }
    return
  end if
  if kind = "sync" then
    m.top.viewEvent = { "action": "sync" }
    return
  end if
  if kind = "seerr" then
    m.top.viewEvent = { "action": "seerr" }
    return
  end if
  if kind = "settings" then
    ev = {}
    ev.action = "settings"
    m.top.viewEvent = ev
    return
  end if
  m.currentSection = idx
  loadSection(e)
end sub

sub loadSection(e)
  if m.sess = invalid then return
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
    m.header.text = "Stream"
    loadHome(seq)
  else if kind = "favorites" then
    m.header.text = "Favorites"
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
  else if kind = "library" then
    m.header.text = ojStr(ojField(e, "title", "Library"))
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
  params3.AddReplace("limit", 16)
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
  root = CreateObject("roSGNode", "ContentNode")
  sizes = []
  heights = []
  rowDefs = []
  r = {}
  r.tag = "home_resume"
  r.title = "Continue Watching"
  rowDefs.Push(r)
  r2 = {}
  r2.tag = "home_nextup"
  r2.title = "Next Up"
  rowDefs.Push(r2)
  r3 = {}
  r3.tag = "home_latest"
  r3.title = "Recently Added"
  rowDefs.Push(r3)
  added = 0
  for each rd in rowDefs
    items = ojField(m.homeResults, ojStr(rd.tag), [])
    if items.Count() > 0 then
      row = root.createChild("ContentNode")
      row.title = ojStr(rd.title)
      tall = 135
      narrow = 240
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
        if shape.cardW < narrow then narrow = shape.cardW
      end for
      sizes.Push([narrow + 8, tall + 58])
      heights.Push(tall + 112)
      added = added + 1
    end if
  end for
  if added > 0 then
    m.rows.rowItemSize = sizes
    m.rows.rowHeights = heights
  end if
  if added = 0 then
    m.status.text = "Nothing here yet. Open a library from the menu or try Search."
    m.rows.visible = false
    m.grid.visible = false
    if m.top.visible and m.inContent then m.nav.setFocus(true)
    m.inContent = false
    return
  end if
  m.status.text = ""
  labels = []
  sizes = []
  spaces = []
  for i = 0 to added - 1
    labels.Push(true)
    sizes.Push([220, 370])
    spaces.Push([14, 0])
  end for
  m.rows.showRowLabel = labels
  m.rows.rowItemSize = sizes
  m.rows.rowItemSpacing = spaces
  m.rows.content = root
  m.grid.visible = false
  m.rows.visible = true
  m.rows.jumpToRowItem = [0, 0]
  keepFocus()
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
    m.nav.setFocus(true)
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
  if press and k = "down" and m.nav.hasFocus() then
    focusContent()
    if m.inContent then m.nav.jumpToItem = m.currentSection
    return true
  end if
  if press and k = "up" and m.inContent = true then
    m.inContent = false
    m.nav.setFocus(true)
    return true
  end if
  if press and k = "back" and m.allOpen = true then
    m.allOpen = false
    m.grid.visible = false
    m.rows.visible = true
    m.rows.setFocus(true)
    m.inContent = true
    return true
  end if
  if press and k = "back" and m.inContent = true then
    m.inContent = false
    m.nav.setFocus(true)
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
  row.title = "Browse"
  tile = row.createChild("ContentNode")
  tile.title = label
  tile.description = ojStr(m.libItems.Count()) + " titles"
  tile.addFields({ "posterUrl": "", "ojType": "All", "HDItemWidth": 148.0, "cardW": 140, "cardH": 210 })
  names = groups.Keys()
  names.Sort()
  for each g in names
    row = root.createChild("ContentNode")
    row.title = g
    for each it in groups[g]
      cardNode(row, it)
    end for
  end for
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
