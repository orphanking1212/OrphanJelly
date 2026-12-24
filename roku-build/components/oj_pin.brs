' The parents' PIN for kids mode.
' ---- the PIN windows. A screen that opens them has a sub onPin(what), called
' with "chosen" or "opened", and a sub refocus().

sub ojChoosePin()
  ojAskPin("pin1", "Choose a PIN for parents", "Four digits. You need them to leave kids mode.")
end sub

sub ojOpenKids()
  if ojLoadKids().pin = "" then
    onPin("opened")
    return
  end if
  left = 0
  if m.pinClosedUntil <> invalid then left = m.pinClosedUntil - ojNow()
  if left > 0 then
    ojAskButtons("", "Kids mode", "Too many tries. Wait " + ojStr(left) + " seconds.", ["Close"])
    return
  end if
  ojAskPin("pinIn", "PIN for parents", "Kids mode is on.")
end sub

function ojNow()
  return CreateObject("roDateTime").AsSeconds()
end function

sub ojPinStep(phase, text)
  kids = ojLoadKids()
  if phase = "pin1" then
    m.firstPin = text
    ojAskPin("pin2", "Type the PIN again", "The same four digits.")
  else if phase = "pin2" then
    if text <> m.firstPin then
      ojAskButtons("pinDiff", "Kids mode", "Those were two different PINs.", ["Try again", "Cancel"])
      return
    end if
    kids.pin = text
    ojSaveKids(kids)
    onPin("chosen")
  else if phase = "pinDiff" then
    ojChoosePin()
  else if phase = "pinIn" then
    if text = kids.pin then
      m.pinMisses = 0
      onPin("opened")
      return
    end if
    if m.pinMisses = invalid then m.pinMisses = 0
    m.pinMisses = m.pinMisses + 1
    if m.pinMisses mod 5 = 0 then m.pinClosedUntil = ojNow() + 60
    ojAskButtons("pinWrong", "Kids mode", "Wrong PIN.", ["Try again", "Forgot the PIN?", "Cancel"])
  else if phase = "pinWrong" then
    if text = "Try again" then
      ojOpenKids()
    else
      ojAskPassword("password", "Jellyfin password", "The password of the account that is signed in on this Roku.")
    end if
  else if phase = "password" then
    ojCheckPassword(text)
  end if
end sub

' Signs in once more under another device name, so that the session of this
' Roku stays as it is, and out again.
sub ojCheckPassword(text)
  sess = ojLoadSession()
  req = ojRequestTo(sess.server, "", "POST", "/Users/AuthenticateByName", invalid, { "Username": ojStr(sess.userName), "Pw": text })
  headers = ojOtherDevice(req.headers)
  task = CreateObject("roSGNode", "ApiTask")
  task.method = "POST"
  task.url = req.url
  task.headers = headers
  task.body = req.body
  task.observeField("done", "ojPasswordChecked")
  m.pinTask = task
  task.control = "RUN"
end sub

function ojOtherDevice(headers)
  out = {}
  for each k in headers
    v = ojStr(headers[k])
    id = ojDeviceId()
    at = ojIndexOf(v, id)
    if at >= 0 then v = ojMid(v, 0, at) + "pin-" + ojMid(v, at, Len(v) - at)
    out[k] = v
  end for
  return out
end function

sub ojPasswordChecked()
  task = m.pinTask
  m.pinTask = invalid
  if task = invalid then return
  user = ojField(ojParseJson(task.response), "User", {})
  if task.ok <> true or ojStr(ojField(user, "Id", "")) <> ojLoadSession().userId then
    ojAskButtons("", "Kids mode", "That did not work.", ["Close"])
    return
  end if
  token = ojStr(ojField(ojParseJson(task.response), "AccessToken", ""))
  req = ojRequestTo(ojLoadSession().server, token, "POST", "/Sessions/Logout", invalid, invalid)
  out = CreateObject("roSGNode", "ApiTask")
  out.method = "POST"
  out.url = req.url
  out.headers = ojOtherDevice(req.headers)
  m.pinLogout = out
  out.control = "RUN"
  kids = ojLoadKids()
  kids.pin = ""
  kids.on = false
  ojSaveKids(kids)
  m.pinMisses = 0
  onPin("opened")
end sub

sub ojAskPin(phase, title, message)
  dlg = CreateObject("roSGNode", "StandardPinPadDialog")
  dlg.title = title
  dlg.message = [message]
  dlg.buttons = ["Cancel"]
  dlg.textEditBox.maxTextLength = 4
  dlg.textEditBox.secureMode = true
  dlg.observeField("pin", "ojPinTyped")
  ojShowPinDialog(dlg, phase)
end sub

sub ojAskPassword(phase, title, message)
  dlg = CreateObject("roSGNode", "StandardKeyboardDialog")
  dlg.title = title
  dlg.message = [message]
  dlg.buttons = ["Done", "Cancel"]
  dlg.textEditBox.maxTextLength = 200
  dlg.textEditBox.secureMode = true
  ojShowPinDialog(dlg, phase)
end sub

sub ojAskButtons(phase, title, message, buttons)
  dlg = CreateObject("roSGNode", "StandardMessageDialog")
  dlg.title = title
  dlg.message = [message]
  dlg.buttons = buttons
  ojShowPinDialog(dlg, phase)
end sub

sub ojShowPinDialog(dlg, phase)
  m.pinStep = phase
  m.pinText = ""
  dlg.observeField("buttonSelected", "ojPinButton")
  dlg.observeField("wasClosed", "ojPinClosed")
  m.pinDialog = dlg
  m.top.getScene().dialog = dlg
end sub

sub ojPinTyped()
  if m.pinDialog = invalid then return
  if Len(ojStr(m.pinDialog.pin)) < 4 then return
  m.pinText = ojStr(m.pinDialog.pin)
  m.pinDialog.close = true
end sub

sub ojPinButton()
  dlg = m.pinDialog
  if dlg = invalid then return
  choice = ojStr(dlg.buttons[dlg.buttonSelected])
  if choice = "Done" then
    m.pinText = ojStr(dlg.textEditBox.text)
  else if choice <> "Cancel" then
    m.pinText = choice
  end if
  dlg.close = true
end sub

sub ojPinClosed()
  if m.pinDialog = invalid then return
  m.pinDialog = invalid
  refocus()
  if m.pinText = "" or m.pinStep = "" then return
  ' The next window only opens once this one is really gone.
  if m.pinTimer = invalid then
    m.pinTimer = CreateObject("roSGNode", "Timer")
    m.pinTimer.duration = 0.1
    m.pinTimer.observeField("fire", "ojPinNext")
  end if
  m.pinTimer.control = "start"
end sub

sub ojPinNext()
  ojPinStep(m.pinStep, m.pinText)
end sub
