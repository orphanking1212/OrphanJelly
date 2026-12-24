sub init()
  m.title = m.top.findNode("title")
  m.meta = m.top.findNode("meta")
  m.overview = m.top.findNode("overview")
  m.status = m.top.findNode("status")
  m.list = m.top.findNode("list")
  m.hint = m.top.findNode("hint")
  m.sess = invalid
  m.itemId = ""
  m.item = invalid
  m.seasons = []
  m.currentSeasonId = ""
  m.episodes = []
  m.more = []
  m.actions = []
  m.tasks = []
  m.reqSeq = 0
  m.trail = []
  m.found = []
  m.focusAt = 0
  m.pickKind = ""
  m.subLanguage = ""
  m.subTries = 0
  m.subFor = ""
  m.subTimer = CreateObject("roSGNode", "Timer")
  m.subTimer.duration = 3
  m.subTimer.repeat = true
  m.subTimer.observeField("fire", "onSubTimer")
  clearPicks()
  m.list.observeField("itemSelected", "onItemSelected")
  m.top.observeField("activate", "onActivate")
end sub

' Choices made before playback. Empty means the server's default.
sub clearPicks()
  m.tracks = invalid
  m.tracksFor = ""
  m.pickSource = ""
  m.pickAudio = invalid
  m.pickSubtitle = invalid
  m.pickQuality = 0
end sub

sub onActivate()
  m.list.focusBitmapBlendColor = ojThemesUi()[ojThemeIndex()].c[1]
  payload = m.top.activate
  if payload = invalid then payload = {}
  if ojField(payload, "returning", false) = true and m.itemId <> "" then
    ' Back from the player: same page, with fresh watched state.
    if ojIsLoggedIn(m.sess) then
      m.pickKind = ""
      m.list.setFocus(true)
      fetchItem()
      return
    end if
  end if
  item = ojField(payload, "item", invalid)
  if item = invalid then return
  sess = ojLoadSession()
  if not ojIsLoggedIn(sess) then
    emitBack()
    return
  end if
  m.sess = sess
  m.trail = []
  m.itemId = ojStr(ojField(item, "id", ""))
  clearPage()
  m.title.text = ojStr(ojField(item, "title", ""))
  fetchItem()
end sub

sub clearPage()
  m.item = invalid
  m.seasons = []
  m.currentSeasonId = ""
  m.episodes = []
  m.more = []
  m.actions = []
  m.focusAt = 0
  m.pickKind = ""
  m.title.text = ""
  m.meta.text = ""
  m.top.findNode("art").uri = ""
  m.top.findNode("cast").text = ""
  chips = m.top.findNode("chips")
  chips.removeChildrenIndex(chips.getChildCount(), 0)
  m.top.findNode("backdrop").uri = ""
  m.overview.text = ""
  m.status.text = "Loading details..."
  m.list.content = invalid
  m.list.visible = false
end sub

' Opens another item on this page. Back returns to the one before it.
sub openItem(itemId)
  if itemId = "" then return
  m.trail.Push(m.itemId)
  m.itemId = itemId
  clearPage()
  fetchItem()
end sub

function goBackInTrail() as boolean
  if m.trail.Count() = 0 then return false
  m.itemId = m.trail.Pop()
  clearPage()
  fetchItem()
  return true
end function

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
  if Left(tag, 5) = "more " then
    if task.ok = true and tag = "more " + m.itemId then handleMore(task)
  else if tag = "item" then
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
  else if m.subFor = "" or m.subFor <> m.itemId then
    ' Subtitle answers for a page that was left.
    return
  else if tag = "me" then
    m.subLanguage = ojWantedSubtitleLanguage(ojParseJson(task.response))
    searchSubtitles()
  else if tag = "subsearch" then
    handleSubtitleSearch(task)
  else if tag = "subget" then
    handleSubtitleSaved(task)
  else if tag = "subcheck" then
    handleSubtitleCheck(task)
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
  if m.tracksFor <> m.itemId then
    clearPicks()
    m.tracksFor = m.itemId
    m.tracks = ojTracks(data, "")
  end if
  m.status.text = ""
  m.seasons = []
  m.episodes = []
  t = ojItemType(data)
  if (t = "Movie" or t = "Series") and m.more.Count() = 0 then
    params = { "userId": ojStr(m.sess.userId), "limit": 12, "fields": "Overview" }
    startTask(ojApiRequest(m.sess, "GET", "/Items/" + m.itemId + "/Similar", params, invalid), "more " + m.itemId)
  end if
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

