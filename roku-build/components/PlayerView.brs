sub init()
  m.video = m.top.findNode("video")
  m.video.setCertificatesFile("common:/certs/ca-bundle.crt")
  m.video.initClientCertificates()

  for each id in ["controls", "overlayTitle", "overlaySub", "overlayClock", "overlayEnds", "overlayToast", "overlayMessage", "overlayPos", "overlayLeft", "fill", "knob", "buttonRow", "skipGroup", "skipBg", "skipLabel", "skipFade", "skipTimer", "menu", "seekTimer", "holdTimer", "seekBox", "seekText", "seekHint"]
    m[id] = m.top.findNode(id)
  end for
  m.skipTimer.observeField("fire", "onSkipTimer")
  m.seekTimer.observeField("fire", "onSeekTimer")
  m.holdTimer.observeField("fire", "onHoldTimer")
  m.seek = invalid
  m.landed = invalid
  m.holdDir = 0
  m.segments = []
  m.buttons = []
  m.buttonId = "play"
  m.focusArea = "bar"
  m.menuKind = ""
  m.menuItems = []
  m.menuPos = 0
  m.subWait = 0
  m.subLanguage = ""
  m.found = []
  resetSkip()
  m.keyCatcher = m.top.findNode("keyCatcher")
  m.tickTimer = m.top.findNode("tickTimer")
  m.hideTimer = m.top.findNode("hideTimer")

  ' How the connection does, kept from one title to the next: the chosen step, where
  ' automatic is now, and how long to wait before trying better.
  m.line = { "picked": 0, "level": 0, "wait": 150, "noHevc": false }
  m.stalls = []
  m.quietUntil = 0
  m.leaving = false
  m.prevEpisode = invalid
  m.nextEpisode = invalid
  m.reports = []
  m.reporting = ""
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
  m.tracks = invalid
  m.audioIndex = -1
  m.subtitleIndex = -1
  m.wanted = {}
  m.subline = ""
  m.quality = 0
  m.attempt = 0
  m.goodTicks = 0
  m.stallTicks = 0
  m.lastGoodSec = 0
  m.loadStartSec = 0
  m.failed = false
  m.failReason = ""
  m.queue = []
  m.direct = false
  m.noDirect = false
  m.fromSync = false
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
  m.heard = 0
  m.stopping = false
  m.videoVisible = true

  m.video.observeField("state", "onVideoState")
  m.tickTimer.observeField("fire", "onTick")
  m.hideTimer.observeField("fire", "onHideTimer")
  m.top.observeField("activate", "onActivate")
  m.top.observeField("remoteCommand", "onRemoteCommand")
  m.top.observeField("syncCommand", "onSyncCommand")
end sub

sub resetForNewPlayback()
  m.subWait = 0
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
  clearSeek()
  m.landed = invalid
  hideOverlay()
  closeMenu()
  resetSkip()
  m.segments = []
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
  m.tracks = invalid
  m.audioIndex = -1
  m.subtitleIndex = -1
  m.wanted = {}
  m.subline = ""
  m.quality = m.line.picked
  m.attempt = 0
  m.goodTicks = 0
  m.stallTicks = 0
  m.stalls = []
  m.quietUntil = 0
  m.leaving = false
  m.prevEpisode = invalid
  m.nextEpisode = invalid
  m.lastGoodSec = 0
  m.loadStartSec = 0
  m.failed = false
  m.failReason = ""
  m.queue = []
  m.direct = false
  m.noDirect = false
  m.fromSync = false
  m.pendingTitle = ""
  m.pendingStartTicks = 0&
  m.reportInfo = invalid
  m.reportEnabled = false
  m.playingReported = false
  m.wasPaused = false
  m.lastProgressTick = 0
  m.tickCount = 0
  m.lastCmdSeq = 0
  m.heard = 0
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
    if ojInt(ojField(payload, "quality", 0), 0) > 0 then m.quality = ojInt(payload.quality, 0)
    m.wanted = {
      sourceId: ojStr(ojField(payload, "sourceId", ""))
      audioIndex: ojField(payload, "audioIndex", invalid)
      subtitleIndex: ojField(payload, "subtitleIndex", invalid)
    }
    title = ojStr(ojField(payload, "title", "Video"))
    m.title = title
    m.overlayTitle.text = title
    m.pendingStartTicks = ojField(payload, "startTicks", 0&)
    if m.pendingStartTicks = invalid then m.pendingStartTicks = 0&
    showMessage("Loading...")
    showOverlay()
    m.tickTimer.control = "start"
    m.hideTimer.control = "start"
    queue = ojField(payload, "queue", invalid)
    if queue <> invalid then m.queue.Append(queue)
    if m.queue.Count() > 0 then
      playQueued()
    else
      fetchItemForPlayback(m.itemId, title, m.pendingStartTicks)
    end if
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
    if m.reportEnabled then
      ' Everything needed to rebuild the stream when it fails or when a
      ' track is changed on the TV.
      m.itemId = m.reportInfo.itemId
      m.selectedSourceId = m.reportInfo.mediaSourceId
      m.playSessionId = m.reportInfo.playSessionId
      m.sess = { server: m.reportInfo.server, token: m.reportInfo.token, userId: ojStr(ojField(payload, "userId", "")), deviceId: m.reportInfo.deviceId }
      m.audioIndex = m.reportInfo.audioIndex
      m.subtitleIndex = m.reportInfo.subtitleIndex
    end if
    m.received = { "url": url, "title": title, "start": startSec }
    if not ojLoadKids().on then
      startReceived()
    else if m.reportEnabled then
      ' Kids mode: look the title up first, whoever sent it.
      showMessage("Loading...")
      startTask(ojApiRequest(m.sess, "GET", "/Items/" + m.itemId, {}, invalid), "kidscheck")
    else
      showMessage("This title is not available in kids mode.")
    end if
  end if
end sub

sub startReceived()
  r = m.received
  m.tickTimer.control = "start"
  m.hideTimer.control = "start"
  startVideo(r.url, r.title, r.start)
  setupPoller()
  fetchSegments()
  fetchReceiverTracks()
  showOverlay()
end sub

function buildReportInfoFromUrl(url)
  info = ojPlaybackInfoFromUrl(url)
  out = {}
  out.server = ojStr(ojField(info, "server", ""))
  out.token = ojStr(ojField(info, "token", ""))
  out.itemId = ojStr(ojField(info, "itemId", ""))
  out.mediaSourceId = ojStr(ojField(info, "mediaSourceId", ""))
  out.playSessionId = ojStr(ojField(info, "playSessionId", ""))
  out.deviceId = ojStr(ojField(info, "deviceId", ""))
  if out.deviceId = "" then out.deviceId = ojDeviceId()
  out.audioIndex = ojInt(ojField(info, "audioIndex", -1), -1)
  out.subtitleIndex = ojInt(ojField(info, "subtitleIndex", -1), -1)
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
  ' Answers about the title before this one no longer count.
  m.playToken = m.playToken + 1
  m.prevEpisode = invalid
  m.nextEpisode = invalid
  m.itemId = itemId
  m.subWait = 0
  m.pendingTitle = title
  m.pendingStartTicks = startTicks
  if m.sess = invalid then return
  params = {}
  params.AddReplace("userId", ojStr(ojField(m.sess, "userId", "")))
  params.AddReplace("fields", "Overview,MediaSources,MediaStreams,SeriesName,SeasonName,SeriesId,ParentIndexNumber,IndexNumber,Type,UserData,RunTimeTicks")
  req = ojApiRequest(m.sess, "GET", "/Items/" + itemId, params, invalid)
  startTask(req, "item")
