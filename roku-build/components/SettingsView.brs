sub init()
  m.account = m.top.findNode("account")
  m.about = m.top.findNode("about")
  m.list = m.top.findNode("list")
  m.actions = []
  m.focusAt = 0
  m.page = ""
  m.list.observeField("itemSelected", "onItemSelected")
  m.top.observeField("activate", "onOpened")
end sub

sub onOpened()
  m.page = ""
  onActivate()
end sub

' the page of the kids' profile
sub drawKids()
  kids = ojLoadKids()
  age = "up to 10"
  for each a in ojKidsAges()
    if a.age = kids.age then age = a.label
  end for
  unrated = "hidden"
  if kids.unrated then unrated = "shown"
  pin = "Choose a PIN"
  if kids.pin <> "" then pin = "Change the PIN"
  m.top.findNode("title").text = "Kids profile"
  m.account.text = "The Kids profile only shows titles up to the age you choose. Going back to your own profile asks for the PIN."
  m.about.text = "This works in OrphanJelly on this Roku only. To protect every app, also give your child their own Jellyfin account with an age limit: Jellyfin Dashboard, Users, Parental control."
  showRows(["Highest age:  <  " + age + "  >", "Titles without an age rating:  <  " + unrated + "  >", pin, "Back"], ["age", "unrated", "pin", "main"])
end sub

sub changeKids(action, amount)
  kids = ojLoadKids()
  if action = "unrated" then
    kids.unrated = not kids.unrated
    m.focusAt = 1
  else
    ages = ojKidsAges()
    at = 2
    for i = 0 to ages.Count() - 1
      if ages[i].age = kids.age then at = i
    end for
    at = (at + amount + ages.Count()) mod ages.Count()
    kids.age = ages[at].age
  end if
  ojSaveKids(kids)
  drawKids()
end sub

sub leaveKidsPage()
  m.page = ""
  m.focusAt = 1
  if ojThemeIndex() = ojMatrixTheme() then m.focusAt = 2
  onActivate()
end sub

sub onPin(what)
  if what = "chosen" then
    m.focusAt = 2
    drawKids()
  end if
end sub

sub refocus()
  if m.top.visible then m.list.setFocus(true)
end sub

sub onActivate()
  if m.page = "kids" then
    drawKids()
    return
  end if
  m.top.findNode("title").text = "Settings"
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
  rows.Push("Kids profile")
  actions.Push("kids")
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
  showRows(rows, actions)
end sub

sub showRows(rows, actions)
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
  else if action = "age" or action = "unrated" then
    changeKids(action, 1)
  else if action = "kids" then
    m.page = "kids"
    drawKids()
  else if action = "main" then
    leaveKidsPage()
  else if action = "pin" then
    ojChoosePin()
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
    if m.page = "kids" then
      leaveKidsPage()
    else
      emitBack()
    end if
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
      if action = "age" or action = "unrated" then
        changeKids(action, amount)
        return true
      end if
    end if
  end if
  return false
end function