function ojLength(ticks) as string
  mins = Int(ojNum(ticks, 0) / 600000000.0)
  if mins <= 0 then return ""
  if mins < 60 then return mins.ToStr() + "m"
  return Int(mins / 60).ToStr() + "h " + (mins mod 60).ToStr() + "m"
end function

sub renderHeader(data)
  name = ojStr(ojField(data, "Name", "Untitled"))
  kind = ojItemType(data)
  parts = []
  if kind = "Episode" then
    name = ojStr(data.SeriesName) + "  ·  " + name
    parts.Push("Season " + ojStr(data.ParentIndexNumber) + ", Episode " + ojStr(data.IndexNumber))
  end if
  m.title.text = name
  if data.ProductionYear <> invalid then parts.Push(data.ProductionYear.ToStr())
  if data.OfficialRating <> invalid then parts.Push(data.OfficialRating)
  if ojLength(data.RunTimeTicks) <> "" then parts.Push(ojLength(data.RunTimeTicks))
  if data.CommunityRating <> invalid then parts.Push("★ " + Left(data.CommunityRating.ToStr(), 3))
  m.meta.text = parts.Join("  ·  ")
  overview = ojTrim(ojStr(ojField(data, "Overview", "")))
  if overview = "" then overview = "No description available."
  m.overview.text = overview

  theme = ojThemesUi()[ojThemeIndex()].c
  chips = m.top.findNode("chips")
  chips.removeChildrenIndex(chips.getChildCount(), 0)
  x = 0
  if data.Genres <> invalid then
    for each g in data.Genres
      w = Len(g) * 11 + 30
      if x + w > 780 then exit for
      shape = chips.createChild("Rectangle")
      shape.translation = [x, 0]
      shape.width = w
      shape.height = 30
      shape.color = theme[4]
      text = chips.createChild("Label")
      text.translation = [x, 0]
      text.width = w
      text.height = 30
      text.horizAlign = "center"
      text.vertAlign = "center"
      text.font = "font:SmallestSystemFont"
      text.color = theme[2]
      text.text = g
      x = x + w + 10
    end for
  end if

  cast = []
  directors = []
  if data.People <> invalid then
    for each p in data.People
      if p.Type = "Actor" and cast.Count() < 6 then
        who = p.Name
        if ojStr(p.Role) <> "" then who = who + " (" + p.Role + ")"
        cast.Push(who)
      else if p.Type = "Director" and directors.Count() < 2 then
        directors.Push(p.Name)
      end if
    end for
  end if
  extra = []
  if cast.Count() > 0 then extra.Push("Cast: " + cast.Join(", "))
  info = []
  if directors.Count() > 0 then info.Push("Director: " + directors.Join(", "))
  if data.Studios <> invalid then
    if data.Studios.Count() > 0 then info.Push("Studio: " + data.Studios[0].Name)
  end if
  if info.Count() > 0 then extra.Push(info.Join("    "))
  m.top.findNode("cast").text = extra.Join(Chr(10))

  art = m.top.findNode("art")
  if kind = "Episode" then
    art.width = 350
    art.height = 197
    art.uri = ojImageUrl(m.sess, data.Id, 500)
  else
    art.width = 350
    art.height = 340
    art.uri = ojItemPoster(m.sess, data)
  end if
  m.top.findNode("backdrop").uri = ojMakeUrl(m.sess.server, "/Items/" + data.Id + "/Images/Backdrop", { "maxWidth": "1280" })
  m.top.findNode("shade").color = theme[0] - &h22
end sub

sub addSeriesAction(data)
  if ojStr(ojField(data, "SeriesId", "")) <> "" then addAction("Go to series", "series")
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
    if t = "Episode" then addSeriesAction(data)
    if m.tracks <> invalid and m.tracks.source <> invalid then
      addAction("Video:  " + videoPickLabel(), "pick_video")
      if m.tracks.audio.Count() > 0 then addAction("Audio:  " + ojChoiceLabel(m.tracks.audio, chosenAudio()), "pick_audio")
      addAction("Subtitles:  " + ojChoiceLabel(m.tracks.subs, chosenSubtitle()), "pick_subs")
    end if
  end if
  if t = "Season" then addSeriesAction(data)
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

function chosenAudio()
  if m.pickAudio <> invalid then return m.pickAudio
  return m.tracks.audioIndex
end function

function chosenSubtitle()
  if m.pickSubtitle <> invalid then return m.pickSubtitle
  return m.tracks.subtitleIndex
end function

