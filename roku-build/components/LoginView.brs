sub init()
  m.nav = m.top.findNode("nav")
  m.status = m.top.findNode("status")
  m.qcTimer = m.top.findNode("qcTimer")
  m.server = "http://"
  m.username = ""
  m.password = ""
  m.busy = false
  m.qcSecret = ""
  m.qcChecking = false
  m.dlg = invalid
  m.dlgMode = ""
  m.tasks = []
  m.reqSeq = 0
  m.nav.observeField("itemSelected", "onNavSelected")
  m.qcTimer.observeField("fire", "onQcTimer")
  m.top.observeField("activate", "onActivate")
end sub

sub onActivate()
  sess = ojLoadSession()
  saved = ojTrim(ojStr(ojField(sess, "server", "")))
  if saved <> "" then m.server = saved
  if m.server = "" then m.server = "http://"
  m.username = ""
  m.password = ""
  m.busy = false
  m.qcSecret = ""
  m.qcChecking = false
  m.qcTimer.control = "stop"
  m.status.text = "Select a field and press OK. Quick Connect is also available if your server has it enabled."
  refreshNav(0)
  m.nav.setFocus(true)
end sub

sub refreshNav(focusIndex)
  root = CreateObject("roSGNode", "ContentNode")
  titles = []
  titles.Push("Server: " + m.server)
  if m.username = "" then
    titles.Push("Username: (not set)")
  else
    titles.Push("Username: " + m.username)
  end if
  if m.password = "" then
    titles.Push("Password: (not set)")
  else
    titles.Push("Password: (set, " + ojStr(Len(m.password)) + " characters)")
  end if
  titles.Push("Sign In")
  titles.Push("Quick Connect")
  for each t in titles
    child = root.createChild("ContentNode")
    child.title = t
  end for
  m.nav.content = root
  idx = ojClampInt(focusIndex, 0, titles.Count() - 1)
  m.nav.jumpToItem = idx
end sub

sub onNavSelected()
  if m.busy then return
  idx = ojInt(m.nav.itemSelected, 0)
  if idx = 0 then
    openKeyboard("server", "Jellyfin server URL", m.server, false)
  else if idx = 1 then
    openKeyboard("username", "Username", m.username, false)
  else if idx = 2 then
    openKeyboard("password", "Password", m.password, true)
  else if idx = 3 then
    signIn()
  else if idx = 4 then
    startQuickConnect()
  end if
end sub

sub openKeyboard(mode, title, initial, secure)
  dlg = CreateObject("roSGNode", "KeyboardDialog")
  dlg.title = title
  dlg.text = ojStr(initial)
  dlg.buttons = ["OK", "Cancel"]
  dlg.observeField("buttonSelected", "onKeyboardSelected")
  if secure then
    kb = dlg.keyboard
    if kb <> invalid then
      teb = kb.textEditBox
      if teb <> invalid then teb.secureMode = true
    end if
  end if
  m.dlg = dlg
  m.dlgMode = mode
  m.top.getScene().dialog = dlg
end sub

sub onKeyboardSelected()
  dlg = m.dlg
  if dlg = invalid then return
  btn = ojInt(dlg.buttonSelected, -1)
  txt = ojStr(dlg.text)
  mode = m.dlgMode
  dlg.close = true
  scene = m.top.getScene()
  if scene <> invalid then scene.dialog = invalid
  m.dlg = invalid
  m.dlgMode = ""
  focusIdx = 0
  if btn = 0 then
    if mode = "server" then
      ns = ojNormalizeServer(txt)
      if ns = "" then ns = "http://"
      m.server = ns
      focusIdx = 0
    else if mode = "username" then
      m.username = ojTrim(txt)
      focusIdx = 1
    else if mode = "password" then
      m.password = txt
      focusIdx = 2
    end if
  end if
  refreshNav(focusIdx)
  m.nav.setFocus(true)
end sub

sub signIn()
  server = ojNormalizeServer(m.server)
  if server = "" then
    m.status.text = "Enter the address of your Jellyfin server."
    return
  end if
  m.server = server
  ojSaveServer(server)
  if m.username = "" then
    m.status.text = "Enter your username."
    return
  end if
  if m.password = "" then
    m.status.text = "Enter your password."
    return
  end if
  m.qcTimer.control = "stop"
  m.qcSecret = ""
  m.busy = true
  m.status.text = "Signing in to " + server + "..."
  creds = {}
  creds.AddReplace("Username", m.username)
  creds.AddReplace("Pw", m.password)
  req = ojRequestTo(server, "", "POST", "/Users/AuthenticateByName", invalid, creds)
  startTask(req, "login")
