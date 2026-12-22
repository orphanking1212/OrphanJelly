sub init()
  m.bg = m.top.findNode("bg")
  m.loginView = m.top.findNode("loginView")
  m.homeView = m.top.findNode("homeView")
  m.searchView = m.top.findNode("searchView")
  m.detailsView = m.top.findNode("detailsView")
  m.settingsView = m.top.findNode("settingsView")
  m.playerView = m.top.findNode("playerView")
  m.current = ""

  m.loginView.observeField("viewEvent", "onLoginEvent")
  m.homeView.observeField("viewEvent", "onHomeEvent")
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
    m.playerView.visible = true
    m.playerView.activate = payload
  end if
end sub

sub showLoginOrHome()
  sess = ojLoadSession()
  if ojIsLoggedIn(sess) then
    p = {}
    p.refresh = true
    showView("home", p)
  else
    showView("login", {})
  end if
end sub

sub onLaunchArgs()
  args = m.top.launchArgs
  if args = invalid then args = {}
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
    m.playerView.remoteCommand = c
  end if
end sub

function receiverPayload(args)
  p = {}
  p.mode = "receiver"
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
    p = {}
    p.refresh = true
    showView("home", p)
  end if
end sub

sub onHomeEvent()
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
  else if action = "settings" then
    showView("settings", {})
  else if action = "signedOut" then
    showView("login", {})
  end if
end sub

sub onSearchEvent()
  d = m.searchView.viewEvent
  if d = invalid then return
  action = ojStr(ojField(d, "action", ""))
  if action = "details" then
    item = ojField(d, "item", {})
    p = {}
    p.item = item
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
    showView("player", p)
  else if action = "back" then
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
    sess = ojLoadSession()
    if ojIsLoggedIn(sess) then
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
    if m.current = "details" or m.current = "search" or m.current = "settings" then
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