function videoPickLabel()
  label = ojQualityLevels()[m.pickQuality].label
  if m.tracks.sources.Count() > 1 then
    label = ojStr(ojField(m.tracks.source, "Name", "Version")) + "  ·  " + label
  end if
  return label
end function

' ---- choosing tracks before playback
sub openPicker(kind)
  if m.pickKind = "" then m.focusAt = m.list.itemFocused
  m.pickKind = kind
  m.pickChoices = []
  at = 0
  if kind = "season" then
    for each s in m.seasons
      label = ojStr(ojField(s, "Name", "Season"))
      if ojItemPlayed(s) then label = label + "  ·  ✓ Watched"
      m.pickChoices.Push({ id: ojStr(ojField(s, "Id", "")), label: label })
      if isPicked(m.pickChoices.Peek()) then at = m.pickChoices.Count() - 1
    end for
  else if kind = "found" then
    m.pickChoices = m.found
  else if kind = "language" then
    m.pickChoices = ojSubtitleLanguages()
    for i = 0 to m.pickChoices.Count() - 1
      if isPicked(m.pickChoices[i]) then at = i
    end for
  else if kind = "video" then
    m.pickChoices = ojVideoChoices(m.tracks)
    for i = 0 to m.pickChoices.Count() - 1
      if isPicked(m.pickChoices[i]) then at = i
    end for
  else
    m.pickChoices = []
    if kind = "subs" then
      m.pickChoices.Append(m.tracks.subs)
      m.pickChoices.Push({ index: -2, label: "Find more online..." })
    else
      m.pickChoices.Append(m.tracks.audio)
    end if
    for i = 0 to m.pickChoices.Count() - 1
      if isPicked(m.pickChoices[i]) then at = i
    end for
  end if
  root = CreateObject("roSGNode", "ContentNode")
  for each choice in m.pickChoices
    c = root.createChild("ContentNode")
    ensureDetailFields(c)
    c.ojKind = "choice"
    c.title = "    " + choice.label
    if isPicked(choice) then c.title = "●  " + choice.label
  end for
  m.list.content = root
  m.list.jumpToItem = at
  m.status.text = "Choose, or press Back to keep the current one."
end sub

function isPicked(choice)
  if m.pickKind = "season" then return choice.id = m.currentSeasonId
  if m.pickKind = "audio" then return choice.index = chosenAudio()
  if m.pickKind = "subs" then return choice.index = chosenSubtitle()
  if m.pickKind = "found" then return false
  if m.pickKind = "language" then return choice.id = m.subLanguage
  if choice.kind = "source" then return choice.id = m.tracks.sourceId
  return choice.id = ojStr(m.pickQuality)
end function

sub choosePick(idx)
  if idx < 0 or idx >= m.pickChoices.Count() then return
  choice = m.pickChoices[idx]
  if m.pickKind = "season" then
    m.currentSeasonId = choice.id
    m.episodes = []
    closePicker()
    fetchEpisodes(m.itemId, choice.id)
    return
  else if m.pickKind = "found" and choice.id = "" then
    openPicker("language")
    return
  else if m.pickKind = "found" then
    closePicker()
    m.status.text = "Downloading subtitles..."
    startTask(ojSubtitleDownloadRequest(m.sess, subtitleItem(), choice.id), "subget")
    return
  else if m.pickKind = "language" then
    closePicker()
    m.subLanguage = choice.id
    searchSubtitles()
    return
  else if m.pickKind = "subs" and choice.index = -2 then
    closePicker()
    findSubtitles()
    return
  end if
  if m.pickKind = "audio" then
    m.pickAudio = choice.index
  else if m.pickKind = "subs" then
    m.pickSubtitle = choice.index
  else if choice.kind = "source" then
    ' Stream numbers differ between versions: start from its defaults.
    m.pickSource = choice.id
    m.tracks = ojTracks(m.item, choice.id)
    m.pickAudio = invalid
    m.pickSubtitle = invalid
  else
    m.pickQuality = ojInt(choice.id, 0)
  end if
  closePicker()
end sub

sub closePicker()
  m.pickKind = ""
  m.status.text = ""
  buildActionList(m.item)
  rebuildList()
end sub

' ---- subtitles from the internet
' Another version of a film is an item of its own on the server.
function subtitleItem()
  if m.tracks.sources.Count() > 1 then return m.tracks.sourceId
  return m.itemId
end function

sub findSubtitles()
  m.subFor = m.itemId
  m.subTimer.control = "stop"
  if m.subLanguage <> "" then
    searchSubtitles()
    return
  end if
  m.status.text = "Searching for subtitles..."
  startTask(ojApiRequest(m.sess, "GET", "/Users/Me", invalid, invalid), "me")
