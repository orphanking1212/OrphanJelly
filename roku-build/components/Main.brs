sub init()
  m.global.addFields({ "ojSaving": 0 })
  m.bg = m.top.findNode("bg")
  m.loginView = m.top.findNode("loginView")
  m.homeView = m.top.findNode("homeView")
  m.profilesView = m.top.findNode("profilesView")
  m.choosing = false
  m.searchView = m.top.findNode("searchView")
  m.detailsView = m.top.findNode("detailsView")
  m.settingsView = m.top.findNode("settingsView")
  m.playerView = m.top.findNode("playerView")
  m.current = ""
  m.fromDetails = false
  m.inGroup = false
  m.syncItem = ""
  m.entry = ""
  m.sync = invalid
  m.poll = invalid
  m.polling = false
  m.fromSearch = false
  m.lastReported = -1
  m.lastHeld = false
  m.since = invalid
  m.syncTasks = []
  m.playerView.observeField("syncRequest", "onSyncRequest")

  m.loginView.observeField("viewEvent", "onLoginEvent")
  m.homeView.observeField("viewEvent", "onHomeEvent")
  m.profilesView.observeField("viewEvent", "onProfilesEvent")
  m.searchView.observeField("viewEvent", "onSearchEvent")
  m.detailsView.observeField("viewEvent", "onDetailsEvent")
  m.settingsView.observeField("viewEvent", "onSettingsEvent")
  m.playerView.observeField("viewEvent", "onPlayerEvent")

  m.top.observeField("launchArgs", "onLaunchArgs")
  m.top.observeField("inputArgs", "onInputArgs")
end sub

sub hideAll()
  m.loginView.visible = false
  m.homeView.visible = false
  m.profilesView.visible = false
  m.searchView.visible = false
  m.detailsView.visible = false
  m.settingsView.visible = false
  m.playerView.visible = false
end sub

sub showView(viewName, payload)
  hideAll()
  m.current = viewName
  if payload = invalid then payload = {}
  if viewName = "login" then
    m.loginView.visible = true
    m.loginView.activate = payload
  else if viewName = "profiles" then
    m.choosing = ojField(payload, "choose", false) = true
    m.profilesView.visible = true
    m.profilesView.activate = payload
  else if viewName = "home" then
    m.homeView.visible = true
    m.homeView.activate = payload
  else if viewName = "search" then
    m.searchView.visible = true
    m.searchView.activate = payload
  else if viewName = "details" then
    m.detailsView.visible = true
    m.detailsView.activate = payload
  else if viewName = "settings" then
    m.settingsView.visible = true
    m.settingsView.activate = payload
  else if viewName = "player" then
    m.fromDetails = (ojField(payload, "fromDetails", false) = true)
    m.playerView.inSync = m.inGroup
    if m.inGroup and payload.mode = "client" and payload.itemId <> m.syncItem then
      m.syncItem = payload.itemId
      if m.polling then m.quiet.Mark()
      syncCall("POST", "SetNewQueue", { "PlayingQueue": [payload.itemId], "PlayingItemPosition": 0, "StartPositionTicks": payload.startTicks }, "")
    end if
    m.playerView.visible = true
    m.playerView.activate = payload
  end if
  applyLook()
  launchSignals(viewName)
  if viewName = "home" then openLink()
end sub

sub applyLook()
  for each id in ["bg", "loginView", "profilesView", "homeView", "searchView", "detailsView", "settingsView"]
    ojApplyTheme(m.top.findNode(id))
  end for
end sub

sub showLoginOrHome()
  sess = ojLoadSession()
  if not ojIsLoggedIn(sess) then
    showView("login", {})
  else if ojLoadKids().pin <> "" and m.link = invalid then
    ' Once the kids' profile is set up, every start asks who is watching.
    showView("profiles", { "choose": true })
  else
    showView("home", { "refresh": true })
  end if
end sub

