sub init()
  m.searchBar = m.top.findNode("searchBar")
  m.grid = m.top.findNode("grid")
  m.status = m.top.findNode("status")
  m.sess = invalid
  m.query = ""
  m.seerrMode = false
  m.universeMode = false
  m.universes = invalid
  m.drill = invalid
  m.tree = m.top.findNode("tree")
  m.tabs = m.top.findNode("tabs")
  m.tabs.observeField("itemSelected", "onTab")
  m.config = invalid
  m.lastUniverse = ""
  m.toGrid = false
  m.oldTasks = []
  m.results = []
  m.inGrid = false
  m.mode = ""
  m.dlg = invalid
  m.tasks = []
  m.reqSeq = 0
  m.typing = m.top.findNode("typing")
  m.keys = m.top.findNode("keys")
  m.keys.observeField("text", "onTyping")
  m.ideas = []
  m.top.findNode("ideas").observeField("itemSelected", "onIdea")
  m.top.findNode("typingButtons").observeField("itemSelected", "onTypingButton")
  m.index = invalid
  m.indexKey = ""
  m.askSeq = 0
  m.searchBar.observeField("itemSelected", "onSearchSelected")
  m.grid.observeField("itemSelected", "onGridSelected")
  m.top.observeField("activate", "onActivate")
end sub

sub onActivate()
  again = m.top.activate
  if again <> invalid and again.resume = true then
    if m.grid.visible or m.tree.visible then
      if m.universeMode and m.drill <> invalid then
        m.tree.setFocus(true)
      else
        m.grid.setFocus(true)
      end if
    else
      focusBar()
    end if
    return
  end if
  sess = ojLoadSession()
  if not ojIsLoggedIn(sess) then
    emitBack()
    return
  end if
  m.sess = sess
  m.query = ""
  m.typing.visible = false
  ' Answers still on their way belong to the previous visit.
  m.oldTasks = m.tasks
  m.tasks = []
  m.toGrid = false
  payload = m.top.activate
  m.universeMode = (payload <> invalid and payload.universe = true)
  m.searchBar.visible = not m.universeMode
  m.seerrMode = (payload <> invalid and payload.seerr = true)
  m.tabs.visible = m.seerrMode
  if m.seerrMode then
    m.searchBar.visible = false
    root = CreateObject("roSGNode", "ContentNode")
    for each t in ["Discover", "Requests", "Trending", "Movies", "TV Shows", "Search"]
      root.createChild("ContentNode").title = t
    end for
    m.tabs.content = root
    m.tabs.jumpToItem = 0
  end if
  m.top.findNode("title").text = "Search"
  m.top.findNode("hint").text = "OK: details    Back: search box / menu"
  m.inGrid = false
  m.drill = invalid
  m.tree.visible = false
  m.grid.visible = false
  m.grid.content = invalid
  m.status.text = "Select the search box to find movies, shows and episodes."
  rebuildBar()
  focusBar()
  if not m.universeMode and not m.seerrMode then loadTitles()
  if m.universeMode then
    m.top.findNode("title").text = "Multiverse"
    m.top.findNode("hint").text = "OK: open    Back: universe list / menu"
    loadUniverses()
  end if
  if m.seerrMode then
    m.top.findNode("title").text = "Movie Orphanage"
    m.top.findNode("hint").text = "OK: request    Back: search box / menu"
    m.seerr = ojLoadSeerr()
    if ojSeerrConnected(m.seerr) then
      loadSeerr("/api/v1/discover/trending", {})
    else
      m.status.text = "Seerr is not connected. Connect it in Settings."
    end if
  end if
end sub

sub rebuildBar()
  root = CreateObject("roSGNode", "ContentNode")
  child = root.createChild("ContentNode")
  if m.query = "" then
    child.title = "Search: (press OK to type)"
  else
    child.title = "Search: " + m.query
  end if
  m.searchBar.content = root
end sub

sub onSearchSelected()
  openTyping()
end sub