end sub

sub searchSubtitles()
  m.status.text = "Searching for " + ojLanguageName(m.subLanguage) + " subtitles..."
  startTask(ojSubtitleSearchRequest(m.sess, subtitleItem(), m.subLanguage), "subsearch")
end sub

sub handleSubtitleSearch(task)
  if task.ok <> true then
    m.status.text = ojSubtitleProblem(task)
    return
  end if
  if m.pickKind <> "" or not m.top.visible then return
  m.found = ojFoundSubtitles(ojParseJson(task.response))
  openPicker("found")
  if m.found.Count() = 1 then m.status.text = "None found. The server needs a subtitle plugin such as Open Subtitles."
end sub

sub handleSubtitleSaved(task)
  if task.ok <> true then
    m.status.text = ojSubtitleProblem(task)
    return
  end if
  ' The server lists the new file after a moment.
  m.status.text = "Adding subtitles..."
  m.subTries = 10
  m.subTimer.control = "start"
end sub

sub onSubTimer()
  m.subTries = m.subTries - 1
  if m.subFor <> m.itemId or m.subTries < 0 then
    m.subTimer.control = "stop"
    if m.subFor = m.itemId then m.status.text = "Subtitles saved. Open this page again in a minute to see them."
    return
  end if
  params = { "userId": ojStr(ojField(m.sess, "userId", "")), "fields": "Overview,MediaSources,MediaStreams,Genres,People" }
  startTask(ojApiRequest(m.sess, "GET", "/Items/" + m.itemId, params, invalid), "subcheck")
end sub

sub handleSubtitleCheck(task)
  if task.ok <> true or m.subTries <= 0 or m.tracks = invalid then return
  data = ojParseJson(task.response)
  if data = invalid or type(data) <> "roAssociativeArray" then return
  after = ojTracks(data, m.tracks.sourceId)
  added = ojNewSubtitle(m.tracks.subs, after.subs)
  if added < 0 then return
  m.subTimer.control = "stop"
  m.subTries = 0
  if m.pickAudio <> invalid then m.pickAudio = ojSameTrack(m.tracks.audio, after.audio, m.pickAudio)
  m.item = data
  m.tracks = after
  m.pickSubtitle = added
  if m.pickKind = "" then
    buildActionList(m.item)
    rebuildList()
    m.status.text = "Subtitles added and selected."
  end if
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
  if chosen = "" then chosen = startSeason()
  m.currentSeasonId = chosen
  fetchEpisodes(seriesId, chosen)
end sub

' The season with the next episode to watch; specials only when there is nothing else.
function startSeason() as string
  first = ""
  for each s in m.seasons
    if ojInt(ojField(s, "IndexNumber", 1), 1) > 0 then
      if first = "" then first = ojStr(ojField(s, "Id", ""))
      if not ojItemPlayed(s) then return ojStr(ojField(s, "Id", ""))
    end if
  end for
  if first = "" then first = ojStr(ojField(m.seasons[0], "Id", ""))
  return first
end function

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

' On a show's page the episodes come before marking and the like.
sub rebuildList()
  root = CreateObject("roSGNode", "ContentNode")
  t = ""
  if m.item <> invalid then t = ojItemType(m.item)
  show = (t = "Series" or t = "Season")
  if show then
    for each a in m.actions
      if a.action = "nextup" or a.action = "series" then addLine(root, a.label, a.action)
    end for
    if t = "Series" and m.seasons.Count() > 1 then
      name = ""
      for each s in m.seasons
        if ojStr(ojField(s, "Id", "")) = m.currentSeasonId then name = ojStr(ojField(s, "Name", "Season"))
      end for
      addLine(root, "Season:  " + name, "pick_season")
    end if
    addEpisodes(root, t)
  end if
  for each a in m.actions
    if not show or (a.action <> "nextup" and a.action <> "series") then addLine(root, a.label, a.action)
  end for
  if not show then addEpisodes(root, t)
  addMore(root)
  if root.getChildCount() = 0 then
    m.status.text = "Nothing to show here."
    m.list.content = invalid
    m.list.visible = false
    return
  end if
  m.list.content = root
  m.list.visible = true
  if m.focusAt < 0 or m.focusAt >= root.getChildCount() then m.focusAt = 0
  m.list.jumpToItem = m.focusAt
  m.hint.text = "OK: select    Back: return"
  m.hint.visible = (t = "Series" or t = "Season")
  if m.hint.visible then m.hint.text = "OK: play    *: episode details, audio and subtitles    Back: return"
  if m.top.visible then m.list.setFocus(true)