end sub

sub startTask(req, tag, extra = {})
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
  if extra.place <> invalid then task.place = extra.place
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
  ' Back was pressed while something was loading: do not start it now.
  if tag = "report" then
    if m.reporting = "stopped" and m.global.ojSaving > 0 then m.global.ojSaving = m.global.ojSaving - 1
    m.reporting = ""
    pumpReports()
    return
  end if
  if tag = "free" or m.stopping then return
  parts = ojSplit(rid, "|")
  token = -1
  if parts.Count() > 1 then token = ojInt(parts[1], -1)
  if token <> m.playToken then return
  if tag = "segments" then
    handleSegmentsTask(task)
    return
  end if
  if tag = "kidscheck" then
    if task.ok = true then
      m.overlayMessage.visible = false
      startReceived()
    else
      showMessage(ojTaskError(task))
    end if
    return
  end if
  if tag = "item" then
    handleItemTask(task)
  else if tag = "tracks" then
    handleReceiverTracks(task)
  else if tag = "around" then
    handleNeighbours(task)
  else if tag = "series" then
    handleSeries(task)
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
    failPlayback("Could not start playback: " + ojTaskError(task))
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
  setHeading(data)

  useTracks(m.wanted)
  m.wanted = {}
  m.noDirect = false
  m.playSessionId = ojRandomHex(16)

  m.reportInfo = {}
  m.reportInfo.server = ojStr(ojField(m.sess, "server", ""))
  m.reportInfo.token = ojStr(ojField(m.sess, "token", ""))
  m.reportInfo.itemId = m.itemId
  m.reportInfo.mediaSourceId = m.selectedSourceId
  m.reportInfo.playSessionId = m.playSessionId
  m.reportEnabled = reportInfoValid(m.reportInfo)

  url = streamUrl()
  startSec = ojTicksToSeconds(m.pendingStartTicks)
  startVideo(url, displayTitle, startSec)
  setupPoller()
  m.segments = []
  resetSkip()
  fetchSegments()
  fetchNeighbours()
  showOverlay()
end sub

' Loads the choices of a version and picks tracks: the wanted ones when they
' exist in it, otherwise the server's defaults.
sub useTracks(wanted)
  m.tracks = ojTracks(m.currentItem, ojStr(ojField(wanted, "sourceId", "")))
  m.selectedSourceId = m.tracks.sourceId
  m.audioIndex = m.tracks.audioIndex
  m.subtitleIndex = m.tracks.subtitleIndex
  want = ojField(wanted, "audioIndex", invalid)
  if want <> invalid and ojChoiceExists(m.tracks.audio, want) then m.audioIndex = want
  want = ojField(wanted, "subtitleIndex", invalid)
  if want <> invalid and ojChoiceExists(m.tracks.subs, want) then m.subtitleIndex = want
end sub

' Big line: film or series. Small line: episode, or year, rating and length.
sub setHeading(data)
  parts = []
  if ojItemType(data) = "Episode" and ojStr(ojField(data, "SeriesName", "")) <> "" then
    m.overlayTitle.text = ojStr(ojField(data, "SeriesName", ""))
    parts.Push(ojItemSubtitle(data))
    parts.Push(ojStr(ojField(data, "Name", "")))
  else
    m.overlayTitle.text = ojStr(ojField(data, "Name", m.title))
    parts.Push(ojStr(ojField(data, "ProductionYear", "")))
    parts.Push(ojStr(ojField(data, "OfficialRating", "")))
  end if
  mins = Int(ojNum(ojField(data, "RunTimeTicks", 0), 0) / 600000000.0)
  if mins > 0 then parts.Push(ojStr(mins) + " min")
  m.subline = ""
  for each part in parts
    if part <> "" then
      if m.subline <> "" then m.subline = m.subline + "  ·  "
      m.subline = m.subline + part
    end if
  end for
end sub

' A cast only brings a stream address. Ask the server for the rest, so tracks
' and information work here too. Playback does not depend on it.
sub fetchReceiverTracks()
  if not m.reportEnabled then return
  params = {}
  if m.sess.userId <> "" then params.AddReplace("userId", m.sess.userId)
  startTask(ojApiRequest(m.sess, "GET", "/Items/" + m.itemId, params, invalid), "tracks")
end sub

sub handleReceiverTracks(task)
  if task.ok <> true then return
  data = ojParseJson(task.response)
  if data = invalid or type(data) <> "roAssociativeArray" then return
  m.currentItem = data
  setHeading(data)
  audio = invalid
  if m.audioIndex >= 0 then audio = m.audioIndex
  ' No subtitle number in the address means none are drawn.
  useTracks({ sourceId: m.selectedSourceId, audioIndex: audio, subtitleIndex: m.subtitleIndex })
  if m.overlayVisible then buildButtons()
  updateOverlay()
end sub

function streamFormatForUrl(url)
  low = LCase(ojStr(url))
  if ojEndsWith(low, ".mp4") or ojIndexOf(low, "/stream.mp4") >= 0 then return "mp4"
  if ojIndexOf(low, "/stream.mkv") >= 0 then return "mkv"
  return "hls"
end function

sub startVideo(url, title, startSec)
  m.currentUrl = url
  m.currentTitle = title
  m.playingReported = false
  m.loadStartSec = startSec
  m.lastGoodSec = startSec
  m.stallTicks = 0
  m.goodTicks = 0
  m.stalls = []
  m.quietUntil = m.tickCount + 12
  m.failed = false
  content = CreateObject("roSGNode", "ContentNode")
  content.url = url
  content.streamFormat = streamFormatForUrl(url)
  content.title = title
  if startSec > 0 then content.playStart = startSec
  m.video.content = content
  m.video.visible = true
  m.video.control = "play"
  if m.attempt = 0 then showMessage("Loading...")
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
  ' Comparing two nodes with <> halts the whole channel.
  if poller = invalid or m.poller = invalid then return
  if not poller.isSameNode(m.poller) then return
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
  ' The phone numbers its commands: one that comes both ways is obeyed once.
  id = ojInt(ojField(c, "seq", 0), 0)
  if id > 0 then
    if id <= m.heard then return
    m.heard = id
  end if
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
  updatePollerStatus()
end sub

sub onVideoState()
  st = ojStr(m.video.state)
  ojLog("video state: " + st)
  if m.top.inSync and (st = "playing" or st = "buffering") then reportSync(st = "playing")
  if st = "playing" then
    m.leaving = false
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
    ' A late word from the video before this one is not the end of this one.
    if not m.leaving then
      if ojReallyEnded(m.lastGoodSec + 2, videoLength()) then
        handleFinished()
      else
        goOnAfterBreak()
      end if
    end if
  else if st = "error" then
    recover(videoErrorText())
  end if
  if m.overlayVisible then buildButtons()
  updateOverlay()
  updateSkip()
  updatePollerStatus()
end sub