' The keyboard of the library search. Titles that fit appear under it while
' typing; one press opens them.
sub openTyping()
  m.ideas = []
  root = CreateObject("roSGNode", "ContentNode")
  root.createChild("ContentNode").title = "Search"
  root.createChild("ContentNode").title = "Cancel"
  buttons = m.top.findNode("typingButtons")
  buttons.content = root
  buttons.jumpToItem = 0
  m.keys.text = m.query
  m.top.findNode("ideas").visible = false
  m.top.findNode("typingNote").text = "Titles appear here while you type. Small mistakes are fine."
  m.typing.visible = true
  m.keys.setFocus(true)
  onTyping()
end sub

sub closeTyping(text)
  m.typing.visible = false
  text = ojCompressSpace(ojStr(text))
  if text <> "" then
    m.query = text
    rebuildBar()
    focusBar()
    runSearch()
  else
    focusBar()
  end if
end sub

sub onIdea()
  i = m.top.findNode("ideas").itemSelected
  if i >= 0 and i < m.ideas.Count() then closeTyping(m.ideas[i])
end sub

sub onTypingButton()
  if m.top.findNode("typingButtons").itemSelected = 0 then
    closeTyping(m.keys.text)
  else
    closeTyping("")
  end if
end sub

' Up and Down between the keyboard, the titles and the buttons.
function typingKey(k) as boolean
  ideas = m.top.findNode("ideas")
  buttons = m.top.findNode("typingButtons")
  if k = "back" then
    closeTyping("")
  else if k = "down" and m.keys.isInFocusChain() then
    if ideas.visible then
      ideas.setFocus(true)
    else
      buttons.setFocus(true)
    end if
  else if k = "down" and ideas.hasFocus() then
    buttons.setFocus(true)
  else if k = "up" and buttons.hasFocus() and ideas.visible then
    ideas.setFocus(true)
  else if k = "up" and (buttons.hasFocus() or ideas.hasFocus()) then
    m.keys.setFocus(true)
  end if
  return true
end function

sub openKeyboard()
  dlg = CreateObject("roSGNode", "StandardKeyboardDialog")
  dlg.title = "Search"
  dlg.buttons = ["OK", "Cancel"]
  dlg.textEditBox.maxTextLength = 100
  dlg.textEditBox.text = m.query
  dlg.observeField("buttonSelected", "onKeyboardSelected")
  dlg.observeField("wasClosed", "onDialogClosed")
  m.dlg = dlg
  m.submitted = false
  m.top.getScene().dialog = dlg
end sub

sub onKeyboardSelected()
  if m.dlg = invalid then return
  if m.dlg.buttonSelected = 0 then
    txt = ojCompressSpace(m.dlg.textEditBox.text)
    if txt <> "" then
      m.query = txt
      m.submitted = true
    end if
  end if
  m.dlg.close = true
end sub

sub onDialogClosed()
  m.dlg = invalid
  rebuildBar()
  if m.inGrid then
    m.grid.setFocus(true)
  else
    focusBar()
  end if
  if m.submitted = true then
    m.submitted = false
    runSearch()
  end if
end sub