end sub

sub addLine(root, label, action)
  c = root.createChild("ContentNode")
  ensureDetailFields(c)
  c.title = ojStr(label)
  c.ojKind = "action"
  c.ojAction = ojStr(action)
end sub

sub addEpisodes(root, t)
  for each ep in m.episodes
    c = root.createChild("ContentNode")
    ensureDetailFields(c)
    label = ojItemSubtitle(ep)
    name = ojStr(ojField(ep, "Name", "Untitled"))
    label = name
    if ep.IndexNumber <> invalid then label = ep.IndexNumber.ToStr() + ". " + name
    posTicks = ojItemPositionTicks(ep)
    posSec = Int(ojNum(posTicks, 0) / 10000000.0)
    if posSec > 5 then label = label + "  (resume " + ojFormatTime(posSec) + ")"
    c.title = label
    c.ojKind = "episode"
    if t = "BoxSet" then c.ojKind = "open"
    length = ojLength(ep.RunTimeTicks)
    if ep.UserData <> invalid then
      if ep.UserData.Played = true then length = length + "  ·  ✓ Watched"
    end if
    c.addFields({ "thumb": ojImageUrl(m.sess, ep.Id, 300), "sub": length, "desc": ojStr(ep.Overview) })
    c.ojId = ojStr(ojField(ep, "Id", ""))
    c.ojTitle = name
    c.ojStartSec = posSec
  end for
end sub

' "More like this" goes under what is there already, without moving the cursor.
sub handleMore(task)
  m.more = ojParseItems(ojParseJson(task.response))
  if m.pickKind <> "" or m.list.content = invalid or m.list.visible = false then return
  addMore(m.list.content)
end sub

sub addMore(root)
  for each it in m.more
    c = root.createChild("ContentNode")
    ensureDetailFields(c)
    parts = ["More like this"]
    if it.ProductionYear <> invalid then parts.Push(it.ProductionYear.ToStr())
    length = ojLength(it.RunTimeTicks)
    if length <> "" then parts.Push(length)
    c.title = ojStr(ojField(it, "Name", "Untitled"))
    c.addFields({ "thumb": ojImageUrl(m.sess, it.Id, 300), "sub": parts.Join("  ·  "), "desc": ojStr(it.Overview) })
    c.ojKind = "open"
    c.ojId = ojStr(ojField(it, "Id", ""))
  end for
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
  if kind = "choice" then
    choosePick(idx)
  else if kind = "open" then
    openItem(ojStr(node.ojId))
  else if kind = "action" then
    m.focusAt = idx
    handleAction(ojStr(node.ojAction))
  else if kind = "episode" then
    m.focusAt = idx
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
  else if action = "series" then
    openItem(ojStr(ojField(m.item, "SeriesId", "")))
  else if action = "pick_season" then
    openPicker("season")
  else if action = "pick_video" then
    openPicker("video")
  else if action = "pick_audio" then
    openPicker("audio")
  else if action = "pick_subs" then
    openPicker("subs")
  else if action = "fav" then
    toggleFavorite()
  else if action = "played" then
    togglePlayed()
  else if action = "nextup" then
    if m.item = invalid then return
    m.status.text = "Finding next up episode..."
    params = {}
    params.AddReplace("userId", ojStr(ojField(m.sess, "userId", "")))
    params.AddReplace("seriesId", m.itemId)
    params.AddReplace("limit", 1)
    params.AddReplace("fields", "Overview")
    req = ojApiRequest(m.sess, "GET", "/Shows/NextUp", params, invalid)
    startTask(req, "nextup")
  else if action = "back" then
    if not goBackInTrail() then emitBack()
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
  if itemId = m.itemId and m.tracks <> invalid then
    ev.sourceId = m.pickSource
    ev.audioIndex = m.pickAudio
    ev.subtitleIndex = m.pickSubtitle
    ev.quality = m.pickQuality
  end if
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
    if m.pickKind <> "" then
      closePicker()
    else if not goBackInTrail() then
      emitBack()
    end if
    return true
  end if
  if press and k = "options" and m.pickKind = "" and m.list.content <> invalid then
    node = m.list.content.getChild(m.list.itemFocused)
    if node <> invalid and ojStr(node.ojKind) = "episode" then
      openItem(ojStr(node.ojId))
      return true
    end if
  end if
  return false
end function
