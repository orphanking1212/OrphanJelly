sub init()
  m.top.focusable = true
  m.mainGroup = m.top.findNode("mainGroup")
  m.menuFocus = m.top.findNode("menuFocus")
  m.menuList = m.top.findNode("menuList")
  m.menuLabels = []
  if m.menuList <> invalid then
    for i = 0 to m.menuList.getChildCount() - 1
      lbl = m.menuList.getChild(i)
      if lbl <> invalid then m.menuLabels.Push(lbl)
    end for
  end if
  m.menuIndex = 0
  m.title = m.top.findNode("title")
  m.stepLabel = m.top.findNode("stepLabel")
  m.subtitle = m.top.findNode("subtitle")
  m.serverInfo = m.top.findNode("serverInfo")
  m.status = m.top.findNode("status")
  m.hint = m.top.findNode("hint")
  m.qcTimer = m.top.findNode("qcTimer")
  m.focusTimer = m.top.findNode("focusTimer")
  m.textPanel = m.top.findNode("textPanel")
  m.keyTitle = m.top.findNode("keyTitle")
  m.keyValue = m.top.findNode("keyValue")
  m.keyMessage = m.top.findNode("keyMessage")
  m.keyFocusBox = m.top.findNode("keyFocusBox")
  m.keyLabels = []
  for r = 0 to 5
    for c = 0 to 9
      lbl = m.top.findNode("keyR" + ojStr(r) + "C" + ojStr(c))
      m.keyLabels.Push(lbl)
    end for
  end for

  m.step = 1
  m.server = "http://"
  m.serverName = ""
  m.username = ""
  m.password = ""
  m.busy = false
  m.qcSecret = ""
  m.qcChecking = false
  m.editActive = false
  m.editTarget = ""
  m.editText = ""
  m.editRow = 0
  m.editCol = 0
  m.editShift = false
  m.editSecure = false
  m.editRowIndex = 0
  m.tasks = []
  m.reqSeq = 0
  m.actions = []
  m.seerrUrl = ""
  m.seerrMethod = "jellyfin"
  m.seerrUser = ""
  m.seerrPass = ""
  m.seerrApiKey = ""
  m.seerrSessionCookie = ""
  m.seerrUserName = ""

  m.focusTimer.observeField("fire", "onFocusTimer")
  m.qcTimer.observeField("fire", "onQcTimer")
  m.top.observeField("activate", "onActivate")
end sub

sub onActivate()
  sess = ojLoadSession()
  saved = ojTrim(ojStr(ojField(sess, "server", "")))
  if saved <> "" then
    m.server = saved
  else
    m.server = "http://"
  end if
  m.serverName = ojTrim(ojStr(ojField(sess, "serverName", "")))
  last = ojTrim(ojStr(ojField(sess, "lastUser", "")))
  if last = "" then last = ojTrim(ojStr(ojField(sess, "userName", "")))
  m.username = last
  m.password = ""

  seerr = ojLoadSeerr()
  m.seerrUrl = ojTrim(ojStr(ojField(seerr, "url", "")))
  m.seerrApiKey = ojTrim(ojStr(ojField(seerr, "apiKey", "")))
  m.seerrSessionCookie = ojTrim(ojStr(ojField(seerr, "sessionCookie", "")))
  m.seerrUserName = ojTrim(ojStr(ojField(seerr, "userName", "")))
  if m.seerrUserName <> "" then m.seerrUser = m.seerrUserName
  if m.seerrApiKey <> "" and m.seerrSessionCookie = "" then
    m.seerrMethod = "apikey"
  else
    m.seerrMethod = "jellyfin"
  end if
  m.seerrPass = ""

  cancelQuickConnect()
  m.busy = false
  m.qcChecking = false
  m.editActive = false
  m.textPanel.visible = false
  m.top.focusable = true
  m.editTarget = ""
  m.editText = ""
  m.editRow = 0
  m.editCol = 0
  m.editShift = false
  payload = m.top.activate
  m.onlySeerr = payload <> invalid and ojField(payload, "connectSeerr", false) = true
  if m.onlySeerr then
    ' From Settings, already signed in to Jellyfin.
    m.username = ojTrim(ojStr(ojField(sess, "userName", "")))
    if m.seerrUser = "" then m.seerrUser = m.username
    gotoStep(3, 0)
    m.status.text = "Enter the address of your Seerr server, for example 192.168.1.10:5055."
    return
  end if
  m.step = 1
  gotoStep(1, 0)
  m.status.text = "Select Server URL and press OK to type."
