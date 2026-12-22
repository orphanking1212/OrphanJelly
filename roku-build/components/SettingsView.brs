sub init()
  m.account = m.top.findNode("account")
  m.about = m.top.findNode("about")
  m.list = m.top.findNode("list")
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
  m.account.text = "Signed in as " + user + Chr(10) + "Server: " + server
  nl = Chr(10)
  text = "OrphanJelly Roku channel 1.0.0" + nl
  text = text + "Device ID: " + ojStr(ojField(sess, "deviceId", ojDeviceId())) + nl
  text = text + "Direct connection: the OrphanJelly phone/desktop app sends playback to this channel over your local network and can pause, resume, seek and stop it while it plays." + nl
  text = text + "Tip: while a video is playing, press Up for audio tracks and Down for subtitles."
  m.about.text = text
  root = CreateObject("roSGNode", "ContentNode")
  c1 = root.createChild("ContentNode")
  c1.title = "Sign Out"
  c2 = root.createChild("ContentNode")
  c2.title = "Back"
  m.list.content = root
  m.list.jumpToItem = 0
  m.list.setFocus(true)
end sub

sub onItemSelected()
  idx = ojInt(m.list.itemSelected, -1)
  if idx = 0 then
    ojClearSession()
    ev = {}
    ev.action = "signOut"
    m.top.viewEvent = ev
  else if idx = 1 then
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