sub onLaunchArgs()
  args = m.top.launchArgs
  if args = invalid then args = {}
  keepLink(args)
  url = ojTrim(ojStr(ojArg(args, "url", "")))
  if url <> "" then
    p = receiverPayload(args)
    showView("player", p)
  else
    showLoginOrHome()
  end if
end sub

sub onInputArgs()
  info = m.top.inputArgs
  if info = invalid then return
  if keepLink(info) then
    openLink()
    return
  end if
  url = ojTrim(ojStr(ojArg(info, "url", "")))
  if url <> "" then
    p = receiverPayload(info)
    showView("player", p)
    return
  end if
  cmd = ojTrim(ojStr(ojArg(info, "cmd", "")))
  if cmd <> "" and m.current = "player" then
    c = {}
    c.cmd = cmd
    if ojArg(info, "at", invalid) <> invalid then c.at = ojArg(info, "at", 0)
    c.seq = ojArg(info, "ojSeq", 0)
    m.playerView.remoteCommand = c
  end if
end sub

function receiverPayload(args)
  p = {}
  p.mode = "receiver"
  p.userId = ojTrim(ojStr(ojArg(args, "ojUser", "")))
  m.fromUniverse = false
  p.url = ojTrim(ojStr(ojArg(args, "url", "")))
  p.title = ojTrim(ojStr(ojArg(args, "title", "OrphanJelly")))
  p.start = ojInt(ojArg(args, "start", 0), 0)
  p.controlUrl = ojTrim(ojStr(ojArg(args, "ojControl", "")))
  return p
end function

sub onLoginEvent()
  d = m.loginView.viewEvent
  if d = invalid then return
  action = ojStr(ojField(d, "action", ""))
  if action = "loggedIn" then
    if d.seerr = true then
      showView("home", { "refresh": true })
    else
      showView("profiles", { "choose": true })
    end if
  end if
end sub

sub onProfilesEvent()
  d = m.profilesView.viewEvent
  if d = invalid then return
  if ojStr(ojField(d, "action", "")) = "home" then showView("home", { "refresh": true })
end sub

sub onHomeEvent()
  m.fromSearch = false
  d = m.homeView.viewEvent
  if d = invalid then return
  action = ojStr(ojField(d, "action", ""))
  if action = "details" then
    item = ojField(d, "item", {})
    p = {}
    p.item = item
    showView("details", p)
  else if action = "search" then
    showView("search", {})
  else if action = "sync" then
    syncCall("GET", "List", invalid, "list")
  else if action = "universe" then
    showView("search", { "universe": true })
  else if action = "seerr" then
    showView("search", { "seerr": true })
  else if action = "settings" then
    showView("settings", {})
  else if action = "profile" then
    showView("profiles", {})
  else if action = "signedOut" then
    showView("login", {})
  end if
end sub

sub onSearchEvent()
  d = m.searchView.viewEvent
  if d = invalid then return
  action = ojStr(ojField(d, "action", ""))
  if action = "play" then
    m.fromUniverse = true
    showView("player", { "mode": "client", "queue": d.queue, "title": "Universe", "itemId": "", "startTicks": 0&, "controlUrl": "" })
  else if action = "details" then
    item = ojField(d, "item", {})
    p = {}
    p.item = item
    m.fromSearch = true
    showView("details", p)
  else if action = "back" then
    p = {}
    p.refresh = false
    showView("home", p)
  end if
end sub

sub onDetailsEvent()
  d = m.detailsView.viewEvent
  if d = invalid then return
  action = ojStr(ojField(d, "action", ""))
  if action = "play" then
    p = {}
    p.mode = "client"
    p.itemId = ojStr(ojField(d, "itemId", ""))
    p.title = ojStr(ojField(d, "title", ""))
    p.startTicks = ojField(d, "startTicks", 0&)
    p.controlUrl = ""
    for each key in ["sourceId", "audioIndex", "subtitleIndex", "quality"]
      p[key] = ojField(d, key, invalid)
    end for
    p.fromDetails = true
    showView("player", p)
  else if action = "back" then
    if m.fromSearch then
      showView("search", { "resume": true })
      return
    end if
    p = {}
    p.refresh = true
    showView("home", p)
  end if