end sub

sub onFocusTimer()
  focusMenu()
  m.hint.text = "v2.1.12 retryFocus=" + ojStr(m.top.hasFocus())
end sub

sub focusMenu()
  m.top.setFocus(true)
end sub

sub updateMenuFocus()
  if m.menuFocus = invalid then return
  if m.menuLabels.Count() = 0 or m.menuIndex < 0 then
    m.menuFocus.visible = false
    return
  end if
  m.menuFocus.visible = true
  m.menuFocus.translation = [150, 252 + m.menuIndex * 52]
  for i = 0 to m.menuLabels.Count() - 1
    lbl = m.menuLabels[i]
    if i = m.menuIndex then
      lbl.color = "0xB9A7FFFF"
    else
      lbl.color = "0xFFFFFFFF"
    end if
  end for
end sub

sub cancelQuickConnect()
  m.qcTimer.control = "stop"
  m.qcSecret = ""
  m.qcChecking = false
end sub

sub gotoStep(targetStep, focusIndex)
  m.step = ojClampInt(targetStep, 1, 3)
  renderStep(focusIndex)
  focusMenu()
end sub

sub addRow(rows, actions, label, action)
  rows.Push(label)
  actions.Push(action)
end sub

function fieldDisplay(value, emptyText)
  v = ojTrim(ojStr(value))
  if v = "" then return emptyText
  return v
end function

function seerrMethodLabel(method)
  if method = "local" then return "Local Seerr account"
  if method = "apikey" then return "API key"
  return "Jellyfin account"
end function

function looksLikeServerUrl(url)
  s = ojTrim(ojStr(url))
  if s = "" then return false
  low = LCase(s)
  if not ojStartsWith(low, "http://") and not ojStartsWith(low, "https://") then return false
  p = ojIndexOf(s, "://")
  if p < 0 then return false
  rest = ojMid(s, p + 3, Len(s) - p - 3)
  if rest = "" then return false
  if ojIndexOf(rest, " ") >= 0 then return false
  return true
end function

sub renderStep(focusIndex)
  rows = []
  actions = []

  if m.step = 1 then
    m.stepLabel.text = "Step 1 of 3"
    m.title.text = "Connect to Jellyfin"
    m.subtitle.text = "Enter your Jellyfin server address and test the connection."
    if m.serverName <> "" then
      m.serverInfo.text = "Last connected: " + m.serverName
    else
      m.serverInfo.text = "Example: http://192.168.1.10:8096"
    end if
    addRow(rows, actions, "Server URL: " + fieldDisplay(m.server, "(not set)"), "edit_server")
    addRow(rows, actions, "Connect", "server_connect")
    m.hint.text = "OK: select    Back: exit"
  else if m.step = 2 then
    m.stepLabel.text = "Step 2 of 3"
    m.title.text = "Sign in to Jellyfin"
    label = m.serverName
    if label = "" then label = m.server
    m.subtitle.text = "Sign in to " + label
    m.serverInfo.text = m.server
    addRow(rows, actions, "Username: " + fieldDisplay(m.username, "(not set)"), "edit_username")
    pwText = "(not set)"
    if m.password <> "" then pwText = "(set)"
    addRow(rows, actions, "Password: " + pwText, "edit_password")
    addRow(rows, actions, "Sign In", "login")
    addRow(rows, actions, "Quick Connect", "quick_connect")
    addRow(rows, actions, "Change Server", "change_server")
    addRow(rows, actions, "No account?", "no_account")
    m.hint.text = "OK: select    Back: change server"
  else
    m.stepLabel.text = "Step 3 of 3"
    m.title.text = "Connect Seerr (optional)"
    m.subtitle.text = "Optional: link Overseerr, Jellyseerr or Seerr."
    jf = m.serverName
    if jf = "" then jf = m.server
    m.serverInfo.text = "Jellyfin: " + jf + "  (signed in as " + fieldDisplay(m.username, "user") + ")"
    addRow(rows, actions, "Seerr URL: " + fieldDisplay(m.seerrUrl, "(not set)"), "edit_seerr_url")
    addRow(rows, actions, "Method: " + seerrMethodLabel(m.seerrMethod) + "  (OK to change)", "cycle_method")
    if m.seerrMethod = "apikey" then
      keyText = "(not set)"
      if m.seerrApiKey <> "" then keyText = "(set, " + ojStr(Len(m.seerrApiKey)) + " characters)"
      addRow(rows, actions, "API key: " + keyText, "edit_seerr_key")
    else
      addRow(rows, actions, "Seerr username/email: " + fieldDisplay(m.seerrUser, "(not set)"), "edit_seerr_user")
      spText = "(not set)"
      if m.seerrPass <> "" then spText = "(set)"
      addRow(rows, actions, "Seerr password: " + spText, "edit_seerr_pass")
    end if
    addRow(rows, actions, "Connect Seerr", "seerr_connect")
    addRow(rows, actions, "Skip for now", "finish")
    m.hint.text = "OK: select    Back: skip and finish"
  end if

  m.actions = actions
  for i = 0 to m.menuLabels.Count() - 1
    lbl = m.menuLabels[i]
    if i < rows.Count() then
      lbl.visible = true
      lbl.text = rows[i]
    else
      lbl.visible = false
      lbl.text = ""
    end if
  end for
  m.menuIndex = ojClampInt(focusIndex, 0, rows.Count() - 1)
  updateMenuFocus()