function videoErrorText()
  text = ojTrim(ojStr(m.video.errorMsg))
  code = ojInt(m.video.errorCode, 0)
  if text = "" then text = "the video could not be played"
  if code <> 0 then text = text + " (" + ojStr(code) + ")"
  return text
end function

' Called when the stream fails or stops moving: carries on from the same place
' in another way, and gives up after four tries. A chosen quality stays.
sub recover(reason)
  if m.stopping or m.failed then return
  m.attempt = m.attempt + 1
  ojLog("playback trouble " + ojStr(m.attempt) + ": " + reason)
  at = m.lastGoodSec
  if not m.reportEnabled then
    if m.attempt > 1 then
      failPlayback("Playback failed: " + reason)
    else
      startVideo(m.currentUrl, m.title, at)
    end if
    return
  end if
  if m.attempt > 4 then
    failPlayback("Playback failed: " + reason)
    return
  end if
  if m.direct then
    ' The file itself did not work here: let the server convert it first.
    m.noDirect = true
  else if not m.line.noHevc and ojIndexOf(m.currentUrl, "hevc") >= 0 then
    m.line.noHevc = true
  else if m.quality = 0 and m.line.level < ojQualityLevels().Count() - 1 then
    m.line.level = m.line.level + 1
  end if
  showMessage("That stream had a problem. Trying another way...")
  playFrom(at)
end sub

sub failPlayback(reason)
  m.failed = true
  m.failReason = reason
  m.video.control = "stop"
  if m.playingReported then sendReport("stopped")
  m.playingReported = false
  closeMenu()
  hideOverlay()
  showMessage(reason + Chr(10) + "OK: try again    Back: exit")
  updatePollerStatus()
end sub

sub retryAfterFailure()
  m.failed = false
  m.attempt = 0
  m.line.level = 0
  m.noDirect = false
  if m.reportEnabled and m.selectedSourceId <> "" then
    playFrom(m.lastGoodSec)
  else if m.mode = "client" then
    fetchItemForPlayback(m.itemId, m.title, m.pendingStartTicks)
  else
    startVideo(m.currentUrl, m.title, m.lastGoodSec)
  end if
end sub

' The original file when this Roku can play it as it is, otherwise a stream
' converted by the server.
function streamUrl()
  m.direct = false
  if qualityLevel() = 0 and not m.noDirect then
    url = directPlayUrl()
    if url <> "" then
      m.direct = true
      return url
    end if
  end if
  source = invalid
  hevc = false
  if m.tracks <> invalid then
    source = m.tracks.source
    if source <> invalid and not m.line.noHevc then
      for each s in ojStreamList(ojField(source, "MediaStreams", invalid), "Video")
        if playsHevc(s) then hevc = true
      end for
    end if
  end if
  return ojPlaybackUrl(m.sess, m.itemId, m.selectedSourceId, m.playSessionId, m.audioIndex, m.subtitleIndex, qualityLevel(), source, hevc)
end function

function directPlayUrl()
  if m.tracks = invalid or m.subtitleIndex >= 0 then return ""
  ms = m.tracks.source
  if ms = invalid then return ""
  ext = LCase(ojStr(ojField(ms, "Container", "")))
  if ojIndexOf(ext, "mp4") >= 0 then ext = "mp4"
  if ext <> "mp4" and ext <> "mkv" then return ""
  streams = ojField(ms, "MediaStreams", invalid)
  if streams = invalid then return ""
  videoOk = false
  audioOk = false
  firstAudio = true
  for each s in streams
    kind = ojStr(ojField(s, "Type", ""))
    codec = LCase(ojStr(ojField(s, "Codec", "")))
    if kind = "Video" and codec = "h264" and ojInt(ojField(s, "BitDepth", 8), 8) <= 8 then videoOk = true
    if kind = "Video" and playsHevc(s) then videoOk = true
    if kind = "Audio" then
      ' The file plays its first sound track. Any other needs the server.
      if firstAudio and ojInt(ojField(s, "Index", -1), -1) = m.audioIndex then
        audioOk = (codec = "aac" or codec = "ac3" or codec = "eac3" or codec = "mp3")
      end if
      firstAudio = false
    end if
  end for
  if not videoOk or not audioOk then return ""
  params = { "static": "true", "MediaSourceId": m.selectedSourceId, "ApiKey": ojStr(ojField(m.sess, "token", "")) }
  return ojMakeUrl(ojField(m.sess, "server", ""), "/Videos/" + m.itemId + "/stream." + ext, params)
end function

' Rebuilds the stream from the current choices and starts it at a position.
sub playFrom(seconds)
  stopEncoding()
  m.playSessionId = ojRandomHex(16)
  m.reportInfo.playSessionId = m.playSessionId
  m.reportInfo.mediaSourceId = m.selectedSourceId
  url = streamUrl()
  startVideo(url, m.title, seconds)
end sub

' Frees the server from converting a stream nobody watches any more.
sub stopEncoding()
  if not m.reportEnabled or m.playSessionId = "" or m.direct then return
  params = { deviceId: ojStr(ojField(m.sess, "deviceId", "")), playSessionId: m.playSessionId }
  startTask(ojApiRequest(m.sess, "DELETE", "/Videos/ActiveEncodings", params, invalid), "free")
end sub

sub handleFinished()
  resetSkip()
  closing()
  if m.queue.Count() > 0 then
    m.attempt = 0
    playQueued()
    return
  end if
  if m.nextEpisode <> invalid then
    playEpisode(m.nextEpisode, 0&)
    return
  end if
  showMessage("Finished. Press Back to return.")
end sub

' a show in the queue becomes its episodes, unwatched ones first in line
sub playQueued()
  entry = m.queue.Shift()
  if entry = invalid then
    showMessage("Nothing to play here. Press Back to return.")
    return
  end if
  if entry.type = "Series" then
    params = { "userId": ojStr(m.sess.userId) }
    startTask(ojApiRequest(m.sess, "GET", "/Shows/" + entry.id + "/Episodes", params, invalid), "series")
  else
    fetchItemForPlayback(entry.id, "Up next", 0&)
  end if
end sub

sub handleSeries(task)
  found = []
  if task.ok = true then found = ojParseItems(ojParseJson(task.response))
  eps = []
  for each e in found
    seen = false
    if e.UserData <> invalid then seen = e.UserData.Played = true
    if eps.Count() > 0 or not seen then eps.Push({ "id": e.Id, "type": "Episode" })
  end for
  if eps.Count() = 0 then
    for each e in found
      eps.Push({ "id": e.Id, "type": "Episode" })
    end for
  end if
  eps.Append(m.queue)
  m.queue = eps
  playQueued()
end sub

