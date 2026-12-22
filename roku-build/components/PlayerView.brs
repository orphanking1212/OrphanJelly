sub init()
  m.video = m.top.findNode("video")
  m.video.setCertificatesFile("common:/certs/ca-bundle.crt")
  m.video.initClientCertificates()

  m.topBar = m.top.findNode("topBar")
  m.overlayTitle = m.top.findNode("overlayTitle")
  m.overlayToast = m.top.findNode("overlayToast")
  m.overlayMessage = m.top.findNode("overlayMessage")
  m.bottomBar = m.top.findNode("bottomBar")
  m.overlayPos = m.top.findNode("overlayPos")
  m.overlayHelp = m.top.findNode("overlayHelp")
  m.keyCatcher = m.top.findNode("keyCatcher")
  m.tickTimer = m.top.findNode("tickTimer")
  m.hideTimer = m.top.findNode("hideTimer")

  m.playToken = 0
  m.reqSeq = 0
  m.tasks = []
  m.retiredPollers = []
  m.poller = invalid
  m.mode = ""
  m.controlUrl = ""
  m.sess = invalid
  m.itemId = ""
  m.title = ""
  m.currentItem = invalid
  m.currentUrl = ""
  m.selectedSourceId = ""
  m.playSessionId = ""
  m.mediaSource = invalid
  m.audioStreams = []
  m.subtitleChoices = []
  m.audioIndex = -1
  m.subtitleIndex = -1
  m.audioChoicePos = 0
  m.subtitleChoicePos = 0
  m.pendingTitle = ""
  m.pendingStartTicks = 0&
  m.reportInfo = invalid
  m.reportEnabled = false
  m.playingReported = false
  m.wasPaused = false
  m.lastProgressTick = 0
  m.tickCount = 0
  m.overlayVisible = false
  m.toastUntilTick = 0
  m.lastCmdSeq = 0
  m.stopping = false
  m.videoVisible = true

  m.video.observeField("state", "onVideoState")
  m.tickTimer.observeField("fire", "onTick")
  m.hideTimer.observeField("fire", "onHideTimer")
  m.top.observeField("activate", "onActivate")
  m.top.observeField("remoteCommand", "onRemoteCommand")
end sub

sub resetForNewPlayback()
  m.tickTimer.control = "stop"
  m.hideTimer.control = "stop"
  if m.poller <> invalid then
    if ojTrim(ojStr(m.poller.finalStatus)) = "" then
      m.poller.finalStatus = currentStatusJson()
    end if
    m.retiredPollers.Push(m.poller)
    while m.retiredPollers.Count() > 6
      m.retiredPollers.Shift()
    end while
    m.poller = invalid
  end if
  m.video.control = "stop"
  m.video.visible = true
  setOverlayVisible(false)
  m.overlayMessage.visible = false
  m.overlayToast.visible = false
  m.overlayVisible = false
  m.toastUntilTick = 0
  m.mode = ""
  m.controlUrl = ""
  m.sess = invalid
  m.itemId = ""
  m.title = ""
  m.currentItem = invalid
  m.currentUrl = ""
  m.selectedSourceId = ""
  m.playSessionId = ""
  m.mediaSource = invalid
  m.audioStreams = []
  m.subtitleChoices = []
  m.audioIndex = -1
  m.subtitleIndex = -1
  m.audioChoicePos = 0
  m.subtitleChoicePos = 0
  m.pendingTitle = ""
  m.pendingStartTicks = 0&
  m.reportInfo = invalid
  m.reportEnabled = false
  m.playingReported = false
  m.wasPaused = false
  m.lastProgressTick = 0
  m.tickCount = 0
  m.lastCmdSeq = 0
  m.stopping = false
end sub