end sub

sub onNavSelected(idx)
  if idx = invalid then idx = m.menuIndex
  idx = ojInt(idx, -1)
  if idx < 0 or idx >= m.actions.Count() then return
  if m.busy then
    m.status.text = "Please wait for the current request to finish..."
    return
  end if


  if m.step = 1 then
    if idx = 0 then
      openTextField("server", "Jellyfin server URL", m.server, false, "Enter the full address, for example http://192.168.1.10:8096", idx)
    else if idx = 1 then
      connectServer()
    end if
  else if m.step = 2 then
    if idx = 0 then
      openTextField("username", "Jellyfin username", m.username, false, "Enter your Jellyfin username", idx)
    else if idx = 1 then
      openTextField("password", "Jellyfin password", m.password, true, "Enter your Jellyfin password", idx)
    else if idx = 2 then
      signIn()
    else if idx = 3 then
      startQuickConnect()
    else if idx = 4 then
      cancelQuickConnect()
      gotoStep(1, 0)
      m.status.text = "Update the server URL if needed, then choose Connect."
    else if idx = 5 then
      showAccountHelp("")
      startTask(ojRequestTo(m.server, "", "GET", "/Branding/Configuration", invalid, invalid), "branding")
    end if
  else
    if idx = 0 then
      openTextField("seerr_url", "Seerr server URL", m.seerrUrl, false, "Any address works, for example 192.168.1.10:5055 or seerr.example.com", idx)
    else if idx = 1 then
      if m.seerrMethod = "jellyfin" then
        m.seerrMethod = "local"
      else if m.seerrMethod = "local" then
        m.seerrMethod = "apikey"
      else
        m.seerrMethod = "jellyfin"
      end if
      if m.seerrMethod = "jellyfin" and m.seerrUser = "" then m.seerrUser = m.username
      renderStep(idx)
      m.status.text = "Seerr sign-in method: " + seerrMethodLabel(m.seerrMethod)
    else if m.seerrMethod = "apikey" then
      if idx = 2 then
        openTextField("seerr_key", "Seerr API key", m.seerrApiKey, true, "Enter your Seerr API key", idx)
      else if idx = 3 then
        connectSeerr()
      else if idx = 4 then
        finishLogin()
      end if
    else
      if idx = 2 then
        openTextField("seerr_user", "Seerr username or email", m.seerrUser, false, "Enter your Jellyfin username or Seerr email", idx)
      else if idx = 3 then
        openTextField("seerr_pass", "Seerr password", m.seerrPass, true, "Enter your Seerr or Jellyfin password", idx)
      else if idx = 4 then
        connectSeerr()
      else if idx = 5 then
        finishLogin()
      end if
    end if
  end if
end sub