end sub

sub onSettingsEvent()
  d = m.settingsView.viewEvent
  if d = invalid then return
  action = ojStr(ojField(d, "action", ""))
  if action = "signOut" then
    showView("login", {})
  else if action = "connectSeerr" then
    showView("login", { "connectSeerr": true })
  else if action = "back" then
    p = {}
    p.refresh = false
    showView("home", p)
  end if
end sub

sub onPlayerEvent()
  d = m.playerView.viewEvent
  if d = invalid then return
  action = ojStr(ojField(d, "action", ""))
  if action = "exit" then
    if m.fromUniverse = true then
      m.fromUniverse = false
      showView("search", { "resume": true })
      return
    end if
    sess = ojLoadSession()
    if ojIsLoggedIn(sess) and m.fromDetails then
      showView("details", { returning: true })
    else if ojIsLoggedIn(sess) then
      p = {}
      p.refresh = true
      showView("home", p)
    else
      showView("login", {})
    end if
  end if
end sub

function onKeyEvent(key as string, press as boolean) as boolean
  if not press then return false
  k = LCase(ojStr(key))
  if k = "back" then
    if m.current = "player" then
      c = {}
      c.cmd = "stop"
      m.playerView.remoteCommand = c
      return true
    end if
    if m.current = "details" and m.fromSearch then
      showView("search", { "resume": true })
      return true
    end if
    ' At a start there is nothing behind the profiles: Back leaves the channel.
    if m.current = "profiles" and m.choosing then return false
    if m.current = "details" or m.current = "search" or m.current = "settings" or m.current = "profiles" then
      sess = ojLoadSession()
      if ojIsLoggedIn(sess) then
        p = {}
        p.refresh = (m.current = "details")
        showView("home", p)
      else
        showView("login", {})
      end if
      return true
    end if
  end if
  return false
end function

sub syncCall(method, path, body, tag)
  sess = ojLoadSession()
  req = ojApiRequest(sess, method, "/SyncPlay/" + path, {}, body)
  task = CreateObject("roSGNode", "ApiTask")
  task.tag = tag
  task.method = method
  task.url = req.url
  task.headers = req.headers
  if req.body <> invalid then task.body = req.body
  task.timeout = 15000
  task.observeField("done", "onSyncDone")
  m.syncTasks.Push(task)
  if m.syncTasks.Count() > 8 then m.syncTasks.Shift()
  task.control = "RUN"
end sub

sub onSyncDone(ev)
  task = ev.getRoSGNode()
  if task.tag = "members" then
    if task.ok = true then
      for each g in ojParseJson(task.response)
        if g.GroupId = m.groupId or (m.groupId = "" and g.GroupName = m.groupName) then m.members = g.Participants
      end for
    end if
    return
  end if
  if task.tag = "sessions" then
    if task.ok = true then followPeer(ojParseJson(task.response))
    return
  end if
  if task.tag = "joined" then
    if task.ok <> true then
      stopSocket()
      showSyncDialog("Could not join: " + ojTaskError(task), ["Close"])
      return
    end if
    m.inGroup = true
    m.playerView.inSync = true
    m.playerView.noSocket = m.polling
    ' the group must not wait on a device that cannot hear it
    if m.polling then syncCall("POST", "SetIgnoreWait", { "IgnoreWait": true }, "")
    return
  end if
  if task.tag <> "list" then return
  if task.ok <> true then
    showSyncDialog("SyncPlay: " + ojTaskError(task), ["Close"])
    return
  end if
  m.groups = ojParseJson(task.response)
  if m.groups = invalid then m.groups = []
  names = []
  for each g in m.groups
    names.Push("Join " + ojStr(g.GroupName))
  end for
  names.Push("Create group")
  if m.inGroup then names.Push("Leave group")
  names.Push("Close")
  showSyncDialog("Watch together", names)
end sub