sub onActivate()
  payload = m.top.activate
  if payload = invalid then payload = {}
  resetForNewPlayback()
  m.playToken = m.playToken + 1
  if m.keyCatcher <> invalid then m.keyCatcher.setFocus(true)

  mode = ojStr(ojField(payload, "mode", "receiver"))
  m.controlUrl = ojTrim(ojStr(ojField(payload, "controlUrl", "")))
  if mode = "client" then
    m.mode = "client"
    m.sess = ojLoadSession()
    if not ojIsLoggedIn(m.sess) then
      exitToHome()
      return
    end if
    m.itemId = ojStr(ojField(payload, "itemId", ""))
    title = ojStr(ojField(payload, "title", "Video"))
    m.title = title
    m.overlayTitle.text = title
    m.pendingStartTicks = ojField(payload, "startTicks", 0&)
    if m.pendingStartTicks = invalid then m.pendingStartTicks = 0&
    showMessage("Loading...")
    showOverlay()
    m.tickTimer.control = "start"
    m.hideTimer.control = "start"
    fetchItemForPlayback(m.itemId, title, m.pendingStartTicks)
  else
    m.mode = "receiver"
    url = ojTrim(ojStr(ojField(payload, "url", "")))
    title = ojTrim(ojStr(ojField(payload, "title", "OrphanJelly")))
    if title = "" then title = "OrphanJelly"
    startSec = ojNum(ojField(payload, "start", 0), 0)
    if url = "" then
      showMessage("No stream URL was provided.")
      return
    end if
    m.title = title
    m.overlayTitle.text = title
    m.reportInfo = buildReportInfoFromUrl(url)
    m.reportEnabled = reportInfoValid(m.reportInfo)
    m.tickTimer.control = "start"
    m.hideTimer.control = "start"
    startVideo(url, title, startSec)
    setupPoller()
    showOverlay()
  end if
end sub

function buildReportInfoFromUrl(url)
  info = ojPlaybackInfoFromUrl(url)
  out = {}
  out.server = ojStr(ojField(info, "server", ""))
  out.token = ojStr(ojField(info, "token", ""))
  out.itemId = ojStr(ojField(info, "itemId", ""))
  out.mediaSourceId = ojStr(ojField(info, "mediaSourceId", ""))
  out.playSessionId = ojStr(ojField(info, "playSessionId", ""))
  if out.mediaSourceId = "" then out.mediaSourceId = out.itemId
  if out.playSessionId = "" then out.playSessionId = ojRandomHex(16)
  return out
end function

function reportInfoValid(info)
  if info = invalid then return false
  return ojStr(ojField(info, "server", "")) <> "" and ojStr(ojField(info, "token", "")) <> "" and ojStr(ojField(info, "itemId", "")) <> ""
end function

sub fetchItemForPlayback(itemId, title, startTicks)
  if itemId = "" then
    showMessage("Missing item id.")
    return
  end if
  m.pendingTitle = title
  m.pendingStartTicks = startTicks
  if m.sess = invalid then return
  params = {}
  params.AddReplace("userId", ojStr(ojField(m.sess, "userId", "")))
  params.AddReplace("fields", "Overview,MediaSources,MediaStreams,SeriesName,SeasonName,SeriesId,ParentIndexNumber,IndexNumber,Type,UserData,RunTimeTicks")
  req = ojApiRequest(m.sess, "GET", "/Items/" + itemId, params, invalid)
  startTask(req, "item")
end sub

sub startTask(req, tag)
  if req = invalid then return
  m.reqSeq = m.reqSeq + 1
  reqId = tag + "|" + ojStr(m.playToken) + "|" + ojStr(m.reqSeq)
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
  if tag = "report" then return
  parts = ojSplit(rid, "|")
  token = -1
  if parts.Count() > 1 then token = ojInt(parts[1], -1)
  if token <> m.playToken then return
  if tag = "item" then
    handleItemTask(task)
  else if tag = "next" then
    handleNextTask(task)
  end if
end sub