sub openTextField(target, title, initial, secure, message, rowIndex)
  m.editActive = true
  m.editTarget = target
  m.editRowIndex = rowIndex
  m.status.text = "Opening keyboard..."
  kb = CreateObject("roSGNode", "StandardKeyboardDialog")
  if kb = invalid then
    m.status.text = "This Roku cannot create the keyboard (needs Roku OS 10+)."
    m.editActive = false
    return
  end if
  kb.title = title
  kb.message = [message]
  kb.buttons = ["Done", "Cancel"]
  tbox = kb.textEditBox
  tbox.maxTextLength = 200
  tbox.secureMode = secure
  tbox.text = ojStr(initial)
  tbox.cursorPosition = Len(tbox.text)
  kb.observeField("buttonSelected", "onKbButton")
  kb.observeField("wasClosed", "onKbClosed")
  m.kb = kb
  m.top.getScene().dialog = kb
end sub

sub onKbButton()
  if m.kb = invalid then return
  if m.kb.buttonSelected = 0 then
    m.editText = m.kb.textEditBox.text
    m.editApply = true
  end if
  m.kb.close = true
end sub

sub onKbClosed()
  apply = (m.editApply = true)
  m.editApply = false
  m.kb = invalid
  closeEdit(apply)
end sub

function keyCharsForRow(r)
  if r = 0 then return "abcdefghij"
  if r = 1 then return "klmnopqrst"
  if r = 2 then return "uvwxyz0123"
  if r = 3 then return "456789.:/-"
  if r = 4 then return "_@?=&+%~#,"
  return ""
end function

function keyCharAt(r, c)
  if r < 5 then
    ch = Mid(keyCharsForRow(r), c + 1, 1)
    if m.editShift then
      code = Asc(ch)
      if code >= 97 and code <= 122 then ch = Chr(code - 32)
    end if
    return ch
  end if
  if r = 5 then
    specials = ["Shift", "Del", "Space", "Clear", "Done", "Cancel"]
    if c < specials.Count() then return ojStr(specials[c])
  end if
  return ""
end function

sub renderEditLabels()
  for r = 0 to 4
    for c = 0 to 9
      lbl = m.keyLabels[r * 10 + c]
      if lbl <> invalid then lbl.text = keyCharAt(r, c)
    end for
  end for
end sub

sub renderEditValue()
  txt = m.editText
  if m.editSecure then
    masked = ""
    for i = 1 to Len(txt)
      masked = masked + "*"
    end for
    txt = masked
  end if
  m.keyValue.text = txt + "_"
end sub

sub updateEditFocus()
  if m.keyFocusBox = invalid then return
  x = 90 + m.editCol * 110
  y = 210 + m.editRow * 54
  m.keyFocusBox.translation = [x, y]
  m.keyFocusBox.visible = true
  for r = 0 to 5
    for c = 0 to 9
      lbl = m.keyLabels[r * 10 + c]
      if lbl <> invalid then
        if r = m.editRow and c = m.editCol then
          lbl.color = "0xB9A7FFFF"
        else
          lbl.color = "0xFFFFFFFF"
        end if
      end if
    end for
  end for
end sub

sub moveEditFocus(key)
  if key = "up" then
    if m.editRow > 0 then m.editRow = m.editRow - 1
  else if key = "down" then
    if m.editRow < 5 then m.editRow = m.editRow + 1
  else if key = "left" then
    if m.editCol > 0 then m.editCol = m.editCol - 1
  else if key = "right" then
    maxCol = 9
    if m.editRow = 5 then maxCol = 5
    if m.editCol < maxCol then m.editCol = m.editCol + 1
  end if
  if m.editRow = 5 and m.editCol > 5 then m.editCol = 5
  updateEditFocus()
end sub

sub activateEditKey()
  r = m.editRow
  c = m.editCol
  if r = 5 then
    if c = 0 then
      m.editShift = not m.editShift
      renderEditLabels()
      updateEditFocus()
    else if c = 1 then
      if Len(m.editText) > 0 then m.editText = Left(m.editText, Len(m.editText) - 1)
      renderEditValue()
    else if c = 2 then
      m.editText = m.editText + " "
      renderEditValue()
    else if c = 3 then
      m.editText = ""
      renderEditValue()
    else if c = 4 then
      closeEdit(true)
    else if c = 5 then
      closeEdit(false)
    end if
  else
    ch = keyCharAt(r, c)
    if ch <> "" then
      m.editText = m.editText + ch
      renderEditValue()
    end if
  end if
