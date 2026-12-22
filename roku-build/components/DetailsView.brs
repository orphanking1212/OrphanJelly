sub init()
  m.title = m.top.findNode("title")
  m.meta = m.top.findNode("meta")
  m.overview = m.top.findNode("overview")
  m.status = m.top.findNode("status")
  m.list = m.top.findNode("list")
  m.sess = invalid
  m.itemId = ""
  m.item = invalid
  m.seasons = []
  m.currentSeasonId = ""
  m.episodes = []
  m.actions = []
  m.tasks = []
  m.reqSeq = 0
  m.list.observeField("itemSelected", "onItemSelected")
  m.top.observeField("activate", "onActivate")
end sub

sub onActivate()
  payload = m.top.activate
  if payload = invalid then payload = {}
  item = ojField(payload, "item", invalid)
  if item = invalid then return
  sess = ojLoadSession()
  if not ojIsLoggedIn(sess) then
    emitBack()
    return
  end if
  m.sess = sess
  m.itemId = ojStr(ojField(item, "id", ""))
  m.item = invalid
  m.seasons = []
  m.currentSeasonId = ""
  m.episodes = []
  m.actions = []
  m.title.text = ojStr(ojField(item, "title", ""))
  m.meta.text = ""
  m.overview.text = ""
  m.status.text = "Loading details..."
  m.list.content = invalid
  m.list.visible = false
  fetchItem()
end sub

sub fetchItem()
  if m.itemId = "" then
    m.status.text = "Missing item id."
    return
  end if
  params = {}
  params.AddReplace("userId", ojStr(ojField(m.sess, "userId", "")))
  params.AddReplace("fields", "Overview,MediaSources,MediaStreams,Genres,People,ProductionYear,OfficialRating,RunTimeTicks,SeriesName,SeasonName,SeriesId,ParentIndexNumber,IndexNumber")
  req = ojApiRequest(m.sess, "GET", "/Items/" + m.itemId, params, invalid)
  startTask(req, "item")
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
  for each t in m.tasks
    if ojStr(t.reqId) <> rid then remaining.Push(t)
  end for
  m.tasks = remaining
  tag = ojStr(task.tag)
  if tag = "item" then
    handleItem(task)
  else if tag = "seasons" then
    handleSeasons(task)
  else if tag = "episodes" then
    handleEpisodes(task)
  else if tag = "children" then
    handleChildren(task)
  else if tag = "fav" then
    handleToggleDone(task, "Favorite")
  else if tag = "played" then
    handleToggleDone(task, "Played")
  else if tag = "nextup" then
    handleNextUp(task)
  end if
end sub

function handleUnauthorized(task) as boolean
  if ojInt(task.status, 0) = 401 then
    ojClearSession()
    emitBack()
    return true
  end if
  return false
end function

sub handleItem(task)
  if task.ok <> true then
    if handleUnauthorized(task) then return
    m.status.text = ojTaskError(task)
    return
  end if
  data = ojParseJson(task.response)
  if data = invalid or type(data) <> "roAssociativeArray" then
    m.status.text = "The server returned unexpected item data."
    return
  end if
  m.item = data
  m.itemId = ojStr(ojField(data, "Id", m.itemId))
  renderHeader(data)
  m.status.text = ""
  m.seasons = []
  m.episodes = []
  t = ojItemType(data)
  if t = "Series" then
    buildActionList(data)
    fetchSeasons(ojStr(ojField(data, "Id", "")))
  else if t = "Season" then
    buildActionList(data)
    fetchEpisodes("", ojStr(ojField(data, "Id", "")))
  else if t = "BoxSet" then
    buildActionList(data)
    fetchChildren(ojStr(ojField(data, "Id", "")))
  else
    buildActionList(data)
    rebuildList()
  end if
end sub