sub handleItemTask(task)
  if task.ok <> true then
    if ojInt(task.status, 0) = 401 then
      ojClearSession()
      m.stopping = true
      m.tickTimer.control = "stop"
      m.hideTimer.control = "stop"
      m.video.control = "stop"
      m.overlayMessage.visible = false
      exitToHome()
      return
    end if
    showMessage("Could not start playback: " + ojTaskError(task))
    return
  end if
  data = ojParseJson(task.response)
  if data = invalid or type(data) <> "roAssociativeArray" then
    showMessage("The server returned unexpected item data.")
    return
  end if
  m.currentItem = data
  iid = ojStr(ojField(data, "Id", m.itemId))
  if iid <> "" then m.itemId = iid
  name = ojStr(ojField(data, "Name", m.pendingTitle))
  if name = "" then name = m.pendingTitle
  displayTitle = name
  if ojItemType(data) = "Episode" then
    series = ojTrim(ojStr(ojField(data, "SeriesName", "")))
    epLabel = ojItemSubtitle(data)
    if series <> "" then
      displayTitle = series + " · " + epLabel + " · " + name
    else
      displayTitle = epLabel + " · " + name
    end if
  end if
  m.title = displayTitle
  m.overlayTitle.text = displayTitle

  ms = ojItemMediaSource(data)
  m.mediaSource = ms
  sourceId = iid
  streams = []
  defaultAudio = -1
  defaultSub = -1
  if ms <> invalid then
    sid = ojStr(ojField(ms, "Id", ""))
    if sid <> "" then sourceId = sid
    st = ojField(ms, "MediaStreams", invalid)
    if st <> invalid and type(st) = "roArray" then streams = st
    da = ojField(ms, "DefaultAudioStreamIndex", invalid)
    if da <> invalid then defaultAudio = ojInt(da, -1)
    ds = ojField(ms, "DefaultSubtitleStreamIndex", invalid)
    if ds <> invalid then defaultSub = ojInt(ds, -1)
  end if
  if streams.Count() = 0 then
    st2 = ojField(data, "MediaStreams", invalid)
    if st2 <> invalid and type(st2) = "roArray" then streams = st2
  end if

  m.audioStreams = ojStreamList(streams, "Audio")
  subStreams = ojStreamList(streams, "Subtitle")
  m.subtitleChoices = []
  off = {}
  off.index = -1
  off.label = "Off"
  m.subtitleChoices.Push(off)
  for each s in subStreams
    ch = {}
    ch.index = ojInt(ojField(s, "Index", -1), -1)
    ch.label = ojStreamLabel(s)
    m.subtitleChoices.Push(ch)
  end for

  m.audioIndex = defaultAudio
  if m.audioStreams.Count() > 0 then
    found = false
    for each s in m.audioStreams
      if ojInt(ojField(s, "Index", -1), -1) = defaultAudio then found = true
    end for
    if not found then m.audioIndex = ojInt(ojField(m.audioStreams[0], "Index", -1), -1)
  end if
  m.subtitleIndex = -1
  if defaultSub >= 0 then
    for each ch in m.subtitleChoices
      if ojInt(ojField(ch, "index", -1), -1) = defaultSub then m.subtitleIndex = defaultSub
    end for
  end if
  m.selectedSourceId = sourceId
  m.audioChoicePos = findAudioPos(m.audioIndex)
  m.subtitleChoicePos = findSubtitlePos(m.subtitleIndex)
  m.playSessionId = ojRandomHex(16)

  m.reportInfo = {}
  m.reportInfo.server = ojStr(ojField(m.sess, "server", ""))
  m.reportInfo.token = ojStr(ojField(m.sess, "token", ""))
  m.reportInfo.itemId = m.itemId
  m.reportInfo.mediaSourceId = sourceId
  m.reportInfo.playSessionId = m.playSessionId
  m.reportEnabled = reportInfoValid(m.reportInfo)

  url = ojPlaybackUrl(m.sess, m.itemId, sourceId, m.playSessionId, m.audioIndex, m.subtitleIndex)
  startSec = ojTicksToSeconds(m.pendingStartTicks)
  startVideo(url, displayTitle, startSec)
  setupPoller()
  showOverlay()
end sub

function findAudioPos(index)
  if m.audioStreams.Count() = 0 then return -1
  for i = 0 to m.audioStreams.Count() - 1
    if ojInt(ojField(m.audioStreams[i], "Index", -2), -2) = index then return i
  end for
  return 0
end function

function findSubtitlePos(index)
  for i = 0 to m.subtitleChoices.Count() - 1
    if ojInt(ojField(m.subtitleChoices[i], "index", -2), -2) = index then return i
  end for
  return 0
end function

function streamFormatForUrl(url)
  low = LCase(ojStr(url))
  if ojEndsWith(low, ".mp4") or ojIndexOf(low, "/stream.mp4") >= 0 then return "mp4"
  return "hls"
end function

sub startVideo(url, title, startSec)
  m.currentUrl = url
  m.currentTitle = title
  m.playingReported = false
  m.loadStartSec = startSec
  content = CreateObject("roSGNode", "ContentNode")
  content.url = url
  content.streamFormat = streamFormatForUrl(url)
  content.title = title
  if startSec > 0 then content.playStart = startSec
  m.video.content = content
  m.video.visible = true
  m.video.control = "play"
  showMessage("Loading...")
  if m.keyCatcher <> invalid then m.keyCatcher.setFocus(true)
  updateOverlay()