end sub

sub closeEdit(applyText)
  if not m.editActive then return
  txt = m.editText
  target = m.editTarget
  rowIndex = m.editRowIndex
  m.editActive = false
  m.editTarget = ""
  m.textPanel.visible = false
  if applyText then applyFieldText(target, txt)
  renderStep(rowIndex)
  focusMenu()
end sub

sub applyFieldText(target, txt)
  if target = "server" then
    ns = ojNormalizeServer(txt)
    if ns = "" then ns = "http://"
    if ns <> m.server then
      m.server = ns
      m.serverName = ""
      if looksLikeServerUrl(ns) then ojSaveServer(ns, "")
    end if
    m.status.text = "Server address updated. Choose Connect to continue."
  else if target = "username" then
    m.username = ojTrim(txt)
    m.status.text = "Username updated."
  else if target = "password" then
    m.password = txt
    m.status.text = "Password updated in memory for this sign-in."
  else if target = "seerr_url" then
    ns = ojTrim(txt)
    if ns = "http://" or ns = "https://" then ns = ""
    if ns <> m.seerrUrl then
      m.seerrUrl = ns
      m.seerrApiKey = ""
      m.seerrSessionCookie = ""
      m.seerrUserName = ""
      ojSaveSeerr(m.seerrUrl, "", "", "")
    end if
    m.status.text = "Seerr URL updated."
  else if target = "seerr_user" then
    m.seerrUser = ojTrim(txt)
    m.status.text = "Seerr username updated."
  else if target = "seerr_pass" then
    m.seerrPass = txt
    m.status.text = "Seerr password updated in memory for this sign-in."
  else if target = "seerr_key" then
    m.seerrApiKey = ojTrim(txt)
    m.status.text = "Seerr API key updated."
  end if
end sub

sub connectServer()
  server = ojNormalizeServer(m.server)
  if not looksLikeServerUrl(server) then
    m.status.text = "Enter a full Jellyfin server URL, for example http://192.168.1.10:8096."
    return
  end if
  m.server = server
  ojSaveServer(server, m.serverName)
  cancelQuickConnect()
  m.busy = true
  m.status.text = "Connecting to " + server + "..."
  req = ojRequestTo(server, "", "GET", "/System/Info/Public", invalid, invalid)
  startTask(req, "server_check")
end sub

sub handleServerCheck(task)
  m.busy = false
  if task.ok <> true then
    m.status.text = "Could not connect: " + ojTaskError(task)
    return
  end if
  data = ojParseJson(task.response)
  if data = invalid or type(data) <> "roAssociativeArray" then
    m.status.text = "That address did not respond like a Jellyfin server."
    return
  end if
  name = ojTrim(ojStr(ojField(data, "ServerName", "")))
  if name = "" then name = ojTrim(ojStr(ojField(data, "ProductName", "")))
  if name = "" then name = "Jellyfin"
  m.serverName = name
  ojSaveServer(m.server, name)
  m.busy = false
  gotoStep(2, 0)
  m.status.text = "Connected to " + name + ". Sign in with your Jellyfin account or Quick Connect."
end sub

sub signIn()
  server = ojNormalizeServer(m.server)
  if not looksLikeServerUrl(server) then
    m.status.text = "Choose Change Server and enter a valid Jellyfin URL."
    return
  end if
  m.server = server
  if m.username = "" then
    m.status.text = "Enter your Jellyfin username."
    return
  end if
  if m.password = "" then
    m.status.text = "Enter your Jellyfin password."
    return
  end if
  cancelQuickConnect()
  m.busy = true
  m.status.text = "Signing in as " + m.username + "..."
  creds = {}
  creds.AddReplace("Username", m.username)
  creds.AddReplace("Pw", m.password)
  req = ojRequestTo(server, "", "POST", "/Users/AuthenticateByName", invalid, creds)
  startTask(req, "login")
end sub

sub handleLogin(task)
  m.busy = false
  if task.ok <> true then
    m.status.text = "Sign in failed: " + ojTaskError(task)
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
  completeJellyfinLogin(token, uid, uname)
end sub

