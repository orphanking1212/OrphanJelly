sub init()
  for each id in ["title", "series", "meta", "overview", "status", "acts", "rows", "panel", "keys", "cast", "hint"]
    m[id] = m.top.findNode(id)
  end for
  m.sess = invalid
  m.itemId = ""
  m.item = invalid
  m.seasons = []
  m.currentSeasonId = ""
  m.episodes = []
  m.more = []
  m.actions = []
  m.actId = "play"
  m.onRows = false
  m.firstTile = ""
  m.tasks = []
  m.reqSeq = 0
  m.trail = []
  m.found = []
  m.pickKind = ""
  m.pickAt = 0
  m.pickChoices = []
  m.subLanguage = ""
  m.subTries = 0
  m.subFor = ""
  m.subTimer = CreateObject("roSGNode", "Timer")
  m.subTimer.duration = 3
  m.subTimer.repeat = true
  m.subTimer.observeField("fire", "onSubTimer")
  m.rows.drawFocusFeedback = false
  m.rows.rowLabelFont = "font:SmallBoldSystemFont"
  m.rows.variableWidthItems = [true, true]
  m.rows.vertFocusAnimationStyle = "fixedFocus"
  m.rows.rowFocusAnimationStyle = "floatingFocus"
  clearPicks()
  m.rows.observeField("rowItemSelected", "onTileSelected")
  m.rows.observeField("rowItemFocused", "onTileFocused")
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
  payload = m.top.activate
  if payload = invalid then payload = {}
  if ojField(payload, "returning", false) = true and m.itemId <> "" then
    ' Back from the player: same page, with fresh watched state.
    if ojIsLoggedIn(m.sess) then
      closePanel()
      takeFocus()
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
  m.actId = "play"
  m.onRows = false
  m.firstTile = ""
  closePanel()
  for each id in ["title", "series", "meta", "overview", "cast", "hint"]
    m[id].text = ""
  end for
  for each id in ["still", "poster", "backdrop"]
    m.top.findNode(id).uri = ""
  end for
  m.status.text = "Loading details..."
  ojEmpty(m.acts)
  m.rows.content = invalid
  m.rows.visible = false
  takeFocus()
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
  task.afterSave = true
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
  if m.tracksFor <> m.itemId then
    clearPicks()
    m.tracksFor = m.itemId
    m.tracks = ojTracks(data, "")
  end if
  m.status.text = ""
  t = ojItemType(data)
  if (t = "Movie" or t = "Series") and m.more.Count() = 0 then
    params = { "userId": ojStr(m.sess.userId), "limit": 12, "fields": "Overview" }
    startTask(ojApiRequest(m.sess, "GET", "/Items/" + m.itemId + "/Similar", params, invalid), "more " + m.itemId)
  end if
  backdrop = m.itemId
  if t = "Episode" and ojStr(data.SeriesId) <> "" then backdrop = data.SeriesId
  m.top.findNode("backdrop").uri = ojMakeUrl(m.sess.server, "/Items/" + backdrop + "/Images/Backdrop", { "maxWidth": "1280" })
  m.top.findNode("shade").color = ojThemesUi()[ojThemeIndex()].c[0] - &h30
  drawPage()
  if t = "Series" then
    fetchSeasons(m.itemId)
  else if t = "Season" then
    fetchEpisodes("", m.itemId)
  else if t = "BoxSet" then
    fetchChildren(m.itemId)
  end if
end sub

function ojLength(ticks) as string
  mins = Int(ojNum(ticks, 0) / 600000000.0)
  if mins <= 0 then return ""
  if mins < 60 then return mins.ToStr() + "m"
  return Int(mins / 60).ToStr() + "h " + (mins mod 60).ToStr() + "m"
end function