end sub

sub setupPoller()
  if m.controlUrl = "" then return
  if m.poller <> invalid then return
  poller = CreateObject("roSGNode", "ControlPoller")
  poller.controlUrl = m.controlUrl
  poller.since = 0
  poller.statusBody = currentStatusJson()
  poller.observeField("tick", "onPollerTick")
  m.poller = poller
  m.lastCmdSeq = 0
  poller.control = "RUN"
end sub

sub onPollerTick(ev)
  poller = ev.getRoSGNode()
  if poller = invalid or poller <> m.poller then return
  cmds = poller.commands
  if cmds = invalid or type(cmds) <> "roArray" then return
  for each c in cmds
    if c <> invalid and type(c) = "roAssociativeArray" then
      seq = ojInt(ojField(c, "seq", 0), 0)
      if seq > m.lastCmdSeq then
        m.lastCmdSeq = seq
        handleRemoteCommand(c)
      end if
    end if
  end for
end sub

sub onRemoteCommand()
  c = m.top.remoteCommand
  if c = invalid then return
  handleRemoteCommand(c)
end sub

sub handleRemoteCommand(c)
  if m.stopping or m.mode = "" then return
  cmd = LCase(ojTrim(ojStr(ojField(c, "cmd", ""))))
  if cmd = "pause" then
    if m.video.state = "playing" then m.video.control = "pause"
    showOverlay()
  else if cmd = "resume" then
    if m.video.state = "paused" then m.video.control = "resume"
    showOverlay()
  else if cmd = "seek" then
    doSeekTo(ojNum(ojField(c, "at", 0), 0))
  else if cmd = "stop" then
    stopAndExit()
  end if
end sub

sub onVideoState()
  st = ojStr(m.video.state)
  ojLog("video state: " + st)
  if st = "playing" then
    hideMessage()
    if not m.playingReported then
      m.playingReported = true
      sendReport("playing")
    end if
    if m.wasPaused then
      m.wasPaused = false
      sendReport("progress")
    end if
  else if st = "paused" then
    m.wasPaused = true
    sendReport("progress")
    showOverlay()
  else if st = "finished" then
    handleFinished()
  else if st = "error" then
    showMessage("Playback failed. Press Back to return.")
  end if
  updateOverlay()
  updatePollerStatus()
end sub

sub handleFinished()
  sendReport("stopped")
  if m.mode = "client" and m.currentItem <> invalid and ojItemType(m.currentItem) = "Episode" then
    seriesId = ojStr(ojField(m.currentItem, "SeriesId", ""))
    if seriesId <> "" then
      showMessage("Finding next episode...")
      params = {}
      params.AddReplace("userId", ojStr(ojField(m.sess, "userId", "")))
      params.AddReplace("fields", "Overview")
      req = ojApiRequest(m.sess, "GET", "/Shows/" + seriesId + "/Episodes", params, invalid)
      startTask(req, "next")
      return
    end if
  end if
  showMessage("Finished. Press Back to return.")
end sub

sub handleNextTask(task)
  if task.ok <> true then
    showMessage("Finished. Press Back to return.")
    return
  end if
  items = ojParseItems(ojParseJson(task.response))
  currentIdx = -1
  for i = 0 to items.Count() - 1
    if ojStr(ojField(items[i], "Id", "")) = m.itemId then currentIdx = i
  end for
  nextItem = invalid
  if currentIdx >= 0 and currentIdx + 1 < items.Count() then nextItem = items[currentIdx + 1]
  if nextItem = invalid then
    showMessage("Finished. Press Back to return.")
    return
  end if
  nid = ojStr(ojField(nextItem, "Id", ""))
  if nid = "" then
    showMessage("Finished. Press Back to return.")
    return
  end if
  hideMessage()
  fetchItemForPlayback(nid, ojStr(ojField(nextItem, "Name", "Next episode")), 0&)
end sub

function currentPositionSeconds()
  st = ojStr(m.video.state)
  if st = "finished" then return ojNum(m.video.duration, 0)
  cur = ojNum(m.video.position, 0)
  if cur < 0 then cur = 0
  return cur