sub completeJellyfinLogin(token, uid, uname)
  if uname = "" then uname = m.username
  if uname = "" then uname = "Jellyfin user"
  m.username = uname
  ojSaveSession(m.server, token, uid, uname, m.serverName)
  cancelQuickConnect()
  if m.seerrMethod = "jellyfin" and m.seerrUser = "" then m.seerrUser = uname
  if m.seerrMethod = "jellyfin" and m.seerrPass = "" and m.password <> "" then m.seerrPass = m.password
  m.busy = false
  gotoStep(3, 0)
  m.status.text = "Signed in as " + uname + ". Seerr is optional: connect it or choose Skip for now."
end sub

sub startQuickConnect()
  server = ojNormalizeServer(m.server)
  if not looksLikeServerUrl(server) then
    m.status.text = "Choose Change Server and enter a valid Jellyfin URL."
    return
  end if
  m.server = server
  cancelQuickConnect()
  m.busy = true
  m.status.text = "Requesting a Quick Connect code..."
  req = ojRequestTo(server, "", "POST", "/QuickConnect/Initiate", invalid, invalid)
  startTask(req, "qc_init")
end sub

sub onQcTimer()
  if m.qcSecret = "" or m.step <> 2 then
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
  if m.step <> 2 or m.qcSecret = "" then
    return
  end if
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
  completeJellyfinLogin(token, uid, uname)
end sub

sub connectSeerr()
  m.seerrTries = ojSeerrAddresses(m.seerrUrl)
  if m.seerrTries.Count() = 0 or not looksLikeServerUrl(m.seerrTries[0]) then
    m.status.text = "Enter a Seerr server URL first, or choose Skip for now."
    return
  end if
  m.seerrProblem = ""
  if m.seerrMethod = "apikey" then
    if m.seerrApiKey = "" then
      m.status.text = "Enter your Seerr API key."
      return
    end if
  else
    if m.seerrUser = "" then
      if m.seerrMethod = "local" then
        m.status.text = "Enter your Seerr account email."
      else
        m.status.text = "Enter your Jellyfin username for Seerr."
      end if
      return
    end if
    if m.seerrPass = "" then
      m.status.text = "Enter your Seerr password."
      return
    end if
  end if

  trySeerr()
end sub

' Asks the next address on the list whether Seerr is there.
sub trySeerr()
  m.busy = true
  m.seerrAt = m.seerrTries.Shift()
  m.status.text = "Looking for Seerr at " + m.seerrAt + "..."
  temp = {}
  temp.url = m.seerrAt
  temp.apiKey = ""
  temp.sessionCookie = ""
  req = ojSeerrRequest(temp, "GET", "/api/v1/status", invalid, invalid, 8000)
  startTask(req, "seerr_status")
end sub

sub handleSeerrStatus(task)
  m.busy = false
  problem = ""
  data = invalid
  if task.ok <> true then
    problem = "Could not reach Seerr: " + ojTaskError(task)
  else
    data = ojParseJson(task.response)
    if data = invalid or type(data) <> "roAssociativeArray" or ojStr(ojField(data, "version", "")) = "" then
      problem = "That address did not respond like a Seerr server."
    end if
  end if
  if problem <> "" then
    if m.seerrProblem = "" then m.seerrProblem = problem
    if m.seerrTries.Count() > 0 then
      trySeerr()
    else
      m.status.text = m.seerrProblem
    end if
    return
  end if
  m.seerrUrl = m.seerrAt
  title = ojTrim(ojStr(ojField(data, "appTitle", "")))
  if title = "" then title = "Seerr"
  ojSaveSeerr(m.seerrUrl, m.seerrApiKey, m.seerrSessionCookie, m.seerrUserName)

  if m.seerrMethod = "apikey" then
    m.busy = true
    m.status.text = "Verifying Seerr API key..."
    temp = {}
    temp.url = m.seerrUrl
    temp.apiKey = m.seerrApiKey
    temp.sessionCookie = ""
    req = ojSeerrRequest(temp, "GET", "/api/v1/auth/me", invalid, invalid, 15000)
    startTask(req, "seerr_me")
  else
    m.busy = true
    m.status.text = "Signing in to " + title + "..."
    temp = {}
    temp.url = m.seerrUrl
    temp.apiKey = ""
    temp.sessionCookie = ""
    body = {}
    path = "/api/v1/auth/jellyfin"
    if m.seerrMethod = "local" then
      path = "/api/v1/auth/local"
      body.AddReplace("email", m.seerrUser)
      body.AddReplace("password", m.seerrPass)
    else
      body.AddReplace("username", m.seerrUser)
      body.AddReplace("email", m.seerrUser)
      body.AddReplace("password", m.seerrPass)
    end if
    req = ojSeerrRequest(temp, "POST", path, invalid, body, 15000)
    startTask(req, "seerr_login")
  end if