function currentPositionSeconds()
  st = ojStr(m.video.state)
  if st = "finished" then return videoLength()
  if m.loadStartSec > 5 then return m.loadStartSec
  cur = ojNum(m.video.position, 0)
  ' While a stream opens the video says 0, which is not where watching stopped.
  if cur <= 0 and (st <> "playing" and st <> "paused" or m.lastGoodSec > 3) then cur = m.lastGoodSec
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
  posTicks = ojSecondsFloatToTicks(seekPlace())
  paused = false
  if kind = "progress" then paused = isVideoPaused()
  body = ojPlaybackBody(itemId, ojStr(ojField(m.reportInfo, "mediaSourceId", "")), ojStr(ojField(m.reportInfo, "playSessionId", "")), posTicks, paused)
  if m.direct then body.AddReplace("PlayMethod", "DirectPlay")
  if m.tracks <> invalid then
    if m.audioIndex >= 0 then body.AddReplace("AudioStreamIndex", m.audioIndex)
    if m.subtitleIndex >= 0 then body.AddReplace("SubtitleStreamIndex", m.subtitleIndex)
  end if
  path = "/Sessions/Playing/Progress"
  if kind = "playing" then
    path = "/Sessions/Playing"
  else if kind = "stopped" then
    path = "/Sessions/Playing/Stopped"
  end if
  server = ojStr(ojField(m.reportInfo, "server", ""))
  token = ojStr(ojField(m.reportInfo, "token", ""))
  req = ojRequestTo(server, token, "POST", path, invalid, body)
  req.timeout = 8000
  entry = { "kind": kind, "req": req, "extra": {} }
  if kind = "stopped" then
    m.global.ojSaving = m.global.ojSaving + 1
    uid = ojStr(ojField(m.sess, "userId", ""))
    if uid <> "" then
      entry.extra.place = { "server": server, "token": token, "userId": uid, "itemId": itemId, "ticks": posTicks, "length": videoLength(), "at": CreateObject("roDateTime").ToISOString() }
    end if
  end if
  ' One at a time and in order: an older place must not arrive after a newer one.
  waiting = []
  for each r in m.reports
    if r.kind <> "progress" then waiting.Push(r)
  end for
  waiting.Push(entry)
  m.reports = waiting
  pumpReports()
end sub

sub onTick()
  m.tickCount = m.tickCount + 1
  if m.toastUntilTick > 0 and m.tickCount >= m.toastUntilTick then
    m.overlayToast.visible = false
    m.toastUntilTick = 0
  end if
  updateOverlay()
  updateSkip()
  watchStream()
  waitForSubtitle()
  if m.menuKind = "info" then drawInfo()
  updatePollerStatus()
  if ojStr(m.video.state) = "playing" and (m.tickCount - m.lastProgressTick) >= 5 then
    m.lastProgressTick = m.tickCount
    sendReport("progress")
  end if
end sub

' Runs every second: remembers the last good place and notices dead streams.
sub watchStream()
  st = ojStr(m.video.state)
  if st = "playing" then
    m.stallTicks = 0
    at = ojNum(m.video.position, 0)
    if at > 0 and m.loadStartSec > 5 and at < m.loadStartSec - 15 then
      ' The stream opened at its beginning instead of the place it was asked for.
      target = m.loadStartSec
      m.loadStartSec = 0
      m.landed = { at: target, clock: CreateObject("roTimespan") }
      m.video.seek = target
    else if at > 0 then
      m.loadStartSec = 0
      m.lastGoodSec = seekPlace()
    end if
    ' A minute of normal playback earns a fresh set of retries.
    m.goodTicks = m.goodTicks + 1
    if m.goodTicks >= 60 then m.attempt = 0
    if m.goodTicks >= m.line.wait then
      m.goodTicks = 0
      tryBetter()
    end if
  else if st = "buffering" then
    ' Only a stop in the middle counts, not the start or a jump.
    if m.stallTicks = 0 and m.goodTicks > 3 then noteStall(false)
    m.goodTicks = 0
    m.stallTicks = m.stallTicks + 1
    if m.stallTicks = 12 then noteStall(true)
    if m.stallTicks >= 45 then
      m.stallTicks = 0
      recover("the stream stopped arriving")
    end if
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
  end if
  if m.failed then state = "error"
  if m.stopping then state = "stopped"
  s = {}
  s.AddReplace("position", currentPositionSeconds())
  s.AddReplace("duration", ojNum(m.video.duration, 0))
  s.AddReplace("paused", paused)
  s.AddReplace("state", state)
  s.AddReplace("title", m.title)
  s.AddReplace("heard", m.heard)
  if m.failed then s.AddReplace("error", m.failReason)
  return FormatJson(s)
end function

sub showOverlay()
  if not m.overlayVisible then
    m.focusArea = "bar"
    m.buttonId = "play"
  end if
  m.overlayVisible = true
  m.controls.visible = true
  accent = ojThemesUi()[ojThemeIndex()].c[1]
  m.fill.color = accent
  m.overlayToast.color = accent
  m.hideTimer.control = "stop"
  m.hideTimer.control = "start"
  buildButtons()
  updateOverlay()
  updateSkip()
end sub

sub hideOverlay()
  m.overlayVisible = false
  m.controls.visible = false
  m.focusArea = "bar"
  m.hideTimer.control = "stop"
  updateSkip()
end sub

sub onHideTimer()
  if ojStr(m.video.state) = "paused" or m.menuKind <> "" then return
  hideOverlay()
end sub

' Playing on the left, choices on the right, small enough to see the film.
sub buildButtons()
  play = { id: "play", icon: "pause", text: "Pause" }
  if ojStr(m.video.state) = "paused" then play = { id: "play", icon: "play_arrow", text: "Play" }
  defs = []
  if m.prevEpisode <> invalid then defs.Push({ id: "prev", icon: "skip_previous", text: "Previous episode" })
  defs.Push({ id: "restart", icon: "replay", text: "Start over" })
  defs.Push({ id: "back", icon: "replay_10", text: "Back 10 seconds" })
  defs.Push(play)
  defs.Push({ id: "fwd", icon: "forward_10", text: "Forward 10 seconds" })
  if m.nextEpisode <> invalid or m.queue.Count() > 0 then defs.Push({ id: "next", icon: "skip_next", text: "Next episode" })
  x = 44
  for each d in defs
    d.x = x
    x = x + 66
  end for
  right = []
  if m.tracks <> invalid then
    if m.tracks.audio.Count() > 0 then right.Push({ id: "audio", icon: "audiotrack", text: "Audio" })
    if m.reportEnabled or m.tracks.subs.Count() > 1 then right.Push({ id: "subs", icon: "subtitles", text: "Subtitles" })
    right.Push({ id: "video", icon: "high_quality", text: "Quality" })
  end if
  right.Push({ id: "info", icon: "info", text: "Info" })
  x = 1236 + 14 - right.Count() * 66
  for each d in right
    d.x = x
    x = x + 66
  end for
  defs.Append(right)
  m.buttons = defs
  if buttonAt() < 0 then m.buttonId = "play"
  look = { back: "0xFFFFFF38", ink: "0xFFFFFFFF", onBack: "0xFFFFFFFF", onInk: "0x101014FF" }
  ojEmpty(m.buttonRow)
  for each d in defs
    ojButton(m.buttonRow, d.x, 0, d.icon, d.text, m.focusArea = "buttons" and d.id = m.buttonId, false, look)
  end for
end sub