sub renderHeader(data)
  name = ojStr(ojField(data, "Name", "Untitled"))
  m.title.text = name
  parts = []
  t = ojItemType(data)
  if t <> "" then parts.Push(t)
  year = ojField(data, "ProductionYear", invalid)
  if year <> invalid then parts.Push(ojStr(year))
  rating = ojTrim(ojStr(ojField(data, "OfficialRating", "")))
  if rating <> "" then parts.Push(rating)
  genres = ojField(data, "Genres", invalid)
  if genres <> invalid and type(genres) = "roArray" and genres.Count() > 0 then
    parts.Push(ojStr(genres[0]))
  end if
  clicks = ojField(data, "RunTimeTicks", invalid)
  if clicks <> invalid and ojNum(clicks, 0) > 0 then
    mins = Int(ojNum(clicks, 0) / 600000000.0)
    if mins > 0 then parts.Push(ojStr(mins) + " min")
  end if
  if t = "Episode" then
    series = ojTrim(ojStr(ojField(data, "SeriesName", "")))
    if series <> "" then
      parts.Push(series)
      m.title.text = name
    end if
  end if
  metaText = ""
  for each p in parts
    if metaText <> "" then metaText = metaText + " · "
    metaText = metaText + ojStr(p)
  end for
  m.meta.text = metaText
  overview = ojTrim(ojStr(ojField(data, "Overview", "")))
  if overview = "" then overview = "No description available."
  m.overview.text = overview
end sub

sub buildActionList(data)
  m.actions = []
  t = ojItemType(data)
  posTicks = ojItemPositionTicks(data)
  posSec = Int(ojNum(posTicks, 0) / 10000000.0)
  if t = "Series" then
    addAction("Play Next Up", "nextup")
  else if t <> "Season" and t <> "BoxSet" then
    if posSec > 5 then
      addAction("Resume from " + ojFormatTime(posSec), "play")
      addAction("Play from beginning", "play0")
    else
      addAction("Play", "play0")
    end if
  end if
  if ojItemFavorite(data) then
    addAction("Remove from favorites", "fav")
  else
    addAction("Add to favorites", "fav")
  end if
  if ojItemPlayed(data) then
    addAction("Mark as unplayed", "played")
  else
    addAction("Mark as played", "played")
  end if
  addAction("Back", "back")
end sub

sub addAction(label, action)
  a = {}
  a.label = label
  a.action = action
  m.actions.Push(a)
end sub

sub fetchSeasons(seriesId)
  if seriesId = "" then
    rebuildList()
    return
  end if
  m.status.text = "Loading seasons..."
  params = {}
  params.AddReplace("userId", ojStr(ojField(m.sess, "userId", "")))
  params.AddReplace("fields", "Overview")
  req = ojApiRequest(m.sess, "GET", "/Shows/" + seriesId + "/Seasons", params, invalid)
  startTask(req, "seasons")
end sub

sub handleSeasons(task)
  if task.ok <> true then
    if handleUnauthorized(task) then return
    m.status.text = ojTaskError(task)
    rebuildList()
    return
  end if
  m.seasons = ojParseItems(ojParseJson(task.response))
  seriesId = ""
  if m.item <> invalid then seriesId = ojStr(ojField(m.item, "Id", ""))
  if m.seasons.Count() = 0 then
    m.status.text = ""
    rebuildList()
    return
  end if
  chosen = ""
  if m.currentSeasonId <> "" then
    for each s in m.seasons
      if ojStr(ojField(s, "Id", "")) = m.currentSeasonId then chosen = m.currentSeasonId
    end for
  end if
  if chosen = "" then chosen = ojStr(ojField(m.seasons[0], "Id", ""))
  m.currentSeasonId = chosen
  fetchEpisodes(seriesId, chosen)
end sub

sub fetchEpisodes(seriesId, seasonId)
  if seriesId = "" and m.item <> invalid and ojItemType(m.item) = "Series" then
    seriesId = ojStr(ojField(m.item, "Id", ""))
  end if
  if seriesId = "" then
    if m.item <> invalid and ojItemType(m.item) = "Season" then
      seriesId = ojStr(ojField(m.item, "SeriesId", ""))
    end if
  end if
  if seriesId = "" then
    rebuildList()
    return
  end if
  m.status.text = "Loading episodes..."
  params = {}
  params.AddReplace("userId", ojStr(ojField(m.sess, "userId", "")))
  if seasonId <> "" then params.AddReplace("seasonId", seasonId)
  params.AddReplace("fields", "Overview,PrimaryImageAspectRatio,MediaSources,MediaStreams")
  req = ojApiRequest(m.sess, "GET", "/Shows/" + seriesId + "/Episodes", params, invalid)
  startTask(req, "episodes")