sub showSyncDialog(text, buttons)
  dlg = CreateObject("roSGNode", "StandardMessageDialog")
  dlg.title = "SyncPlay"
  dlg.message = [text]
  dlg.buttons = buttons
  dlg.observeField("buttonSelected", "onSyncButton")
  m.syncDialog = dlg
  m.top.dialog = dlg
end sub

sub onSyncButton()
  dlg = m.syncDialog
  choice = dlg.buttons[dlg.buttonSelected]
  dlg.close = true
  if choice = "Create group" then
    m.groupId = ""
    m.groupName = ojStr(ojLoadSession().userName) + "'s group"
    m.members = []
    startSocket()
    syncCall("POST", "New", { "GroupName": ojStr(ojLoadSession().userName) + "'s group" }, "joined")
  else if choice = "Leave group" then
    syncCall("POST", "Leave", {}, "")
    stopSocket()
  else if choice <> "Close" then
    m.groupId = m.groups[dlg.buttonSelected].GroupId
    m.members = m.groups[dlg.buttonSelected].Participants
    startSocket()
    syncCall("POST", "Join", { "GroupId": m.groups[dlg.buttonSelected].GroupId }, "joined")
  end if
end sub

sub startSocket()
  stopSocket()
  sess = ojLoadSession()
  server = ojStr(sess.server)
  if Left(LCase(server), 7) <> "http://" then
    ' No TLS sockets on Roku: send over HTTPS, follow by polling
    m.polling = true
    m.peerItem = invalid
    m.quiet = CreateObject("roTimespan")
    m.poll = CreateObject("roSGNode", "Timer")
    m.poll.duration = 3
    m.poll.repeat = true
    m.poll.observeField("fire", "onPoll")
    m.poll.control = "start"
    return
  end if
  rest = server.Mid(7)
  base = ""
  slash = rest.Instr("/")
  if slash >= 0 then
    base = rest.Mid(slash)
    rest = rest.Left(slash)
  end if
  parts = rest.Split(":")
  m.sync = CreateObject("roSGNode", "SyncTask")
  m.sync.host = parts[0]
  port = 80
  if parts.Count() > 1 then port = parts[1].ToInt()
  m.sync.port = port
  m.sync.path = base + "/socket?ApiKey=" + ojStr(sess.token) + "&deviceId=" + ojStr(ojField(sess, "deviceId", ojDeviceId()))
  m.sync.observeField("message", "onSyncMessage")
  m.sync.control = "RUN"
end sub

sub stopSocket()
  if m.poll <> invalid then m.poll.control = "stop"
  m.poll = invalid
  m.polling = false
  m.playerView.noSocket = false
  if m.sync <> invalid then m.sync.quit = true
  m.sync = invalid
  m.inGroup = false
  m.syncItem = ""
  m.entry = ""
  m.playerView.inSync = false
end sub

sub onSyncMessage(ev)
  msg = ParseJson(ev.getData())
  if msg = invalid or m.sync = invalid then return
  d = msg.Data
  if msg.MessageType = "SyncPlayCommand" then
    if m.current = "player" then m.playerView.syncCommand = d
  else if msg.MessageType = "SyncPlayGroupUpdate" then
    if d.Type = "GroupJoined" then
      m.inGroup = true
      m.playerView.inSync = true
    else if d.Type = "GroupLeft" or d.Type = "NotInGroup" then
      stopSocket()
    else if d.Type = "PlayQueue" then
      q = d.Data
      i = q.PlayingItemIndex
      if i < 0 or i >= q.Playlist.Count() then return
      item = q.Playlist[i]
      if item.PlaylistItemId = m.entry then return
      m.entry = item.PlaylistItemId
      m.playerView.entryId = m.entry
      if item.ItemId <> m.syncItem or m.current <> "player" then
        m.syncItem = item.ItemId
        showView("player", { "mode": "client", "itemId": item.ItemId, "title": "SyncPlay", "startTicks": q.StartPositionTicks })
      end if
    end if
  end if