end sub

function seerrDisplayName(data, fallback)
  name = ""
  if data <> invalid and type(data) = "roAssociativeArray" then
    name = ojTrim(ojStr(ojField(data, "displayName", "")))
    if name = "" then name = ojTrim(ojStr(ojField(data, "username", "")))
    if name = "" then name = ojTrim(ojStr(ojField(data, "jellyfinUsername", "")))
    if name = "" then name = ojTrim(ojStr(ojField(data, "plexUsername", "")))
    if name = "" then name = ojTrim(ojStr(ojField(data, "email", "")))
  end if
  if name = "" then name = ojStr(fallback)
  return name
end function

sub handleSeerrLogin(task)
  m.busy = false
  if task.ok <> true then
    m.status.text = "Seerr sign-in failed: " + ojTaskError(task)
    return
  end if
  cookie = ojTrim(ojStr(task.setCookie))
  if cookie = "" then
    m.status.text = "Seerr signed in, but no session cookie was returned."
    return
  end if
  data = ojParseJson(task.response)
  name = seerrDisplayName(data, m.seerrUser)
  m.seerrSessionCookie = cookie
  m.seerrApiKey = ""
  m.seerrUserName = name
  ojSaveSeerr(m.seerrUrl, "", cookie, name)
  finishLogin()
end sub

sub handleSeerrMe(task)
  m.busy = false
  if task.ok <> true then
    m.status.text = "Seerr API key check failed: " + ojTaskError(task)
    return
  end if
  data = ojParseJson(task.response)
  name = seerrDisplayName(data, "API key")
  m.seerrSessionCookie = ""
  m.seerrUserName = name
  ojSaveSeerr(m.seerrUrl, m.seerrApiKey, "", name)
  finishLogin()
end sub

sub finishLogin()
  m.busy = false
  cancelQuickConnect()
  ev = {}
  ev.action = "loggedIn"
  ev.seerr = m.onlySeerr = true
  m.top.viewEvent = ev
end sub

' Jellyfin has no sign-up of its own: the server's owner makes accounts.
sub showAccountHelp(message)
  text = "Ask the owner of this server for an account. The OrphanJelly phone or desktop app can write the request: choose Request an account there."
  if message <> "" then text = "From this server: " + message
  m.status.text = text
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
  if tag = "branding" then
    if task.ok = true and m.step = 2 then showAccountHelp(ojPlainText(ojField(ojParseJson(task.response), "LoginDisclaimer", "")))
  else if tag = "server_check" then
    handleServerCheck(task)
  else if tag = "login" then
    handleLogin(task)
  else if tag = "qc_init" then
    handleQcInit(task)
  else if tag = "qc_check" then
    handleQcCheck(task)
  else if tag = "qc_auth" then
    handleQcAuth(task)
  else if tag = "seerr_status" then
    handleSeerrStatus(task)
  else if tag = "seerr_login" then
    handleSeerrLogin(task)
  else if tag = "seerr_me" then
    handleSeerrMe(task)
  end if
end sub

function onKeyEvent(key as string, press as boolean) as boolean
  if not press then return false
  k = LCase(ojStr(key))
  if k = "up" then
    if m.menuIndex > 0 then m.menuIndex = m.menuIndex - 1
    updateMenuFocus()
    return true
  else if k = "down" then
    if m.menuIndex < m.actions.Count() - 1 then m.menuIndex = m.menuIndex + 1
    updateMenuFocus()
    return true
  else if k = "ok" or k = "select" then
    onNavSelected(m.menuIndex)
    return true
  end if
  if k <> "back" then return false
  if m.busy then return true
  if m.step = 2 then
    cancelQuickConnect()
    gotoStep(1, 0)
    m.status.text = "Update the server URL if needed, then choose Connect."
    return true
  else if m.step = 3 then
    finishLogin()
    return true
  end if
  return false
end function