end sub

sub startQuickConnect()
  server = ojNormalizeServer(m.server)
  if server = "" then
    m.status.text = "Enter the address of your Jellyfin server first."
    return
  end if
  m.server = server
  ojSaveServer(server)
  m.qcTimer.control = "stop"
  m.qcSecret = ""
  m.qcChecking = false
  m.busy = true
  m.status.text = "Requesting a Quick Connect code..."
  req = ojRequestTo(server, "", "POST", "/QuickConnect/Initiate", invalid, invalid)
  startTask(req, "qc_init")
end sub

sub onQcTimer()
  if m.qcSecret = "" then
    m.qcTimer.control = "stop"
    return
  end if
  if m.qcChecking then return
  m.qcChecking = true
  params = {}
  params.AddReplace("secret", m.qcSecret)
  req = ojRequestTo(m.server, "", "GET", "/QuickConnect/Connect", params, invalid)
  startTask(req, "qc_check")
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
  if tag = "login" then
    handleLogin(task)
  else if tag = "qc_init" then
    handleQcInit(task)
  else if tag = "qc_check" then
    handleQcCheck(task)
  else if tag = "qc_auth" then
    handleQcAuth(task)
  end if
end sub

sub handleLogin(task)
  m.busy = false
  if task.ok <> true then
    m.status.text = ojTaskError(task)
    return
  end if
  data = ojParseJson(task.response)
  if data = invalid or type(data) <> "roAssociativeArray" then
    m.status.text = "The server returned an unexpected response."
    return
  end if
  token = ojStr(ojField(data, "AccessToken", ""))
  user = ojField(data, "User", invalid)
  uid = ojStr(ojField(user, "Id", ""))
  uname = ojStr(ojField(user, "Name", m.username))
  if token = "" or uid = "" then
    m.status.text = "The server did not return a valid session."
    return
  end if
  ojSaveSession(m.server, token, uid, uname, m.server)
  m.status.text = "Signed in as " + uname
  m.qcTimer.control = "stop"
  m.qcSecret = ""
  ev = {}
  ev.action = "loggedIn"
  m.top.viewEvent = ev
end sub

sub handleQcInit(task)
  m.busy = false
  if task.ok <> true then
    m.status.text = "Quick Connect: " + ojTaskError(task)
    return
  end if
  data = ojParseJson(task.response)
  if data = invalid or type(data) <> "roAssociativeArray" then
    m.status.text = "Quick Connect returned an unexpected response."
    return
  end if
  secret = ojStr(ojField(data, "Secret", ""))
  code = ojStr(ojField(data, "Code", ""))
  if secret = "" or code = "" then
    m.status.text = "Quick Connect is not available on this server."
    return
  end if
  m.qcSecret = secret
  m.qcChecking = false
  m.status.text = "Quick Connect code: " + code + ". Open " + m.server + "/quickconnect on another device and enter this code. Waiting..."
  m.qcTimer.control = "start"
end sub

sub handleQcCheck(task)
  m.qcChecking = false
  if task.ok <> true then
    m.qcSecret = ""
    m.qcTimer.control = "stop"
    m.status.text = "Quick Connect: " + ojTaskError(task)
    return
  end if
  data = ojParseJson(task.response)
  if data = invalid or type(data) <> "roAssociativeArray" then return
  if ojBool(ojField(data, "Authenticated", false)) = true then
    m.qcTimer.control = "stop"
    m.busy = true
    m.status.text = "Quick Connect approved. Signing in..."
    body = {}
    body.AddReplace("Secret", m.qcSecret)
    req = ojRequestTo(m.server, "", "POST", "/Users/AuthenticateWithQuickConnect", invalid, body)
    startTask(req, "qc_auth")
  end if
end sub

sub handleQcAuth(task)
  m.busy = false
  m.qcSecret = ""
  m.qcTimer.control = "stop"
  if task.ok <> true then
    m.status.text = "Quick Connect sign in failed: " + ojTaskError(task)
    return
  end if
  data = ojParseJson(task.response)
  if data = invalid or type(data) <> "roAssociativeArray" then
    m.status.text = "The server returned an unexpected response."
    return
  end if
  token = ojStr(ojField(data, "AccessToken", ""))
  user = ojField(data, "User", invalid)
  uid = ojStr(ojField(user, "Id", ""))
  uname = ojStr(ojField(user, "Name", ""))
  if token = "" or uid = "" then
    m.status.text = "Quick Connect did not return a valid session."
    return
  end if
  ojSaveSession(m.server, token, uid, uname, m.server)
  ev = {}
  ev.action = "loggedIn"
  m.top.viewEvent = ev
end sub