' The text belongs to the title of the page, or to the tile under the cursor.
sub renderHeader()
  data = chosenTile()
  if data = invalid then data = m.item
  if data = invalid then return
  kind = ojItemType(data)
  parts = []
  episode = (kind = "Episode")
  m.series.text = ""
  if episode then
    m.series.text = ojStr(data.SeriesName)
    parts.Push("Season " + ojStr(data.ParentIndexNumber) + ", Episode " + ojStr(data.IndexNumber))
  end if
  m.title.text = ojStr(ojField(data, "Name", "Untitled"))
  if data.ProductionYear <> invalid then parts.Push(data.ProductionYear.ToStr())
  if data.OfficialRating <> invalid then parts.Push(data.OfficialRating)
  if ojLength(data.RunTimeTicks) <> "" then parts.Push(ojLength(data.RunTimeTicks))
  if data.CommunityRating <> invalid then parts.Push("★ " + Left(data.CommunityRating.ToStr(), 3))
  if ojItemPlayed(data) then parts.Push("✓ Watched")
  if data.Genres <> invalid then parts.Append(ojFirst(data.Genres, 3))
  m.meta.text = parts.Join("  ·  ")
  overview = ojTrim(ojStr(ojField(data, "Overview", "")))
  if overview = "" then overview = "No description available."
  m.overview.text = overview

  drop = 0
  if episode then drop = 24
  m.title.translation = [44, 36 + drop]
  m.meta.translation = [44, 84 + drop]
  m.overview.translation = [44, 118 + drop]

  cast = []
  directors = []
  if m.item.People <> invalid then
    for each p in m.item.People
      if p.Type = "Actor" and cast.Count() < 5 then cast.Push(p.Name)
      if p.Type = "Director" and directors.Count() < 2 then directors.Push(p.Name)
    end for
  end if
  names = []
  if cast.Count() > 0 then names.Push("With " + cast.Join(", "))
  if directors.Count() > 0 then names.Push("Directed by " + directors.Join(", "))
  m.cast.text = names.Join("    ")
  if m.onRows then
    m.cast.text = ""
    if episode then m.cast.text = "OK: play    *: about this episode, audio and subtitles"
  end if

  still = m.top.findNode("still")
  poster = m.top.findNode("poster")
  still.visible = episode
  poster.visible = not episode
  if episode then
    still.uri = ojImageUrl(m.sess, data.Id, 500)
  else
    poster.uri = ojItemPoster(m.sess, data)
  end if
end sub

sub buildActionList(data)
  m.actions = []
  t = ojItemType(data)
  posSec = Int(ojNum(ojItemPositionTicks(data), 0) / 10000000.0)
  if t = "Series" then
    addAction("nextup", "play_arrow", "Play next up", true)
  else if t = "Season" then
    if m.episodes.Count() > 0 then addAction("playseason", "play_arrow", "Play", true)
  else if t <> "BoxSet" then
    if posSec > 5 then
      addAction("play", "play_arrow", "Resume " + ojFormatTime(posSec), true)
      addAction("play0", "replay", "Play from the beginning", false)
    else
      addAction("play0", "play_arrow", "Play", true)
    end if
    if m.tracks <> invalid and m.tracks.source <> invalid then
      if m.tracks.audio.Count() > 0 then addAction("pick_audio", "audiotrack", "Audio: " + ojChoiceLabel(m.tracks.audio, chosenAudio()), false)
      addAction("pick_subs", "subtitles", "Subtitles: " + ojChoiceLabel(m.tracks.subs, chosenSubtitle()), false)
      addAction("pick_video", "high_quality", "Quality: " + videoPickLabel(), false)
    end if
  end if
  if t = "Series" and m.seasons.Count() > 1 then
    name = "Season"
    for each s in m.seasons
      if ojStr(ojField(s, "Id", "")) = m.currentSeasonId then name = ojStr(ojField(s, "Name", "Season"))
    end for
    addAction("pick_season", "format_list_bulleted", name, true)
  end if
  e = lastEpisode()
  if e <> invalid then addAction("episode", "info", "About episode " + ojStr(e.IndexNumber) + ", audio and subtitles", false)
  if (t = "Episode" or t = "Season") and ojStr(ojField(data, "SeriesId", "")) <> "" then addAction("series", "video_library", "Go to series", false)
  if ojItemFavorite(data) then
    addAction("fav", "favorite", "Remove from favorites", false)
  else
    addAction("fav", "favorite_border", "Add to favorites", false)
  end if
  if ojItemPlayed(data) then
    addAction("played", "check_circle", "Mark as unplayed", false)
  else
    addAction("played", "check_circle_outline", "Mark as played", false)
  end if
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
  m.pickKind = kind
  m.pickChoices = []
  if kind = "season" then
    for each s in m.seasons
      label = ojStr(ojField(s, "Name", "Season"))
      if ojItemPlayed(s) then label = label + "  ·  ✓ Watched"
      m.pickChoices.Push({ id: ojStr(ojField(s, "Id", "")), label: label })
    end for
  else if kind = "found" then
    m.pickChoices = m.found
  else if kind = "language" then
    m.pickChoices = ojSubtitleLanguages()
  else if kind = "video" then
    m.pickChoices = ojVideoChoices(m.tracks)
  else if kind = "subs" then
    m.pickChoices.Append(m.tracks.subs)
    m.pickChoices.Push({ index: -2, label: "Find more online..." })
  else
    m.pickChoices.Append(m.tracks.audio)
  end if
  m.pickAt = 0
  m.pickMark = -1
  for i = 0 to m.pickChoices.Count() - 1
    if isPicked(m.pickChoices[i]) then
      m.pickAt = i
      m.pickMark = i
    end if
  end for
  m.status.text = ""
  drawPicker()
  takeFocus()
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
  closePanel()
  m.status.text = ""
  buildActionList(m.item)
  drawActions()
  takeFocus()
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