end sub

sub handleEpisodes(task)
  if task.ok <> true then
    if handleUnauthorized(task) then return
    m.episodes = []
    m.status.text = ojTaskError(task)
    rebuildList()
    return
  end if
  m.episodes = ojParseItems(ojParseJson(task.response))
  m.status.text = ""
  rebuildList()
end sub

sub fetchChildren(parentId)
  if parentId = "" then
    rebuildList()
    return
  end if
  m.status.text = "Loading items..."
  params = {}
  params.AddReplace("userId", ojStr(ojField(m.sess, "userId", "")))
  params.AddReplace("parentId", parentId)
  params.AddReplace("recursive", "true")
  params.AddReplace("includeItemTypes", "Movie,Series")
  params.AddReplace("sortBy", "SortName")
  params.AddReplace("sortOrder", "Ascending")
  params.AddReplace("limit", 100)
  params.AddReplace("fields", "Overview,PrimaryImageAspectRatio")
  req = ojApiRequest(m.sess, "GET", "/Items", params, invalid)
  startTask(req, "children")
end sub

sub handleChildren(task)
  if task.ok <> true then
    if handleUnauthorized(task) then return
    m.episodes = []
    m.status.text = ojTaskError(task)
    rebuildList()
    return
  end if
  m.episodes = ojParseItems(ojParseJson(task.response))
  m.status.text = ""
  rebuildList()
end sub

sub handleToggleDone(task, what)
  if task.ok <> true then
    if handleUnauthorized(task) then return
    m.status.text = ojTaskError(task)
    return
  end if
  m.status.text = what + " updated."
  fetchItem()
end sub

sub handleNextUp(task)
  if task.ok <> true then
    if handleUnauthorized(task) then return
    m.status.text = ojTaskError(task)
    return
  end if
  items = ojParseItems(ojParseJson(task.response))
  if items.Count() = 0 then
    m.status.text = "No next up episode is available."
    return
  end if
  ep = items[0]
  startTicks = ojItemPositionTicks(ep)
  emitPlay(ojStr(ojField(ep, "Id", "")), ojStr(ojField(ep, "Name", "")), startTicks)
end sub

sub rebuildList()
  root = CreateObject("roSGNode", "ContentNode")
  for each a in m.actions
    c = root.createChild("ContentNode")
    ensureDetailFields(c)
    c.title = ojStr(a.label)
    c.ojKind = "action"
    c.ojAction = ojStr(a.action)
  end for
  t = ""
  if m.item <> invalid then t = ojItemType(m.item)
  if t = "Series" and m.seasons.Count() > 1 then
    for each s in m.seasons
      c = root.createChild("ContentNode")
      ensureDetailFields(c)
      sid = ojStr(ojField(s, "Id", ""))
      sn = ojStr(ojField(s, "Name", "Season"))
      label = "    " + sn
      if sid = m.currentSeasonId then label = "  ● " + sn
      c.title = label
      c.ojKind = "season"
      c.ojId = sid
    end for
  end if
  for each ep in m.episodes
    c = root.createChild("ContentNode")
    ensureDetailFields(c)
    label = ojItemSubtitle(ep)
    name = ojStr(ojField(ep, "Name", "Untitled"))
    if label <> "" then label = label + " · " + name else label = name
    posTicks = ojItemPositionTicks(ep)
    posSec = Int(ojNum(posTicks, 0) / 10000000.0)
    if posSec > 5 then label = label + "  (resume " + ojFormatTime(posSec) + ")"
    c.title = label
    c.ojKind = "episode"
    c.ojId = ojStr(ojField(ep, "Id", ""))
    c.ojTitle = name
    c.ojStartSec = posSec
  end for
  if root.getChildCount() = 0 then
    m.status.text = "Nothing to show here."
    m.list.content = invalid
    m.list.visible = false
    return
  end if
  m.list.content = root
  m.list.visible = true
  m.list.jumpToItem = 0
  m.list.setFocus(true)