end sub

sub onSyncRequest()
  r = m.playerView.syncRequest
  if m.polling then m.quiet.Mark()
  syncCall("POST", r.path, r.body, "")
end sub

sub onPoll()
  syncCall("GET", "List", invalid, "members")
  req = ojApiRequest(ojLoadSession(), "GET", "/Sessions", {}, invalid)
  task = CreateObject("roSGNode", "ApiTask")
  task.tag = "sessions"
  task.url = req.url
  task.headers = req.headers
  task.observeField("done", "onSyncDone")
  m.syncTasks.Push(task)
  if m.syncTasks.Count() > 8 then m.syncTasks.Shift()
  task.control = "RUN"
end sub

' Mirror another device signed in as the same user
sub followPeer(sessions)
  if sessions = invalid or not m.inGroup then return
  sess = ojLoadSession()
  myId = ojStr(ojField(sess, "deviceId", ojDeviceId()))
  for each s in sessions
    if ojStr(s.DeviceId) <> myId and isMember(s.UserName) and s.NowPlayingItem <> invalid and s.PlayState <> invalid then
      item = ojStr(s.NowPlayingItem.Id)
      held = (s.PlayState.IsPaused = true)
      reported = ojTicksToSeconds(ojField(s.PlayState, "PositionTicks", 0))
      if m.lastReported <> reported or m.lastHeld <> held or m.since = invalid then
        m.lastReported = reported
        m.lastHeld = held
        m.since = CreateObject("roTimespan")
      end if
      estimate = reported
      ' extrapolate, plus 2s padding for buffering
      if not held then estimate = reported + Int(m.since.TotalMilliseconds() / 1000) + 2
      t& = Int(estimate)
      ticks = t& * 10000000&
      changed = (m.peerItem = invalid or m.peerItem <> item)
      if m.quiet.TotalSeconds() < 12 then return
      if changed and (m.current <> "player" or item <> m.syncItem) then
        m.syncItem = item
        showView("player", { "mode": "client", "itemId": item, "title": "SyncPlay", "startTicks": ticks })
      else if m.current = "player" and item = m.syncItem then
        name = "Go"
        if held then name = "Hold"
        m.playerView.syncCommand = { "Command": name, "PositionTicks": ticks }
      end if
      m.peerItem = item
      return
    end if
  end for
  m.peerItem = invalid
end sub

function isMember(name)
  if m.members = invalid then return false
  for each member in m.members
    if LCase(ojStr(member)) = LCase(ojStr(name)) then return true
  end for
  return false
end function

' certification beacons; a sign-in screen counts as a launch dialog
sub launchSignals(viewName)
  if m.launched = true then return
  if viewName = "login" and m.signingIn <> true then
    m.signingIn = true
    m.top.signalBeacon("AppDialogInitiate")
  else if viewName = "home" or viewName = "player" or viewName = "profiles" then
    if m.signingIn = true then m.top.signalBeacon("AppDialogComplete")
    m.launched = true
    m.top.signalBeacon("AppLaunchComplete")
  end if
end sub

' deep link: contentId is a Jellyfin item id, held until signed in
function keepLink(args) as boolean
  id = ojStr(ojArg(args, "contentId", ""))
  kind = LCase(ojStr(ojArg(args, "mediaType", "")))
  if id = "" or kind = "" then return false
  m.link = { "id": id, "kind": kind }
  return true
end function

sub openLink()
  if m.link = invalid then return
  if not ojIsLoggedIn(ojLoadSession()) then return
  link = m.link
  m.link = invalid
  if link.kind = "season" then
    showView("details", { "item": { "id": link.id, "title": "", "type": "Season" } })
  else
    ' a series starts at its first unwatched episode
    kind = "Movie"
    if link.kind = "series" then kind = "Series"
    showView("player", { "mode": "client", "queue": [{ "id": link.id, "type": kind }], "itemId": "", "title": "", "startTicks": 0&, "controlUrl": "" })
  end if
end sub