sub addAction(id, icon, label, wide)
  m.actions.Push({ "id": id, "icon": icon, "label": label, "wide": wide })
end sub

sub fetchSeasons(seriesId)
  if seriesId = "" then
    rebuildList()
    return
  end if
  m.status.text = "Loading seasons..."
  params = {}
  params.AddReplace("userId", ojStr(ojField(m.sess, "userId", "")))
  params.AddReplace("isMissing", "false")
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
  params.AddReplace("isMissing", "false")
  params.AddReplace("fields", "Overview,PrimaryImageAspectRatio")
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

' On a show's page the episodes come under the buttons.
sub rebuildList()
  drawPage()
end sub

sub handleMore(task)
  m.more = ojParseItems(ojParseJson(task.response))
  drawPage()
end sub

sub handleAction(action)
  if m.item = invalid then return
  if action = "play" then
    emitPlay(m.itemId, ojStr(ojField(m.item, "Name", "")), ojItemPositionTicks(m.item))
  else if action = "play0" then
    emitPlay(m.itemId, ojStr(ojField(m.item, "Name", "")), 0&)
  else if action = "playseason" then
    ep = m.episodes[0]
    for i = m.episodes.Count() - 1 to 0 step -1
      if not ojItemPlayed(m.episodes[i]) then ep = m.episodes[i]
    end for
    emitPlay(ojStr(ep.Id), ojStr(ep.Name), ojItemPositionTicks(ep))
  else if action = "series" then
    openItem(ojStr(ojField(m.item, "SeriesId", "")))
  else if action = "episode" then
    openItem(ojStr(lastEpisode().Id))
  else if Left(action, 5) = "pick_" then
    openPicker(Mid(action, 6))
  else if action = "fav" then
    toggleFavorite()
  else if action = "played" then
    togglePlayed()
  else if action = "nextup" then
    m.status.text = "Finding next up episode..."
    params = {}
    params.AddReplace("userId", ojStr(ojField(m.sess, "userId", "")))
    params.AddReplace("seriesId", m.itemId)
    params.AddReplace("limit", 1)
    params.AddReplace("fields", "Overview")
    req = ojApiRequest(m.sess, "GET", "/Shows/NextUp", params, invalid)
    startTask(req, "nextup")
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
  if not press then return false
  k = LCase(ojStr(key))
  if m.pickKind <> "" then
    if k = "up" and m.pickAt > 0 then
      m.pickAt = m.pickAt - 1
      drawPicker()
    else if k = "down" and m.pickAt < m.pickChoices.Count() - 1 then
      m.pickAt = m.pickAt + 1
      drawPicker()
    else if k = "ok" then
      choosePick(m.pickAt)
    else if k = "back" or k = "left" then
      closePicker()
    end if
    return true
  end if
  if m.onRows then
    if k = "up" or k = "back" then
      ' The row of buttons says which episode the cursor was on.
      m.onRows = false
      buildActionList(m.item)
      drawActions()
      renderHeader()
      takeFocus()
      return true
    end if
    it = chosenTile()
    if it = invalid then return false
    if k = "options" then
      openItem(ojStr(it.Id))
      return true
    else if k = "play" and ojItemType(it) = "Episode" then
      emitPlay(ojStr(it.Id), ojStr(it.Name), ojItemPositionTicks(it))
      return true
    end if
    return false
  end if
  if k = "back" then
    if not goBackInTrail() then emitBack()
    return true
  end if
  if m.actions.Count() = 0 then return false
  at = actionAt()
  if k = "left" and at > 0 then
    m.actId = m.actions[at - 1].id
    drawActions()
  else if k = "right" and at < m.actions.Count() - 1 then
    m.actId = m.actions[at + 1].id
    drawActions()
  else if k = "down" and m.rows.visible then
    m.onRows = true
    drawActions()
    takeFocus()
    renderHeader()
  else if k = "ok" then
    handleAction(m.actions[at].id)
  else if k = "play" then
    handleAction(m.actions[0].id)
  else
    return false
  end if
  return true