sub updateOverlay()
  if not m.overlayVisible then return
  cur = seekPlace()
  if m.seek <> invalid then cur = m.seek.to
  dur = ojNum(m.video.duration, 0)
  m.overlayPos.text = ojFormatTime(cur)
  st = ojStr(m.video.state)
  m.overlaySub.text = m.subline
  m.overlayClock.text = ojClock(0)
  ratio = 0.0
  left = ""
  ends = ""
  if dur > 0 then
    ratio = cur / dur
    if ratio > 1 then ratio = 1.0
    left = "-" + ojFormatTime(dur - cur)
    ends = "Ends at " + ojClock(dur - cur)
  end if
  if st = "paused" then
    ends = "Paused"
  else if st = "buffering" then
    ends = "Buffering"
  end if
  m.overlayLeft.text = left
  m.overlayEnds.text = ends
  m.fill.width = 960 * ratio
  size = 14
  if m.focusArea = "bar" then size = 24
  m.knob.width = size
  m.knob.height = size
  m.knob.translation = [160 + 960 * ratio - size / 2, 575 - size / 2]
  drawSeek(160 + 960 * ratio)
end sub

sub showToast(text)
  m.overlayToast.text = text
  m.overlayToast.visible = true
  m.toastUntilTick = m.tickCount + 3
end sub

' ---- side panel: audio, subtitles, video and info
sub openMenu(kind)
  m.menuKind = kind
  m.menuItems = []
  m.menuPos = 0
  m.menuCurrent = -1
  if kind = "audio" or kind = "subs" then
    choices = m.tracks.audio
    current = m.audioIndex
    if kind = "subs" then
      choices = m.tracks.subs
      current = m.subtitleIndex
    end if
    for i = 0 to choices.Count() - 1
      m.menuItems.Push(choices[i].label)
      if choices[i].index = current then m.menuCurrent = i
    end for
    m.menuPos = m.menuCurrent
    if kind = "subs" and m.reportEnabled then m.menuItems.Push("Find more online...")
  else if kind = "found" then
    for each f in m.found
      m.menuItems.Push(f.label)
    end for
  else if kind = "language" then
    languages = ojSubtitleLanguages()
    for i = 0 to languages.Count() - 1
      m.menuItems.Push(languages[i].label)
      if languages[i].id = m.subLanguage then m.menuCurrent = i
    end for
    m.menuPos = m.menuCurrent
  else if kind = "video" then
    m.videoChoices = ojVideoChoices(m.tracks)
    for i = 0 to m.videoChoices.Count() - 1
      m.menuItems.Push(m.videoChoices[i].label)
      if isCurrentVideoChoice(m.videoChoices[i]) then m.menuPos = i
    end for
  end if
  if m.menuPos < 0 then m.menuPos = 0
  m.hideTimer.control = "stop"
  if kind = "info" then drawInfo() else drawMenu()
end sub

function isCurrentVideoChoice(choice)
  if choice.kind = "source" then return choice.id = m.selectedSourceId
  return choice.id = ojStr(m.quality)
end function

sub drawMenu()
  names = { audio: "Audio", subs: "Subtitles", video: "Quality", found: "Found: " + ojLanguageName(m.subLanguage), language: "Language" }
  marked = m.menuCurrent
  if m.menuKind = "video" then
    for i = 0 to m.videoChoices.Count() - 1
      if isCurrentVideoChoice(m.videoChoices[i]) then marked = i
    end for
  end if
  ojPanel(m.menu, names[m.menuKind], m.menuItems, m.menuPos, marked)
end sub

sub drawInfo()
  ojPanel(m.menu, "Info", [], 0, -1)
  overview = ""
  if m.currentItem <> invalid then overview = ojStr(ojField(m.currentItem, "Overview", ""))
  if overview = "" then overview = m.title
  about = ojText(m.menu, 30, 100, 380, 200, overview, "font:SmallSystemFont", "0xE4E4EAFF")
  about.wrap = true
  lines = infoLines()
  for i = 0 to lines.Count() - 1
    ojText(m.menu, 30, 316 + i * 56, 380, 24, lines[i].name, "font:SmallestSystemFont", "0x9A9AA5FF")
    ojText(m.menu, 30, 337 + i * 56, 380, 30, lines[i].value, "font:SmallBoldSystemFont", "0xFFFFFFFF")
  end for
end sub

function infoLines()
  lines = []
  playing = ojQualityLevels()[qualityLevel()].label
  if m.quality = 0 and m.line.level > 0 then playing = "Automatic: " + playing
  if m.direct then playing = "Original file"
  info = m.video.streamInfo
  if info <> invalid then
    rate = ojNum(ojField(info, "streamBitrate", 0), 0)
    if rate > 0 then playing = playing + "  ·  " + ojMbps(rate)
  end if
  lines.Push({ name: "PLAYING", value: playing })
  if m.tracks <> invalid then
    src = m.tracks.source
    if src <> invalid then
      video = ojStreamList(ojField(src, "MediaStreams", invalid), "Video")
      if video.Count() > 0 then lines.Push({ name: "VIDEO FILE", value: ojStreamLabel(video[0]) })
      file = UCase(ojStr(ojField(src, "Container", "")))
      rate = ojNum(ojField(src, "Bitrate", 0), 0)
      if rate > 0 then file = file + "  ·  " + ojMbps(rate)
      if file <> "" then lines.Push({ name: "FILE", value: file })
    end if
    label = ojChoiceLabel(m.tracks.audio, m.audioIndex)
    if label <> "" then lines.Push({ name: "AUDIO", value: label })
    lines.Push({ name: "SUBTITLES", value: ojChoiceLabel(m.tracks.subs, m.subtitleIndex) })
  end if
  if m.sess <> invalid then lines.Push({ name: "SERVER", value: ojStr(ojField(m.sess, "server", "")) })
  return lines
end function

function ojMbps(bits)
  tenths = Int(bits / 100000.0 + 0.5)
  whole = Int(tenths / 10)
  return ojStr(whole) + "." + ojStr(tenths - whole * 10) + " Mbps"
end function

sub closeMenu()
  m.menuKind = ""
  m.menu.visible = false
end sub

sub chooseMenuItem()
  kind = m.menuKind
  i = m.menuPos
  label = m.menuItems[i]
  if kind = "subs" and i >= m.tracks.subs.Count() then
    closeMenu()
    findSubtitles()
    return
  else if kind = "language" then
    closeMenu()
    m.subLanguage = ojSubtitleLanguages()[i].id
    searchSubtitles()
    return
  else if kind = "found" then
    closeMenu()
    if m.found[i].id = "" then
      openMenu("language")
    else
      showOverlay()
      showToast("Downloading subtitles...")
      startTask(ojSubtitleDownloadRequest(m.sess, subtitleItem(), m.found[i].id), "subget")
    end if
    return
  end if
  if kind = "audio" then
    m.audioIndex = m.tracks.audio[i].index
  else if kind = "subs" then
    m.subtitleIndex = m.tracks.subs[i].index
  else if m.videoChoices[i].kind = "source" then
    ' Stream numbers differ between versions, so tracks start from defaults.
    useTracks({ sourceId: m.videoChoices[i].id })
  else
    m.quality = ojInt(m.videoChoices[i].id, 0)
    m.line.picked = m.quality
    m.line.level = 0
    m.line.wait = 150
    m.noDirect = false
  end if
  closeMenu()
  m.attempt = 0
  playFrom(currentPositionSeconds())
  showOverlay()
  showToast(label)
end sub

' ---- subtitles from the internet. The video keeps playing meanwhile.
' Another version of a film is an item of its own on the server.
function subtitleItem()
  if m.tracks <> invalid and m.tracks.sources.Count() > 1 and m.selectedSourceId <> "" then return m.selectedSourceId
  return m.itemId