end function

function isVideoPaused()
  return ojStr(m.video.state) = "paused"
end function

sub sendReport(kind)
  if not m.reportEnabled then return
  if m.reportInfo = invalid then return
  itemId = ojStr(ojField(m.reportInfo, "itemId", ""))
  if itemId = "" then return
  posTicks = ojSecondsFloatToTicks(currentPositionSeconds())
  paused = false
  if kind = "progress" then paused = isVideoPaused()
  body = ojPlaybackBody(itemId, ojStr(ojField(m.reportInfo, "mediaSourceId", "")), ojStr(ojField(m.reportInfo, "playSessionId", "")), posTicks, paused)
  if m.mode = "client" then
    if m.audioIndex >= 0 then body.AddReplace("AudioStreamIndex", m.audioIndex)
    if m.subtitleIndex >= 0 then body.AddReplace("SubtitleStreamIndex", m.subtitleIndex)
  end if
  path = "/Sessions/Playing/Progress"
  if kind = "playing" then
    path = "/Sessions/Playing"
  else if kind = "stopped" then
    path = "/Sessions/Playing/Stopped"
  end if
  req = ojRequestTo(ojStr(ojField(m.reportInfo, "server", "")), ojStr(ojField(m.reportInfo, "token", "")), "POST", path, invalid, body)
  startTask(req, "report")
end sub

sub onTick()
  m.tickCount = m.tickCount + 1
  if m.toastUntilTick > 0 and m.tickCount >= m.toastUntilTick then
    m.overlayToast.visible = false
    m.toastUntilTick = 0
  end if
  updateOverlay()
  updatePollerStatus()
  if ojStr(m.video.state) = "playing" and (m.tickCount - m.lastProgressTick) >= 10 then
    m.lastProgressTick = m.tickCount
    sendReport("progress")
  end if
end sub

sub updatePollerStatus()
  if m.poller = invalid then return
  if m.stopping then return
  m.poller.statusBody = currentStatusJson()
end sub

function currentStatusJson()
  st = ojStr(m.video.state)
  state = "buffer"
  paused = false
  if st = "playing" then
    state = "play"
  else if st = "paused" then
    state = "pause"
    paused = true
  else if st = "buffering" or st = "loading" or st = "none" then
    state = "buffer"
  else if st = "finished" then
    state = "finished"
  else if st = "error" or st = "stopped" then
    state = "stopped"
  end if
  if m.stopping then state = "stopped"
  s = {}
  s.AddReplace("position", currentPositionSeconds())
  s.AddReplace("duration", ojNum(m.video.duration, 0))
  s.AddReplace("paused", paused)
  s.AddReplace("state", state)
  s.AddReplace("title", m.title)
  return FormatJson(s)
end function

sub setOverlayVisible(v)
  m.topBar.visible = v
  m.overlayTitle.visible = v
  m.bottomBar.visible = v
  m.overlayPos.visible = v
  m.overlayHelp.visible = v
  if not v then m.overlayToast.visible = false
end sub

sub showOverlay()
  m.overlayVisible = true
  setOverlayVisible(true)
  m.overlayPos.visible = true
  m.overlayHelp.visible = true
  m.hideTimer.control = "stop"
  m.hideTimer.control = "start"
  updateOverlay()
end sub

sub hideOverlay()
  m.overlayVisible = false
  setOverlayVisible(false)
  m.hideTimer.control = "stop"
end sub

sub toggleOverlay()
  if m.overlayVisible then
    hideOverlay()
  else
    showOverlay()
  end if
end sub

sub onHideTimer()
  hideOverlay()
end sub

sub updateOverlay()
  if m.overlayPos = invalid then return
  cur = currentPositionSeconds()
  dur = ojNum(m.video.duration, 0)
  text = ojFormatTime(cur) + " / " + ojFormatTime(dur)
  st = ojStr(m.video.state)
  if st = "paused" then
    text = text + "  ·  Paused"
  else if st = "buffering" or st = "loading" then
    text = text + "  ·  Buffering"
  else if st = "finished" then
    text = text + "  ·  Finished"
  end if
  m.overlayPos.text = text
  if m.overlayTitle.text <> m.title then m.overlayTitle.text = m.title
end sub

sub showToast(text)
  showOverlay()
  m.overlayToast.text = text
  m.overlayToast.visible = true
  m.toastUntilTick = m.tickCount + 3