end function

' The remote belongs to the tiles, or to the buttons and the panel.
sub takeFocus()
  if not m.top.visible then return
  if m.onRows and m.pickKind = "" then m.rows.setFocus(true) else m.keys.setFocus(true)
end sub

' The episode or title under the cursor, while the cursor is on the tiles.
function chosenTile()
  if not m.onRows then return invalid
  at = m.rows.rowItemFocused
  if at = invalid or type(at) <> "roArray" then return invalid
  if at.Count() < 2 then return invalid
  return tileAt(at[0], at[1])
end function

function tileAt(row, col)
  lists = []
  if m.episodes.Count() > 0 then lists.Push(m.episodes)
  if m.more.Count() > 0 then lists.Push(m.more)
  if row < 0 or row >= lists.Count() then return invalid
  if col < 0 or col >= lists[row].Count() then return invalid
  return lists[row][col]
end function

function isShow() as boolean
  t = ojItemType(m.item)
  return t = "Series" or t = "Season"
end function

' The episode the cursor was on last, for the button that opens its own page.
function lastEpisode()
  if not isShow() or m.episodes.Count() = 0 then return invalid
  at = 0
  was = m.rows.rowItemFocused
  if was <> invalid and type(was) = "roArray" then
    if was.Count() > 1 and was[0] = 0 then m.lastCol = was[1]
  end if
  if m.lastCol <> invalid then at = m.lastCol
  if at < 0 or at >= m.episodes.Count() then at = 0
  return m.episodes[at]
end function

function actionAt() as integer
  for i = 0 to m.actions.Count() - 1
    if m.actions[i].id = m.actId then return i
  end for
  return 0
end function

sub drawActions()
  c = ojThemesUi()[ojThemeIndex()].c
  look = { "back": c[4], "ink": c[2], "onBack": c[1], "onInk": ojInkOn(c) }
  ojEmpty(m.acts)
  x = 44
  at = actionAt()
  for i = 0 to m.actions.Count() - 1
    a = m.actions[i]
    on = (i = at and not m.onRows and m.pickKind = "")
    x = x + ojButton(m.acts, x, 0, a.icon, a.label, on, a.wide, look) + 14
  end for
end sub

' Buttons, tiles and text from what is known now.
sub drawPage()
  if m.item = invalid then return
  buildTiles()
  buildActionList(m.item)
  drawActions()
  renderHeader()
  if m.pickKind = "" then takeFocus()
end sub