end function

sub findSubtitles()
  if m.subLanguage <> "" then
    searchSubtitles()
    return
  end if
  showOverlay()
  showToast("Searching for subtitles...")
  startTask(ojApiRequest(m.sess, "GET", "/Users/Me", invalid, invalid), "me")
end sub

sub searchSubtitles()
  showOverlay()
  showToast("Searching for " + ojLanguageName(m.subLanguage) + " subtitles...")
  startTask(ojSubtitleSearchRequest(m.sess, subtitleItem(), m.subLanguage), "subsearch")
end sub

sub handleSubtitleSearch(task)
  if m.failed then return
  if task.ok <> true then
    showOverlay()
    showToast(ojSubtitleProblem(task))
    return
  end if
  m.found = ojFoundSubtitles(ojParseJson(task.response))
  showOverlay()
  if m.found.Count() = 1 then showToast("None found. The server needs a subtitle plugin such as Open Subtitles.")
  openMenu("found")
end sub

sub handleSubtitleSaved(task)
  showOverlay()
  if task.ok <> true then
    showToast(ojSubtitleProblem(task))
    return
  end if
  showToast("Adding subtitles...")
  ' The server lists the new file after a moment: look every 3 seconds.
  m.subWait = 30
end sub

sub waitForSubtitle()
  if m.subWait <= 0 then return
  m.subWait = m.subWait - 1
  if m.subWait mod 3 <> 0 then return
  if m.subWait = 0 then
    showToast("Subtitles saved. They will be here the next time you play this.")
    return
  end if
  params = { "userId": ojStr(ojField(m.sess, "userId", "")) }
  if params.userId = "" then params = {}
  params.AddReplace("fields", "Overview,MediaSources,MediaStreams")
  startTask(ojApiRequest(m.sess, "GET", "/Items/" + m.itemId, params, invalid), "subcheck")
end sub

sub handleSubtitleCheck(task)
  if m.subWait <= 0 or m.failed or task.ok <> true then return
  data = ojParseJson(task.response)
  if data = invalid or type(data) <> "roAssociativeArray" then return
  if ojStr(ojField(data, "Id", "")) <> m.itemId then return
  after = ojTracks(data, m.selectedSourceId)
  added = ojNewSubtitle(m.tracks.subs, after.subs)
  if added < 0 then return
  m.subWait = 0
  m.currentItem = data
  m.audioIndex = ojSameTrack(m.tracks.audio, after.audio, m.audioIndex)
  m.tracks = after
  m.subtitleIndex = added
  closeMenu()
  m.attempt = 0
  playFrom(currentPositionSeconds())
  showOverlay()
  showToast(ojChoiceLabel(after.subs, added))
end sub

' ---- skip intro / outro / recap
sub fetchSegments()
  if not m.reportEnabled then return
  req = ojRequestTo(m.reportInfo.server, m.reportInfo.token, "GET", "/MediaSegments/" + m.reportInfo.itemId, invalid, invalid)
  startTask(req, "segments")
end sub

sub handleSegmentsTask(task)
  if task.ok <> true then return
  items = ojParseItems(ojParseJson(task.response))
  m.segments = []
  for each it in items
    kind = ojStr(ojField(it, "Type", ""))
    if kind = "Intro" or kind = "Outro" or kind = "Recap" then
      startSec = ojTicksToSeconds(ojField(it, "StartTicks", 0&))
      endSec = ojTicksToSeconds(ojField(it, "EndTicks", 0&))
      m.segments.Push({ kind: kind, startSec: startSec, endSec: endSec })
    end if
  end for
end sub

sub resetSkip()
  m.skipTimer.control = "stop"
  m.skipFade.control = "stop"
  m.skipIndex = -1
  m.skipExpired = false
  m.skipGroup.visible = false
end sub

sub updateSkip()
  st = ojStr(m.video.state)
  if st <> "playing" and st <> "paused" then return
  cur = currentPositionSeconds()
  found = -1
  for i = 0 to m.segments.Count() - 1
    if cur >= m.segments[i].startSec and cur < m.segments[i].endSec - 2 then found = i
  end for
  if found < 0 then
    if m.skipIndex >= 0 then resetSkip()
    if m.focusArea = "skip" then m.focusArea = "bar"
    return
  end if
  if found <> m.skipIndex then
    resetSkip()
    m.skipIndex = found
    m.skipLabel.text = "Skip " + m.segments[found].kind
    m.skipGroup.opacity = 1.0
    m.skipGroup.visible = true
    m.skipTimer.control = "start"
  else if m.skipExpired then
    ' After fading it comes back only while the controls are open.
    m.skipFade.control = "stop"
    m.skipGroup.opacity = 1.0
    m.skipGroup.visible = m.overlayVisible
  end if
  if m.overlayVisible then
    m.skipGroup.translation = [1020, 440]
  else
    m.skipGroup.translation = [1020, 600]
  end if
  ' White when OK will press it, dark when the focus is elsewhere.
  if not m.overlayVisible or m.focusArea = "skip" then
    m.skipBg.color = "0xFFFFFFFF"
    m.skipLabel.color = "0x101828FF"
  else
    m.skipBg.color = "0x2A3350FF"
    m.skipLabel.color = "0xFFFFFFFF"
  end if
end sub

sub onSkipTimer()
  m.skipExpired = true
  if not m.overlayVisible then m.skipFade.control = "start"
end sub

function skipAvailable()
  if m.skipIndex < 0 or not m.skipGroup.visible then return false
  return m.overlayVisible or not m.skipExpired
end function

sub doSkip()
  target = m.segments[m.skipIndex].endSec
  resetSkip()
  m.focusArea = "bar"
  doSeekTo(target)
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
  if m.top.inSync then
    path = "Pause"
    if st = "paused" then path = "Unpause"
    m.top.syncRequest = { "path": path, "body": {} }
    showOverlay()
    if not m.top.noSocket then return
  end if
  if st = "playing" then
    m.video.control = "pause"
  else if st = "paused" then
    m.video.control = "resume"
  end if
  showOverlay()
end sub

' Skips add up on screen and become one jump: 10 seconds a press, five minutes at most.
' On the time bar there is no limit and it speeds up. Same rules as tv/src/seek.ts.
sub addSeek(dir, bar)
  if m.seek = invalid then
    here = seekPlace()
    m.seek = { bar: bar, from: here, to: here, presses: 0, dir: dir, sent: false }
  end if
  s = m.seek
  if s.dir <> dir then s.presses = 0
  s.dir = dir
  s.presses = s.presses + 1
  s.sent = false
  dur = ojNum(m.video.duration, 0)
  by = 10
  if s.bar and s.presses > 5 then by = 30
  if s.bar and s.presses > 15 then by = 60
  if s.bar and s.presses > 40 and dur / 60 > 60 then by = Int(dur / 60)
  t = s.to + dir * by
  if not s.bar then
    if t > s.from + 300 then t = s.from + 300
    if t < s.from - 300 then t = s.from - 300
  end if
  if dur > 0 and t > dur - 1 then t = dur - 1
  if t < 0 then t = 0
  s.to = t
  m.seekTimer.control = "stop"
  m.seekTimer.duration = 0.6
  if s.bar then m.seekTimer.duration = 2
  m.seekTimer.control = "start"
  showOverlay()