end sub

sub ensureDetailFields(c)
  if not ojHasField(c, "ojKind") then c.addField("ojKind", "string", false)
  if not ojHasField(c, "ojAction") then c.addField("ojAction", "string", false)
  if not ojHasField(c, "ojId") then c.addField("ojId", "string", false)
  if not ojHasField(c, "ojTitle") then c.addField("ojTitle", "string", false)
  if not ojHasField(c, "ojStartSec") then c.addField("ojStartSec", "integer", false)
end sub

sub onItemSelected()
  root = m.list.content
  if root = invalid then return
  idx = ojInt(m.list.itemSelected, -1)
  node = root.getChild(idx)
  if node = invalid then return
  kind = ojStr(node.ojKind)
  if kind = "action" then
    handleAction(ojStr(node.ojAction))
  else if kind = "season" then
    m.currentSeasonId = ojStr(node.ojId)
    seriesId = ""
    if m.item <> invalid then seriesId = ojStr(ojField(m.item, "Id", ""))
    fetchEpisodes(seriesId, m.currentSeasonId)
  else if kind = "episode" then
    emitPlay(ojStr(node.ojId), ojStr(node.ojTitle), ojSecondsToTicks(ojInt(node.ojStartSec, 0)))
  end if
end sub

sub handleAction(action)
  if action = "play" then
    if m.item = invalid then return
    emitPlay(m.itemId, ojStr(ojField(m.item, "Name", "")), ojItemPositionTicks(m.item))
  else if action = "play0" then
    if m.item = invalid then return
    emitPlay(m.itemId, ojStr(ojField(m.item, "Name", "")), 0&)
  else if action = "fav" then
    toggleFavorite()
  else if action = "played" then
    togglePlayed()
  else if action = "nextup" then
    if m.item = invalid then return
    m.status.text = "Finding next up episode..."
    params = {}
    params.AddReplace("userId", ojStr(ojField(m.sess, "userId", "")))
    params.AddReplace("limit", 1)
    params.AddReplace("fields", "Overview")
    req = ojApiRequest(m.sess, "GET", "/Shows/" + m.itemId + "/NextUp", params, invalid)
    startTask(req, "nextup")
  else if action = "back" then
    emitBack()
  end if
end sub

sub toggleFavorite()
  if m.item = invalid then return
  uid = ojStr(ojField(m.sess, "userId", ""))
  if ojItemFavorite(m.item) then
    req = ojApiRequest(m.sess, "DELETE", "/Users/" + uid + "/FavoriteItems/" + m.itemId, invalid, invalid)
  else
    req = ojApiRequest(m.sess, "POST", "/Users/" + uid + "/FavoriteItems/" + m.itemId, invalid, invalid)
  end if
  m.status.text = "Updating favorite..."
  startTask(req, "fav")
end sub

sub togglePlayed()
  if m.item = invalid then return
  uid = ojStr(ojField(m.sess, "userId", ""))
  if ojItemPlayed(m.item) then
    req = ojApiRequest(m.sess, "DELETE", "/Users/" + uid + "/PlayedItems/" + m.itemId, invalid, invalid)
  else
    req = ojApiRequest(m.sess, "POST", "/Users/" + uid + "/PlayedItems/" + m.itemId, invalid, invalid)
  end if
  m.status.text = "Updating watched status..."
  startTask(req, "played")
end sub

sub emitPlay(itemId, title, startTicks)
  if itemId = "" then return
  ev = {}
  ev.action = "play"
  ev.itemId = itemId
  ev.title = title
  ev.startTicks = startTicks
  m.top.viewEvent = ev
end sub

sub emitBack()
  ev = {}
  ev.action = "back"
  m.top.viewEvent = ev
end sub

function onKeyEvent(key as string, press as boolean) as boolean
  k = LCase(ojStr(key))
  if press and k = "back" then
    emitBack()
    return true
  end if
  return false
end function