end sub

sub showMessage(text)
  m.overlayMessage.text = text
  m.overlayMessage.visible = true
end sub

sub hideMessage()
  m.overlayMessage.visible = false
end sub

sub togglePause()
  st = ojStr(m.video.state)
  if st = "playing" then
    m.video.control = "pause"
  else if st = "paused" then
    m.video.control = "resume"
  end if
  showOverlay()
end sub

sub seekRelative(delta)
  doSeekTo(currentPositionSeconds() + delta)
end sub

sub doSeekTo(target)
  dur = ojNum(m.video.duration, 0)
  t = target
  if t < 0 then t = 0
  if dur > 0 and t > dur - 1 then t = dur - 1
  if t < 0 then t = 0
  m.video.seek = t
  showOverlay()
end sub

sub cycleAudio()
  if m.mode <> "client" or m.audioStreams.Count() = 0 then
    showToast("Audio selection is not available for this stream.")
    return
  end if
  idx = m.audioChoicePos + 1
  if idx >= m.audioStreams.Count() or idx < 0 then idx = 0
  m.audioChoicePos = idx
  st = m.audioStreams[idx]
  m.audioIndex = ojInt(ojField(st, "Index", -1), -1)
  label = ojStreamLabel(st)
  restartWithTracks()
  showToast("Audio: " + label)
end sub

sub cycleSubtitle()
  if m.mode <> "client" or m.subtitleChoices.Count() = 0 then
    showToast("Subtitle selection is not available for this stream.")
    return
  end if
  idx = m.subtitleChoicePos + 1
  if idx >= m.subtitleChoices.Count() or idx < 0 then idx = 0
  m.subtitleChoicePos = idx
  ch = m.subtitleChoices[idx]
  m.subtitleIndex = ojInt(ojField(ch, "index", -1), -1)
  label = ojStr(ch.label)
  restartWithTracks()
  showToast("Subtitles: " + label)
end sub

sub restartWithTracks()
  if m.mode <> "client" or m.sess = invalid then return
  cur = currentPositionSeconds()
  m.playSessionId = ojRandomHex(16)
  if m.reportInfo <> invalid then m.reportInfo.playSessionId = m.playSessionId
  url = ojPlaybackUrl(m.sess, m.itemId, m.selectedSourceId, m.playSessionId, m.audioIndex, m.subtitleIndex)
  startVideo(url, m.title, cur)
  showOverlay()
end sub

sub stopAndExit()
  if m.stopping then return
  m.stopping = true
  cur = currentPositionSeconds()
  dur = ojNum(m.video.duration, 0)
  sendReport("stopped")
  if m.poller <> invalid then
    final = {}
    final.AddReplace("position", cur)
    final.AddReplace("duration", dur)
    final.AddReplace("paused", false)
    final.AddReplace("state", "stopped")
    final.AddReplace("title", m.title)
    m.poller.statusBody = ""
    m.poller.finalStatus = FormatJson(final)
  end if
  m.tickTimer.control = "stop"
  m.hideTimer.control = "stop"
  m.video.control = "stop"
  hideOverlay()
  m.overlayMessage.visible = false
  exitToHome()
end sub

sub exitToHome()
  ev = {}
  ev.action = "exit"
  m.top.viewEvent = ev
end sub

function onKeyEvent(key as string, press as boolean) as boolean
  if not press then return false
  if m.mode = "" then return false
  k = LCase(ojStr(key))
  if m.stopping then
    if k = "back" then return true
  end if
  if k = "back" then
    stopAndExit()
    return true
  end if
  if ojStr(m.video.state) = "error" then
    if k = "ok" or k = "select" or k = "play" then
      stopAndExit()
      return true
    end if
    return false
  end if
  if k = "ok" or k = "select" or k = "play" then
    togglePause()
    return true
  else if k = "left" or k = "replay" or k = "instantreplay" then
    seekRelative(-10)
    return true
  else if k = "right" or k = "forward" or k = "fastforward" then
    seekRelative(30)
    return true
  else if k = "up" then
    cycleAudio()
    return true
  else if k = "down" then
    cycleSubtitle()
    return true
  else if k = "info" or k = "options" or k = "*" then
    toggleOverlay()
    return true
  end if
  return false
end function