end sub

' One press, and more of them for as long as the button stays down.
sub pressSeek(dir, bar)
  addSeek(dir, bar)
  m.holdDir = dir
  m.holdTimer.control = "stop"
  m.holdTimer.duration = 0.5
  m.holdTimer.control = "start"
end sub

sub onHoldTimer()
  if m.holdDir = 0 or m.seek = invalid then return
  addSeek(m.holdDir, m.seek.bar)
  m.holdTimer.duration = 0.12
  m.holdTimer.control = "start"
end sub

sub stopHold()
  m.holdDir = 0
  m.holdTimer.control = "stop"
end sub

sub onSeekTimer()
  if m.seek = invalid then return
  if m.seek.sent then
    m.seek = invalid
    updateOverlay()
  else
    commitSeek()
  end if
end sub

sub commitSeek()
  s = m.seek
  if s = invalid or s.sent then return
  doSeekTo(s.to)
  s.sent = true
  m.seek = s
  m.seekTimer.duration = 0.8
  m.seekTimer.control = "start"
  updateOverlay()
end sub

function seekWaits()
  if m.seek = invalid then return false
  return not m.seek.sent
end function

sub clearSeek()
  stopHold()
  m.seekTimer.control = "stop"
  m.seek = invalid
  m.seekBox.visible = false
end sub

' The video needs a moment to arrive; until then it is where it jumped to.
function seekPlace()
  cur = currentPositionSeconds()
  if m.landed = invalid then return cur
  if m.landed.clock.TotalMilliseconds() < 4000 and Abs(cur - m.landed.at) > 6 then return m.landed.at
  return cur
end function

sub drawSeek(x)
  m.seekBox.visible = (m.seek <> invalid)
  m.overlayTitle.visible = (m.seek = invalid)
  m.overlaySub.visible = (m.seek = invalid)
  m.seekHint.text = ""
  if m.seek = invalid then
    return
  end if
  s = m.seek
  n = Int(s.to - s.from + 0.5)
  sum = "+" + n.ToStr() + " s"
  if n < 0 then sum = n.ToStr() + " s"
  if s.bar then
    m.seekText.text = ojFormatTime(s.to) + "   (" + sum + ")"
    if not s.sent then m.seekHint.text = "OK: play from here    Back: cancel"
  else
    m.seekText.text = sum + "   " + ojFormatTime(s.to)
  end if
  left = x - 140
  if left < 40 then left = 40
  if left > 960 then left = 960
  m.seekBox.translation = [left, 498]
end sub

sub doSeekTo(target)
  clearSeek()
  dur = ojNum(m.video.duration, 0)
  t = target
  if t < 0 then t = 0
  if dur > 0 and t > dur - 1 then t = dur - 1
  if t < 0 then t = 0
  if m.top.inSync and not m.fromSync then
    m.top.syncRequest = { "path": "Seek", "body": { "PositionTicks": secondsToTicks(t) } }
    showOverlay()
    if not m.top.noSocket then return
  end if
  m.landed = { at: t, clock: CreateObject("roTimespan") }
  m.lastGoodSec = t
  m.loadStartSec = 0
  m.quietUntil = m.tickCount + 12
  m.goodTicks = 0
  ' The server hears about the new place in two seconds, not at the next regular time.
  m.lastProgressTick = m.tickCount - 3
  m.video.seek = t
  showOverlay()
end sub

sub stopAndExit()
  if m.stopping then return
  m.stopping = true
  clearSeek()
  cur = currentPositionSeconds()
  dur = ojNum(m.video.duration, 0)
  if m.playingReported then sendReport("stopped")
  stopEncoding()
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
  if not press then
    stopHold()
    return false
  end if
  if m.mode = "" then return false
  k = LCase(ojStr(key))
  if m.stopping then
    if k = "back" then return true
  end if
  if k = "back" then
    if m.menuKind <> "" then
      closeMenu()
      showOverlay()
      return true
    end if
    if seekWaits() then
      clearSeek()
      showOverlay()
      return true
    end if
    if m.overlayVisible and ojStr(m.video.state) = "playing" then
      hideOverlay()
      return true
    end if
    stopAndExit()
    return true
  end if
  if m.failed then
    if k = "ok" or k = "select" or k = "play" then
      retryAfterFailure()
      return true
    end if
    return false
  end if
  if m.menuKind = "info" then
    if k = "ok" or k = "left" or k = "options" then
      closeMenu()
      showOverlay()
    end if
    return true
  end if
  if m.menuKind <> "" then
    if k = "up" and m.menuPos > 0 then
      m.menuPos = m.menuPos - 1
      drawMenu()
    else if k = "down" and m.menuPos < m.menuItems.Count() - 1 then
      m.menuPos = m.menuPos + 1
      drawMenu()
    else if k = "ok" then
      chooseMenuItem()
    else if k = "left" then
      closeMenu()
      showOverlay()
    end if
    return true
  end if
  if k = "play" then
    togglePause()
  else if k = "replay" or k = "instantreplay" or k = "rewind" then
    pressSeek(-1, false)
  else if k = "fastforward" then
    pressSeek(1, false)
  else if not m.overlayVisible then
    if k = "ok" and skipAvailable() then
      doSkip()
    else if k = "ok" then
      togglePause()
    else if k = "left" then
      pressSeek(-1, false)
    else if k = "right" then
      pressSeek(1, false)
    else if k = "up" or k = "down" or k = "options" then
      showOverlay()
      m.focusArea = "buttons"
      if k = "up" then m.focusArea = "bar"
      showOverlay()
    else
      return false
    end if
  else
    if k = "options" then
      hideOverlay()
      return true
    else if k = "up" then
      if m.focusArea = "buttons" then
        m.focusArea = "bar"
      else if skipAvailable() then
        m.focusArea = "skip"
      end if
    else if k = "down" then
      if m.focusArea = "skip" then
        m.focusArea = "bar"
      else
        m.focusArea = "buttons"
      end if
    else if k = "left" or k = "right" then
      if m.focusArea = "buttons" then
        at = buttonAt()
        if k = "left" and at > 0 then m.buttonId = m.buttons[at - 1].id
        if k = "right" and at < m.buttons.Count() - 1 then m.buttonId = m.buttons[at + 1].id
      else if m.focusArea = "bar" then
        if k = "left" then pressSeek(-1, true) else pressSeek(1, true)
      end if
    else if k = "ok" then
      if m.focusArea = "skip" then
        doSkip()
      else if m.focusArea = "bar" and seekWaits() then
        commitSeek()
      else if m.focusArea = "bar" then
        togglePause()
      else
        id = m.buttonId
        if id = "back" then
          pressSeek(-1, false)
        else if id = "play" then
          togglePause()
        else if id = "fwd" then
          pressSeek(1, false)
        else if id = "restart" then
          doSeekTo(0)
        else if id = "next" or id = "prev" then
          leaveFor(id)
          return true
        else
          openMenu(id)
          return true
        end if
      end if
    else
      return false
    end if
    showOverlay()
  end if
  return true
end function

' ---- SyncPlay
function secondsToTicks(sec)
  t& = Int(sec)
  return t& * 10000000&
