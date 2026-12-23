sub init()
  m.account = m.top.findNode("account")
  m.about = m.top.findNode("about")
  m.list = m.top.findNode("list")
  m.actions = []
  m.focusAt = 0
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
  text = "OrphanJelly for Roku " + ojAppVersion() + nl
  text = text + "The OrphanJelly phone or desktop app can play videos here over your home network." + nl
  text = text + "While a video plays, press Down for audio, subtitles and video options."
  m.about.text = text

  rows = []
  actions = []
  rows.Push("Theme:  <  " + ojThemesUi()[ojThemeIndex()].n + "  >")
  actions.Push("theme")
  if ojThemeIndex() = ojMatrixTheme() then
    rows.Push("Rain colors:  <  " + ojRainNames()[ojRainIndex()] + "  >")
    actions.Push("rain")
  end if
  rows.Push("Sign Out")
  actions.Push("signOut")
  if ojSeerrConnected(seerr) then
    rows.Push("Change Seerr")
  else
    rows.Push("Connect Seerr (optional)")
  end if
  actions.Push("connectSeerr")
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
  m.list.jumpToItem = m.focusAt
  m.focusAt = 0
  m.list.setFocus(true)
end sub

sub onItemSelected()
  idx = ojInt(m.list.itemSelected, -1)
  if idx < 0 or idx >= m.actions.Count() then return
  action = ojStr(m.actions[idx])
  if action = "theme" or action = "rain" then
    changeLook(action, 1)
  else if action = "signOut" then
    ojClearSession()
    ev = {}
    ev.action = "signOut"
    m.top.viewEvent = ev
  else if action = "connectSeerr" then
    m.top.viewEvent = { "action": "connectSeerr" }
  else if action = "clearSeerr" then
    ojClearSeerr()
    onActivate()
  else if action = "back" then
    emitBack()
  end if
end sub

sub changeLook(action, amount)
  if action = "rain" then
    ojChangeRain(amount)
    m.focusAt = 1
  else
    ojChangeTheme(amount)
  end if
  onActivate()
  ojApplyTheme(m.top)
  ojApplyTheme(m.top.getScene().findNode("bg"))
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
  if press and (k = "left" or k = "right") then
    idx = ojInt(m.list.itemFocused, -1)
    if idx >= 0 and idx < m.actions.Count() then
      action = ojStr(m.actions[idx])
      amount = 1
      if k = "left" then amount = -1
      if action = "theme" or action = "rain" then
        changeLook(action, amount)
        return true
      end if
    end if
  end if
  return false
end function