sub runSearch()
  if m.sess = invalid then return
  if m.seerrMode then
    m.toGrid = true
    loadSeerr("/api/v1/search", { "query": m.query })
    return
  end if
  m.status.text = "Searching for """ + m.query + """..."
  m.grid.visible = false
  params = {}
  params.AddReplace("userId", ojStr(ojField(m.sess, "userId", "")))
  params.AddReplace("searchTerm", m.query)
  params.AddReplace("recursive", "true")
  params.AddReplace("includeItemTypes", "Movie,Series,Episode,BoxSet")
  params.AddReplace("sortBy", "SortName")
  params.AddReplace("sortOrder", "Ascending")
  params.AddReplace("limit", 80)
  params.AddReplace("fields", "PrimaryImageAspectRatio,Overview")
  ' Titles come from the list kept here, which forgives mistakes; the server
  ' knows the episodes.
  m.hits = invalid
  m.served = invalid
  loadTitles()
  askTitles(m.query, true)
  startTask(ojApiRequest(m.sess, "GET", "/Items", params, invalid), "search")
end sub

' Every title of the library, kept ready for ten minutes.
sub loadTitles()
  k = ojLoadKids()
  key = m.sess.server + "|" + m.sess.userId + "|" + ojStr(k.on) + "|" + ojStr(k.age) + "|" + ojStr(k.unrated)
  if m.index <> invalid and key = m.indexKey and m.indexAge.TotalSeconds() < 600 then return
  if m.index <> invalid then
    m.index.unobserveField("found")
    m.index.control = "STOP"
  end if
  m.indexKey = key
  m.indexAge = CreateObject("roTimespan")
  params = { "userId": m.sess.userId, "recursive": "true", "includeItemTypes": "Movie,Series,BoxSet", "sortBy": "SortName", "fields": "Genres" }
  req = ojApiRequest(m.sess, "GET", "/Items", params, invalid)
  m.index = CreateObject("roSGNode", "SearchTask")
  m.index.url = req.url
  m.index.headers = req.headers
  m.index.observeField("found", "onFound")
  m.index.control = "RUN"
end sub

sub askTitles(text, full)
  m.askSeq = m.askSeq + 1
  m.index.query = { "text": text, "full": full, "seq": m.askSeq }
end sub

sub onTyping()
  if m.typing.visible = false or m.index = invalid then return
  text = ojCompressSpace(m.keys.text)
  if Len(text) < 2 then
    showIdeas([], "Titles appear here while you type. Small mistakes are fine.")
    return
  end if
  askTitles(text, false)
end sub

sub showIdeas(names, note)
  m.ideas = names
  bar = m.top.findNode("ideas")
  m.top.findNode("typingNote").text = note
  bar.visible = names.Count() > 0
  if names.Count() = 0 then return
  root = CreateObject("roSGNode", "ContentNode")
  for each name in names
    root.createChild("ContentNode").title = name
  end for
  bar.content = root
  bar.jumpToItem = 0
end sub

sub onFound()
  f = m.index.found
  if f = invalid then return
  if f.seq <> m.askSeq then return
  if f.full = true then
    m.hits = f
    showFound()
    return
  end if
  if m.typing.visible = false then return
  names = []
  for each it in f.items
    names.Push(ojStr(it.Name))
  end for
  if names.Count() > 0 then
    showIdeas(names, "")
  else
    showIdeas([], "Nothing like that yet. Keep typing.")
  end if
end sub

sub startTask(req, tag)
  m.reqSeq = m.reqSeq + 1
  reqId = tag + "-" + ojStr(m.reqSeq)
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
  known = false
  for each t in m.tasks
    if ojStr(t.reqId) = rid then
      known = true
    else
      remaining.Push(t)
    end if
  end for
  if not known then return
  m.tasks = remaining
  tag = ojStr(task.tag)
  if tag = "search" then handleSearch(task)
  if tag = "boxes" and m.universeMode then
    m.boxes = []
    m.lists = []
    m.queue = []
    m.waiting = {}
    m.failed = 0
    if task.ok = true then
      for each b in ojParseItems(ojParseJson(task.response))
        col = { "Id": ojStr(b.Id), "Name": ojStr(b.Name), "items": [] }
        if b.Type = "Playlist" then
          m.lists.Push(col)
        else
          m.boxes.Push(col)
        end if
        m.queue.Push(col)
      end for
    else
      m.failed = 1
    end if
    m.total = m.queue.Count()
    pumpQueue()
  end if
  if tag = "box" and m.universeMode and m.waiting <> invalid then
    col = m.waiting[rid]
    if col <> invalid then
      m.waiting.Delete(rid)
      if task.ok = true then
        col.items = playable(ojParseItems(ojParseJson(task.response)))
      else
        m.failed = m.failed + 1
      end if
      pumpQueue()
    end if
  end if
  if tag = "uniconfig" then
    data = invalid
    if task.ok = true then data = ojParseJson(task.response)
    m.config = invalid
    if data <> invalid then
      if data.CustomPrefs <> invalid then
        if data.CustomPrefs.config <> invalid then m.config = ParseJson(data.CustomPrefs.config)
      end if
    end if
    params = { "userId": ojStr(m.sess.userId), "recursive": "true", "includeItemTypes": "Movie,Series", "sortBy": "PremiereDate", "fields": "Studios,Genres,ProductionYear" }
    req = ojApiRequest(m.sess, "GET", "/Items", params, invalid)
    req.timeout = 90000
    startTask(req, "unitems")
  end if
  if tag = "unitems" and m.universeMode then
    if task.ok <> true then
      m.status.text = ojTaskError(task)
      return
    end if
    m.allItems = ojParseItems(ojParseJson(task.response))
    params = { "userId": ojStr(m.sess.userId), "recursive": "true", "includeItemTypes": "BoxSet,Playlist" }
    startTask(ojApiRequest(m.sess, "GET", "/Items", params, invalid), "boxes")
  end if
  if tag = "seerr" and m.seerrMode then handleSeerr(task)
  if tag = "requests" and m.seerrMode then handleRequests(task)
  if tag = "reqname" and m.seerrMode then handleName(task)
  if tag = "request" then
    if task.ok = true then
      m.status.text = "Request sent."
    else
      m.status.text = "Request failed: " + ojTaskError(task)
    end if
  end if
end sub

sub handleSearch(task)
  if task.ok <> true then
    if ojInt(task.status, 0) = 401 then
      ojClearSession()
      emitBack()
      return
    end if
  end if
  m.served = { "items": [], "error": "" }
  if task.ok = true then
    m.served.items = ojParseItems(ojParseJson(task.response))
  else
    m.served.error = ojTaskError(task)
  end if
  showFound()
end sub

' Both answers are in: the closest titles, then what only the server found.
sub showFound()
  if m.hits = invalid or m.served = invalid then return
  items = []
  known = {}
  for each it in m.hits.items
    items.Push(it)
    known[it.Id] = true
  end for
  rest = 0
  for each it in m.served.items
    if not known.DoesExist(it.Id) then
      items.Push(it)
      rest = rest + 1
    end if
  end for
  guessed = m.hits.items.Count() > 0 and m.hits.best < 72 and rest = 0
  root = CreateObject("roSGNode", "ContentNode")
  for each item in items
    c = root.createChild("ContentNode")
    fillItemNode(c, item)
  end for
  m.grid.content = root
  if items.Count() = 0 then
    m.status.text = "No results for """ + m.query + """."
    if m.served.error <> "" then m.status.text = m.served.error
    m.grid.visible = false
    focusBar()
    m.inGrid = false
  else
    m.status.text = ""
    if guessed then m.status.text = "Closest titles to """ + m.query + """"
    m.grid.visible = true
    take(m.grid)
    m.inGrid = true
  end if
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

sub onGridSelected()
  if m.universeMode then
    if m.drill = invalid then
      openUniverse(m.grid.itemSelected)
      return
    end if
  end if
  if m.seerrMode then
    askRequest()
    return
  end if
  root = m.grid.content
  if root = invalid then return
  idx = ojInt(m.grid.itemSelected, -1)
  itemNode = root.getChild(idx)
  if itemNode = invalid then return
  item = {}
  item.id = ojStr(itemNode.ojId)
  item.title = ojStr(itemNode.title)
  item.type = ojStr(itemNode.ojType)
  ev = {}
  ev.action = "details"
  ev.item = item
  m.top.viewEvent = ev
end sub

sub emitBack()
  ev = {}
  ev.action = "back"
  m.top.viewEvent = ev
end sub

function onKeyEvent(key as string, press as boolean) as boolean
  if not press then return false
  k = LCase(ojStr(key))
  if m.typing.visible = true then return typingKey(k)
  if m.seerrMode then
    if k = "down" and m.tabs.hasFocus() and m.grid.visible then
      m.inGrid = true
      m.grid.setFocus(true)
      return true
    end if
    if (k = "up" or k = "back") and m.grid.hasFocus() then
      m.inGrid = false
      m.tabs.setFocus(true)
      return true
    end if
  end if
  if m.universeMode and m.drill <> invalid and k <> "back" then return treeKey(k)
  if k = "back" then
    if m.universeMode then
      if m.drill <> invalid then
        showUniverses()
      else
        emitBack()
      end if
      return true
    end if
    if m.inGrid then
      m.inGrid = false
      focusBar()
      return true
    end if
    emitBack()
    return true
  end if
  return false
end function


sub loadSeerr(path, params)
  if not ojSeerrConnected(m.seerr) then return
  m.status.text = "Loading from Seerr..."
  startTask(ojSeerrRequest(m.seerr, "GET", path, params, invalid, 20000), "seerr")
end sub

sub handleSeerr(task)
  if task.ok <> true then
    m.status.text = "Seerr: " + ojTaskError(task)
    return
  end if
  data = ojParseJson(task.response)
  results = ojField(data, "results", [])
  m.results = []
  root = CreateObject("roSGNode", "ContentNode")
  for each r in results
    kind = ojStr(ojField(r, "mediaType", ""))
    if kind = "movie" or kind = "tv" then
      name = ojStr(ojField(r, "title", ojField(r, "name", "Untitled")))
      state = ojInt(ojField(ojField(r, "mediaInfo", {}), "status", 1), 1)
      note = "Movie"
      if kind = "tv" then note = "TV"
      year = Left(ojStr(ojField(r, "releaseDate", ojField(r, "firstAirDate", ""))), 4)
      if year <> "" then note = note + " · " + year
      c = root.createChild("ContentNode")
      c.addField("posterUrl", "string", false)
      c.title = name
      c.description = note
      if state > 1 then c.addFields({ "badge": state })
      poster = ojStr(ojField(r, "posterPath", ""))
      if poster <> "" then c.posterUrl = "https://image.tmdb.org/t/p/w342" + poster
      m.results.Push({ "id": ojInt(ojField(r, "id", 0), 0), "kind": kind, "name": name, "state": state })
    end if
  end for
  m.grid.content = root
  m.grid.visible = m.results.Count() > 0
  if m.grid.visible then
    m.status.text = ""
    ' Picking a tab keeps the focus on the bar; a typed search goes to results.
    if m.toGrid then
      m.inGrid = true
      take(m.grid)
    end if
  else
    m.status.text = "No results."
    m.inGrid = false
    focusBar()
  end if
  m.toGrid = false
end sub

sub askRequest()
  i = m.grid.itemSelected
  if i < 0 or i >= m.results.Count() then return
  m.picked = m.results[i]
  if m.picked.state = 5 or m.picked.state = 2 or m.picked.state = 3 then
    m.status.text = m.picked.name + " is already available or requested."
    return
  end if
  dlg = CreateObject("roSGNode", "StandardMessageDialog")
  dlg.title = "Request"
  dlg.message = ["Request " + m.picked.name + "?"]
  dlg.buttons = ["Request", "Cancel"]
  dlg.observeField("buttonSelected", "onRequestButton")
  dlg.observeField("wasClosed", "onDialogClosed")
  m.dlg = dlg
  m.top.getScene().dialog = dlg
end sub

sub onRequestButton()
  if m.dlg = invalid then return
  if m.dlg.buttonSelected = 0 then
    body = { "mediaType": m.picked.kind, "mediaId": m.picked.id }
    if m.picked.kind = "tv" then body["seasons"] = "all"
    startTask(ojSeerrRequest(m.seerr, "POST", "/api/v1/request", {}, body, 20000), "request")
  end if
  m.dlg.close = true
end sub

sub loadUniverses()
  m.drill = invalid
  m.status.text = "Building universes..."
  startTask(ojApiRequest(m.sess, "GET", "/DisplayPreferences/universes", { "userId": ojStr(m.sess.userId), "client": "universes" }, invalid), "uniconfig")
end sub

sub showUniverses()
  if m.universes = invalid then return
  m.drill = invalid
  m.tree.visible = false
  m.top.findNode("hint").text = "OK: open    Back: menu"
  root = CreateObject("roSGNode", "ContentNode")
  for each u in m.universes
    c = root.createChild("ContentNode")
    fillItemNode(c, u.items[0])
    c.title = u.name
    c.description = ojStr(u.items.Count()) + " titles"
  end for
  showGrid(root, m.universes.Count())
  m.grid.jumpToItem = lastUniverseIndex()
  m.top.findNode("title").text = "Multiverse"
end sub

sub openUniverse(i)
  if i < 0 or i >= m.universes.Count() then return
  m.drill = m.universes[i]
  m.lastUniverse = m.drill.name
  m.arc = 0
  m.col = 0
  ' small or SD screens start closer so titles stay readable
  if m.zoom = invalid then
    device = CreateObject("roDeviceInfo")
    size = device.GetDisplayProperties()
    m.zoom = 0
    if device.GetUIResolution().name = "SD" or Left(device.GetVideoMode(), 1) = "4" then m.zoom = 1
    if size <> invalid then
      if size.width > 0 and size.width < 80 then m.zoom = 1
    end if
  end if
  m.top.findNode("hint").text = "REW: zoom out   FF: zoom in   *: guide   OK: details   Back: universe list"
  m.guide = false
  m.grid.visible = false
  m.tree.visible = true
  m.top.findNode("title").text = m.drill.name
  drawTree()
  take(m.tree)
end sub

' tree diagram: a trunk with one colored branch per arc; zoom picks the size
sub drawTree()
  m.tree.removeChildrenIndex(m.tree.getChildCount(), 0)
  arcs = m.drill.arcs
  theme = ojThemesUi()[ojThemeIndex()].c
  colors = ["0xFF5D73FF", "0xFFB547FF", "0x4FD18BFF", "0x45C4F0FF", "0x9B82FFFF", "0xF47FD0FF"]
  z = [
    { "rows": 6, "w": 40, "h": 58, "row": 76, "step": 46, "n": 18 },
    { "rows": 3, "w": 90, "h": 131, "row": 152, "step": 108, "n": 8 },
    { "rows": 2, "w": 140, "h": 204, "row": 228, "step": 158, "n": 5 }
  ][m.zoom]
  top = 0
  if m.arc > z.rows - 1 then top = m.arc - z.rows + 1
  last = top + z.rows - 1
  if last > arcs.Count() - 1 then last = arcs.Count() - 1
  for r = top to last
    a = arcs[r]
    hue = colors[r mod 6]
    y = 224 + (r - top) * z.row
    mid = y + Int(z.h / 2)
    trunk = z.row
    if r = arcs.Count() - 1 then trunk = Int(z.h / 2)
    addBox(70, y, 8, trunk, theme[3])
    addBox(78, mid, 242, 5, hue)
    label = m.tree.createChild("Label")
    label.translation = [90, y]
    label.width = 220
    label.height = Int(z.h / 2)
    label.vertAlign = "bottom"
    label.font = "font:SmallestBoldSystemFont"
    label.color = theme[2]
    label.text = a.title + " (" + ojStr(a.items.Count()) + ")"
    first = 0
    if r = m.arc and m.col >= z.n then first = m.col - z.n + 1
    for i = first to first + z.n - 1
      if i >= a.items.Count() then exit for
      x = 320 + (i - first) * z.step
      if i > first then addBox(x - z.step + z.w, mid, z.step - z.w, 5, hue)
      if r = m.arc and i = m.col then addBox(x - 5, y - 3, z.w + 10, z.h + 10, theme[2])
      addBox(x - 2, y, z.w + 4, z.h + 4, hue)
      p = m.tree.createChild("Poster")
      p.translation = [x, y + 2]
      p.width = z.w
      p.height = z.h
      p.loadWidth = z.w
      p.loadHeight = z.h
      p.loadDisplayMode = "scaleToZoom"
      p.uri = ojItemPoster(m.sess, a.items[i])
    end for
  end for
  names = ["Play by release order", "Play by timeline order"]
  for i = 0 to 1
    x = 600 + i * 310
    fill = theme[3]
    if m.arc = -1 and m.col = i then fill = theme[1]
    addBox(x, 108, 296, 48, fill)
    button = m.tree.createChild("Label")
    button.translation = [x, 108]
    button.width = 296
    button.height = 48
    button.horizAlign = "center"
    button.vertAlign = "center"
    button.font = "font:SmallestBoldSystemFont"
    button.color = theme[0]
    if m.arc = -1 and m.col = i then button.color = ojInkOn(theme)
    button.text = names[i]
  end for
  if m.arc >= 0 then
    item = arcs[m.arc].items[m.col]
    m.status.text = arcs[m.arc].title + "  >  " + ojStr(item.Name) + "  " + ojStr(item.ProductionYear)
  else
    m.status.text = "OK starts at your first unwatched title"
  end if
  if m.guide then
    addBox(290, 250, 700, 340, theme[0])
    addBox(290, 250, 700, 6, theme[1])
    text = m.tree.createChild("Label")
    text.translation = [330, 280]
    text.width = 620
    text.height = 290
    text.wrap = true
    text.color = theme[2]
    text.font = "font:SmallSystemFont"
    text.text = "Getting around" + Chr(10) + Chr(10) + "Rewind: zoom out" + Chr(10) + "Fast forward: zoom in" + Chr(10) + "Instant replay: whole-tree view" + Chr(10) + "Up / Down: change arc" + Chr(10) + "Left / Right: move along an arc" + Chr(10) + "OK: details    Back: universe list" + Chr(10) + "*: close this guide"
  end if
end sub

sub addBox(x, y, w, h, hue)
  shape = m.tree.createChild("Rectangle")
  shape.translation = [x, y]
  shape.width = w
  shape.height = h
  shape.color = hue
end sub

sub playOrder(release)
  list = m.drill.items
  if release then list = m.drill.release
  queue = []
  for each it in list
    seen = false
    if it.UserData <> invalid then seen = it.UserData.Played = true
    if queue.Count() > 0 or not seen then queue.Push({ "id": it.Id, "type": it.Type })
  end for
  if queue.Count() = 0 then
    for each it in list
      queue.Push({ "id": it.Id, "type": it.Type })
    end for
  end if
  m.top.viewEvent = { "action": "play", "queue": queue }
end sub

function treeKey(k) as boolean
  arcs = m.drill.arcs
  if m.arc = -1 and k = "ok" then
    playOrder(m.col = 0)
    return true
  end if
  if m.arc = -1 and (k = "left" or k = "right") then
    m.col = 1 - m.col
    drawTree()
    return true
  end if
  if k = "rewind" or k = "fastforward" or k = "replay" or k = "options" then
    if k = "rewind" and m.zoom > 0 then m.zoom = m.zoom - 1
    if k = "fastforward" and m.zoom < 2 then m.zoom = m.zoom + 1
    if k = "replay" then m.zoom = 0
    if k = "options" then m.guide = not m.guide
  else if k = "up" and m.arc >= 0 then
    m.arc = m.arc - 1
    m.col = 0
  else if k = "down" and m.arc < arcs.Count() - 1 then
    m.arc = m.arc + 1
    m.col = 0
  else if k = "left" and m.col > 0 then
    m.col = m.col - 1
  else if k = "right" and m.col < arcs[m.arc].items.Count() - 1 then
    m.col = m.col + 1
  else if k = "ok" then
    item = arcs[m.arc].items[m.col]
    m.top.viewEvent = { "action": "details", "item": { "id": ojStr(item.Id), "title": ojStr(item.Name), "type": ojStr(item.Type) } }
    return true
  else
    return false
  end if
  drawTree()
  return true
end function

sub showGrid(root, count)
  m.grid.content = root
  m.grid.visible = count > 0
  m.inGrid = count > 0
  m.status.text = ""
  if count = 0 then m.status.text = "No universes matched your library."
  take(m.grid)
end sub

sub pumpQueue()
  ' four at a time: Roku drops requests when too many tasks run at once
  while m.queue.Count() > 0 and m.waiting.Count() < 4
    col = m.queue.Shift()
    params = { "userId": ojStr(m.sess.userId), "parentId": col.Id, "fields": "Studios,Genres,ProductionYear" }
    req = ojApiRequest(m.sess, "GET", "/Items", params, invalid)
    req.timeout = 45000
    startTask(req, "box")
    m.waiting["box-" + ojStr(m.reqSeq)] = col
  end while
  m.status.text = "Scanning collections and playlists: " + ojStr(m.total - m.queue.Count() - m.waiting.Count()) + " of " + ojStr(m.total)
  if m.queue.Count() = 0 and m.waiting.Count() = 0 then
    m.universes = ojGroupUniverses(m.allItems, m.config, m.boxes, m.lists)
    showUniverses()
    ' Straight to the tree; Back shows every universe.
    openUniverse(lastUniverseIndex())
    if m.failed > 0 then m.status.text = ojStr(m.failed) + " scan requests failed; reopen Multiverse to retry."
  end if
end sub

' movies and shows only; an episode counts as its show
function playable(found)
  out = []
  for each it in found
    if it.Type = "Movie" or it.Type = "Series" then
      out.Push(it)
    else if it.SeriesId <> invalid then
      for each show in m.allItems
        if show.Id = it.SeriesId then out.Push(show) : exit for
      end for
    end if
  end for
  return out
end function

sub focusBar()
  if m.seerrMode then
    take(m.tabs)
  else
    take(m.searchBar)
  end if
end sub

' Focus only while this screen is showing: loads can finish after leaving.
sub take(node)
  if m.top.visible then node.setFocus(true)
end sub

' The universe opened last, or the first one.
function lastUniverseIndex()
  for i = 0 to m.universes.Count() - 1
    if m.universes[i].name = m.lastUniverse then return i
  end for
  return 0
end function

sub onTab()
  if not ojSeerrConnected(m.seerr) then return
  m.pending = []
  m.toGrid = false
  i = m.tabs.itemSelected
  if i = 5 then
    openKeyboard()
  else if i = 1 then
    m.status.text = "Loading requests..."
    startTask(ojSeerrRequest(m.seerr, "GET", "/api/v1/request", { "take": "15", "sort": "added" }, invalid, 20000), "requests")
  else
    paths = ["trending", "", "trending", "movies", "tv"]
    loadSeerr("/api/v1/discover/" + paths[i], {})
  end if
end sub

sub handleRequests(task)
  data = invalid
  if task.ok = true then data = ojParseJson(task.response)
  if data = invalid then
    m.status.text = "Could not load requests."
    return
  end if
  m.pending = ojField(data, "results", [])
  m.results = []
  m.grid.content = CreateObject("roSGNode", "ContentNode")
  m.grid.visible = true
  m.status.text = ""
  nextName()
end sub

' requests carry only an id, so titles are fetched one at a time
sub nextName()
  if m.pending.Count() = 0 then return
  r = m.pending[0]
  startTask(ojSeerrRequest(m.seerr, "GET", "/api/v1/" + r.media.mediaType + "/" + r.media.tmdbId.ToStr(), {}, invalid, 20000), "reqname")
end sub

sub handleName(task)
  if m.pending.Count() = 0 then return
  r = m.pending.Shift()
  data = invalid
  if task.ok = true then data = ojParseJson(task.response)
  if data <> invalid then
    name = ojStr(ojField(data, "title", ojField(data, "name", "Untitled")))
    who = ""
    if r.requestedBy <> invalid then who = ojStr(r.requestedBy.displayName)
    c = m.grid.content.createChild("ContentNode")
    c.title = name
    c.description = who + " · " + Left(ojStr(r.createdAt), 10)
    c.addFields({ "posterUrl": "https://image.tmdb.org/t/p/w342" + ojStr(data.posterPath), "badge": r.media.status })
    m.results.Push({ "id": r.media.tmdbId, "kind": r.media.mediaType, "name": name, "state": r.media.status })
  end if
  nextName()
end sub