end function

sub reportSync(isReady)
  if m.top.entryId = "" then return
  path = "Buffering"
  if isReady then path = "Ready"
  now = CreateObject("roDateTime")
  m.top.syncRequest = { "path": path, "body": { "When": now.ToISOString(), "PositionTicks": secondsToTicks(currentPositionSeconds()), "IsPlaying": true, "PlaylistItemId": m.top.entryId } }
end sub

sub onSyncCommand()
  c = m.top.syncCommand
  name = ojStr(c.Command)
  target = ojTicksToSeconds(ojField(c, "PositionTicks", 0))
  m.fromSync = true
  if name = "Hold" or name = "Go" then
    if m.lastPeerSeek = invalid then m.lastPeerSeek = CreateObject("roTimespan") : m.peerSeeked = false
    if Abs(currentPositionSeconds() - target) > 5 and (not m.peerSeeked or m.lastPeerSeek.TotalSeconds() >= 15) then
      doSeekTo(target)
      m.peerSeeked = true
      m.lastPeerSeek.Mark()
    end if
    st = ojStr(m.video.state)
    if name = "Hold" and st = "playing" then m.video.control = "pause"
    if name = "Go" and st = "paused" then m.video.control = "resume"
  else if name = "Stop" then
    stopAndExit()
  else
    if name = "Seek" or Abs(currentPositionSeconds() - target) > 2 then doSeekTo(target)
    if name = "Unpause" then
      m.video.control = "resume"
    else
      m.video.control = "pause"
      if name = "Seek" then reportSync(true)
    end if
  end if
  m.fromSync = false
end sub

' How long the title is: the server knows it even when the stream broke off.
function videoLength()
  length = 0
  if m.currentItem <> invalid then length = ojTicksToSeconds(ojField(m.currentItem, "RunTimeTicks", 0))
  if length <= 0 then length = ojNum(m.video.duration, 0)
  return length
end function

' The connection broke and the video took that for its end: go on in the same place.
sub goOnAfterBreak()
  ojLog("stopped early at " + ojStr(m.lastGoodSec))
  m.attempt = m.attempt + 1
  if m.attempt > 4 then
    failPlayback("The connection to the server broke.")
  else if m.reportEnabled then
    playFrom(m.lastGoodSec)
  else
    startVideo(m.currentUrl, m.title, m.lastGoodSec)
  end if
end sub

' The step in use: the chosen one, or where automatic is now.
function qualityLevel()
  if m.quality > 0 then return m.quality
  return m.line.level
end function

' Automatic quality: twice out of video within two minutes, or once for long, means
' the connection is too slow for this step.
sub noteStall(long)
  if m.quality > 0 or not m.reportEnabled or m.tickCount < m.quietUntil then return
  if not long then
    m.stalls.Push(m.tickCount)
    if m.stalls.Count() < 2 then return
    if m.tickCount - m.stalls[m.stalls.Count() - 2] > 120 then return
  end if
  levels = ojQualityLevels()
  if m.line.level >= levels.Count() - 1 then return
  rate = sourceRate()
  m.line.level = m.line.level + 1
  ' A step that is not less than the file helps nobody.
  while m.line.level < levels.Count() - 1 and levels[m.line.level].bitrate > rate * 0.8
    m.line.level = m.line.level + 1
  end while
  m.line.wait = m.line.wait * 2
  if m.line.wait > 1200 then m.line.wait = 1200
  playFrom(m.lastGoodSec)
  showToast("Slow connection. Now " + levels[m.line.level].label)
end sub

' After a calm while there may be room for a better picture again.
sub tryBetter()
  if m.quality > 0 or m.line.level = 0 or m.top.inSync then return
  levels = ojQualityLevels()
  rate = sourceRate()
  up = m.line.level - 1
  if levels[up].bitrate >= rate then up = 0
  need = levels[up].bitrate
  if need = 0 then need = rate
  info = m.video.streamInfo
  if info <> invalid then
    speed = ojNum(ojField(info, "measuredBitrate", 0), 0)
    if speed > 0 and speed < need * 1.4 then return
  end if
  m.line.level = up
  playFrom(seekPlace())
end sub

function sourceRate()
  rate = 0
  if m.tracks <> invalid and m.tracks.source <> invalid then rate = ojNum(ojField(m.tracks.source, "Bitrate", 0), 0)
  if rate <= 0 then rate = 20000000
  return rate
end function

' Whether this Roku says it can show an HEVC video.
function playsHevc(s) as boolean
  if LCase(ojStr(ojField(s, "Codec", ""))) <> "hevc" then return false
  ' Dolby Vision without an ordinary picture inside gets wrong colors.
  if UCase(ojStr(ojField(s, "VideoRangeType", ""))) = "DOVI" then return false
  ask = { "Codec": "hevc", "Profile": "main" }
  if ojInt(ojField(s, "BitDepth", 8), 8) > 8 then ask["Profile"] = "main 10"
  if ojInt(ojField(s, "Width", 0), 0) > 1920 then ask["Level"] = "5.1"
  can = CreateObject("roDeviceInfo").CanDecodeVideo(ask)
  if can = invalid then return false
  return can.Result = true
end function

' Says where this title was left, once, before another one starts.
sub closing()
  if m.playingReported then sendReport("stopped")
  stopEncoding()
  m.playingReported = false
  m.leaving = true
end sub

' The next or previous title, by its button.
sub leaveFor(which)
  clearSeek()
  resetSkip()
  closing()
  m.video.control = "stop"
  hideOverlay()
  if which = "prev" then
    playEpisode(m.prevEpisode, ojItemPositionTicks(m.prevEpisode))
  else if m.queue.Count() > 0 then
    m.attempt = 0
    playQueued()
  else
    playEpisode(m.nextEpisode, ojItemPositionTicks(m.nextEpisode))
  end if
end sub

sub playEpisode(episode, ticks)
  m.attempt = 0
  showMessage("Loading...")
  fetchItemForPlayback(ojStr(episode.Id), ojStr(ojField(episode, "Name", "Episode")), ticks)
end sub

' Which episodes are around this one, for the buttons and for going on at the end.
sub fetchNeighbours()
  if m.mode <> "client" or m.top.inSync or ojItemType(m.currentItem) <> "Episode" then return
  series = ojStr(ojField(m.currentItem, "SeriesId", ""))
  if series = "" then return
  params = { "userId": ojStr(m.sess.userId), "isMissing": "false", "enableImages": "false" }
  startTask(ojApiRequest(m.sess, "GET", "/Shows/" + series + "/Episodes", params, invalid), "around")
end sub

sub handleNeighbours(task)
  if task.ok <> true then return
  found = ojNeighbours(ojParseItems(ojParseJson(task.response)), m.itemId)
  m.prevEpisode = found.before
  m.nextEpisode = found.after
  if m.overlayVisible then buildButtons()
end sub

sub pumpReports()
  if m.reporting <> "" or m.reports.Count() = 0 then return
  r = m.reports.Shift()
  m.reporting = r.kind
  startTask(r.req, "report", r.extra)
end sub

function buttonAt() as integer
  for i = 0 to m.buttons.Count() - 1
    if m.buttons[i].id = m.buttonId then return i
  end for
  return -1
end function
