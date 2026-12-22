sub init()
  m.account = m.top.findNode("account")
  m.about = m.top.findNode("about")
  m.list = m.top.findNode("list")
  m.actions = []
  m.list.observeField("itemSelected", "onItemSelected")
  m.top.observeField("activate", "onActivate")
end sub

sub onActivate()
  sess = ojLoadSession()
  if not ojIsLoggedIn(sess) then
    emitBack()
    return
  end if
  user = ojTrim(ojStr(ojField(sess, "userName", "")))
  server = ojTrim(ojStr(ojField(sess, "server", "")))
  if user = "" then user = "(unknown user)"
  seerr = ojLoadSeerr()
  seerrLine = "Seerr: not connected"
  su = ojTrim(ojStr(ojField(seerr, "url", "")))
  if su <> "" then
    if ojSeerrConnected(seerr) then
      seerrLine = "Seerr: " + su
      sn = ojTrim(ojStr(ojField(seerr, "userName", "")))
      if sn <> "" then seerrLine = seerrLine + " (signed in as " + sn + ")"
    else
      seerrLine = "Seerr: " + su + " (not signed in)"
    end if
  end if
  m.account.text = "Signed in as " + user + Chr(10) + "Server: " + server + Chr(10) + seerrLine

  nl = Chr(10)
  text = "OrphanJelly Roku channel 1.0.0" + nl
  text = text + "Device ID: " + ojStr(ojField(sess, "deviceId", ojDeviceId())) + nl
  text = text + "Direct connection: the OrphanJelly phone/desktop app sends playback to this channel over your local network and can pause, resume, seek and stop it while it plays." + nl
  text = text + "Tip: while a video is playing, press Up for audio tracks and Down for subtitles."
  m.about.text = text

  rows = []
  actions = []
  rows.Push("Theme: " + ojThemesUi()[ojThemeIndex()].n + "  (OK to change)")
  actions.Push("theme")
  rows.Push("Sign Out")
  actions.Push("signOut")
  if su <> "" then
    rows.Push("Disconnect Seerr")
    actions.Push("clearSeerr")
  end if
  rows.Push("Back")
  actions.Push("back")
  root = CreateObject("roSGNode", "ContentNode")
  for each rowLabel in rows
    child = root.createChild("ContentNode")
    child.title = rowLabel
  end for
  m.actions = actions
  m.list.content = root
  m.list.jumpToItem = 0
  m.list.setFocus(true)
end sub

sub onItemSelected()
  idx = ojInt(m.list.itemSelected, -1)
  if idx < 0 or idx >= m.actions.Count() then return
  action = ojStr(m.actions[idx])
  if action = "theme" then
    ojNextTheme()
    onActivate()
    ojApplyTheme(m.top)
    ojApplyTheme(m.top.getScene().findNode("bg"))
  else if action = "signOut" then
    ojClearSession()
    ev = {}
    ev.action = "signOut"
    m.top.viewEvent = ev
  else if action = "clearSeerr" then
    ojClearSeerr()
    onActivate()
  else if action = "back" then
    emitBack()
  end if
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