' Episodes or the films of a collection, and under them titles like this one.
sub buildTiles()
  if m.episodes.Count() = 0 and (m.more.Count() = 0 or ojItemType(m.item) = "Series") then
    if m.rows.content <> invalid then m.rows.content = invalid
    m.rows.visible = false
    m.onRows = false
    m.firstTile = ""
    return
  end if
  c = ojThemesUi()[ojThemeIndex()].c
  root = CreateObject("roSGNode", "ContentNode")
  heights = []
  if m.episodes.Count() > 0 then
    row = root.createChild("ContentNode")
    if isShow() then
      row.title = "Episodes"
      for each s in m.seasons
        if ojStr(ojField(s, "Id", "")) = m.currentSeasonId then row.title = ojStr(ojField(s, "Name", "Episodes"))
      end for
      for each ep in m.episodes
        episodeTile(row, ep)
      end for
      heights.Push(247)
    else
      row.title = "In this collection"
      for each it in m.episodes
        posterTile(row, it)
      end for
      heights.Push(322)
    end if
  end if
  if m.more.Count() > 0 then
    row = root.createChild("ContentNode")
    row.title = "More Like This"
    for each it in m.more
      posterTile(row, it)
    end for
    heights.Push(322)
  end if
  labels = []
  sizes = []
  spaces = []
  offsets = []
  for each h in heights
    labels.Push(true)
    sizes.Push([220, 370])
    spaces.Push([14, 0])
    offsets.Push([4, 10])
  end for
  was = m.rows.rowItemFocused
  same = (m.firstTile <> "" and m.firstTile = ojStr(root.getChild(0).getChild(0).ojId))
  m.firstTile = ojStr(root.getChild(0).getChild(0).ojId)
  m.rows.rowLabelColor = c[2]
  m.rows.rowHeights = heights
  m.rows.showRowLabel = labels
  m.rows.rowItemSize = sizes
  m.rows.rowItemSpacing = spaces
  m.rows.rowLabelOffset = offsets
  m.rows.content = root
  m.rows.visible = true
  spot = [0, 0]
  if same and was <> invalid and type(was) = "roArray" then
    ' The same tiles with fresh watched marks: the cursor stays.
    if was.Count() > 1 then
      if tileAt(was[0], was[1]) <> invalid then spot = [was[0], was[1]]
    end if
  else if isShow() then
    ' Start at the episode to watch.
    for i = 0 to m.episodes.Count() - 1
      if not ojItemPlayed(m.episodes[i]) then
        spot = [0, i]
        exit for
      end if
    end for
    m.lastCol = spot[1]
  end if
  m.rows.jumpToRowItem = spot
end sub

sub episodeTile(row, ep)
  name = ojStr(ojField(ep, "Name", "Untitled"))
  if ep.IndexNumber <> invalid then name = ep.IndexNumber.ToStr() + ". " + name
  info = ojLength(ep.RunTimeTicks)
  posSec = Int(ojNum(ojItemPositionTicks(ep), 0) / 10000000.0)
  if posSec > 5 then info = info + "  ·  resume " + ojFormatTime(posSec)
  c = row.createChild("ContentNode")
  c.title = name
  c.description = info
  shape = { "posterUrl": ojImageUrl(m.sess, ep.Id, 300), "ojId": ojStr(ep.Id), "HDItemWidth": 248.0, "cardW": 240, "cardH": 135, "progress": 0.0 }
  if ep.UserData <> invalid and ep.UserData.PlayedPercentage <> invalid then shape.progress = ep.UserData.PlayedPercentage
  if ojItemPlayed(ep) then shape.badge = 5
  c.addFields(shape)
end sub

sub posterTile(row, it)
  c = row.createChild("ContentNode")
  c.title = ojStr(ojField(it, "Name", "Untitled"))
  c.description = ojItemSubtitle(it)
  c.addFields({ "posterUrl": ojItemPoster(m.sess, it), "ojId": ojStr(it.Id), "HDItemWidth": 148.0, "cardW": 140, "cardH": 210 })
end sub

sub onTileFocused()
  if m.onRows then renderHeader()
end sub

sub onTileSelected()
  at = m.rows.rowItemSelected
  if at = invalid or type(at) <> "roArray" then return
  if at.Count() < 2 then return
  it = tileAt(at[0], at[1])
  if it = invalid then return
  if ojItemType(it) = "Episode" and isShow() then
    emitPlay(ojStr(it.Id), ojStr(it.Name), ojItemPositionTicks(it))
  else
    openItem(ojStr(it.Id))
  end if
end sub

sub drawPicker()
  names = { "season": "Season", "audio": "Audio", "subs": "Subtitles", "video": "Quality", "found": "Found: " + ojLanguageName(m.subLanguage), "language": "Language" }
  labels = []
  for each choice in m.pickChoices
    labels.Push(choice.label)
  end for
  ojPanel(m.panel, names[m.pickKind], labels, m.pickAt, m.pickMark)
end sub

sub closePanel()
  m.pickKind = ""
  m.panel.visible = false
end sub
