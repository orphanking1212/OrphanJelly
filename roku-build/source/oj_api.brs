' Jellyfin API, session storage and HTTP helpers for OrphanJelly Roku.

function ojContentHeaders()
  h = {}
  h.AddReplace("Content-Type", "application/json")
  return h
end function

function ojParseJson(text)
  if text = invalid then return invalid
  s = ojTrim(ojStr(text))
  if s = "" then return invalid
  data = invalid
  data = ParseJson(s)
  return data
end function

function ojHttpRequest(method, url, headers, body, timeout)
  result = { status: 0, body: "", error: "" }
  u = ojTrim(ojStr(url))
  if u = "" then
    result.error = "No URL for request"
    return result
  end if
  m = UCase(ojTrim(ojStr(method)))
  if m = "" then m = "GET"
  if timeout = invalid then timeout = 15000
  if timeout <= 0 then timeout = 15000

  port = CreateObject("roMessagePort")
  xfer = CreateObject("roUrlTransfer")
  xfer.setMessagePort(port)
  xfer.SetUrl(u)
  xfer.SetCertificatesFile("common:/certs/ca-bundle.crt")
  xfer.InitClientCertificates()
  if headers <> invalid and type(headers) = "roAssociativeArray" then
    for each k in headers
      v = headers[k]
      if v <> invalid then
        xfer.AddHeader(ojStr(k), ojStr(v))
      end if
    end for
  end if

  payload = ""
  if body <> invalid then payload = ojStr(body)
  started = true
  if m = "POST" or m = "PUT" then
    started = xfer.AsyncPostFromString(payload)
  else
    xfer.SetRequest(m)
    started = xfer.AsyncGetToString()
  end if
  if started = false then
    result.error = "Could not start network request"
    return result
  end if

  event = wait(timeout, port)
  if event = invalid then
    result.error = "Request timed out"
    return result
  end if
  if type(event) <> "roUrlEvent" then
    result.error = "Unexpected network response"
    return result
  end if

  code = event.GetResponseCode()
  if code = invalid then code = 0
  if code < 0 then code = 0
  result.status = code
  responseBody = event.GetString()
  if responseBody = invalid then responseBody = ""
  result.body = responseBody
  if code = 0 then
    reason = event.GetFailureReason()
    if reason = invalid or reason = "" then reason = "Network error"
    result.error = ojStr(reason)
  end if
  return result
end function

function ojDeviceId()
  sec = CreateObject("roRegistrySection", "OrphanJelly")
  id = ojTrim(ojStr(sec.Read("deviceId")))
  if id = "" then
    tryId = ""
    di = CreateObject("roDeviceInfo")
    tryId = ojTrim(ojStr(di.GetChannelClientId()))
    if tryId = "" then tryId = "roku-" + ojRandomHex(20)
    id = tryId
    sec.Write("deviceId", id)
    sec.Flush()
  end if
  return id
end function

function ojRandomHex(n)
  chars = "0123456789abcdef"
  out = ""
  dt = CreateObject("roDateTime")
  seed = ojStr(dt.AsSeconds()) + ojStr(dt.GetMilliseconds())
  L = Len(seed)
  if L = 0 then seed = "1"
  L = Len(seed)
  for i = 0 to n - 1
    idx = i - Int(i / L) * L
    ch = Mid(seed, idx, 1)
    v = Asc(ch) + i * 7
    v = v - Int(v / 16) * 16
    out = out + Mid(chars, v, 1)
  end for
  return out
end function

function ojAuthHeader(token)
  device = ojDeviceId()
  h = "MediaBrowser Client=""OrphanJelly"", Device=""Roku"", DeviceId=""" + device + """, Version=""1.0.0"""
  tok = ojStr(token)
  if tok <> "" then h = h + ", Token=""" + tok + """"
  return h
end function

function ojAuthHeaders(token, includeJson)
  h = {}
  auth = ojAuthHeader(token)
  h.AddReplace("Authorization", auth)
  h.AddReplace("X-Emby-Authorization", auth)
  tok = ojStr(token)
  if tok <> "" then h.AddReplace("X-Emby-Token", tok)
  h.AddReplace("Accept", "application/json")
  if includeJson then h.AddReplace("Content-Type", "application/json")
  return h
end function

function ojMakeUrl(base, path, params)
  b = ojNormalizeServer(base)
  if b = "" then return ""
  p = ojStr(path)
  if p = "" then p = "/"
  if not ojStartsWith(p, "/") then p = "/" + p
  url = b + p
  qs = ojBuildQuery(params)
  if qs <> "" then
    if ojIndexOf(url, "?") >= 0 then
      url = url + "&" + qs
    else
      url = url + "?" + qs
    end if
  end if
  return url
end function

function ojRequest(method, url, headers, body, timeout)
  req = {}
  req.method = UCase(ojTrim(ojStr(method)))
  if req.method = "" then req.method = "GET"
  req.url = ojStr(url)
  req.headers = headers
  req.body = ""
  if body <> invalid then
    bt = type(body)
    if bt = "String" then
      req.body = body
    else
      req.body = FormatJson(body)
    end if
  end if
  req.timeout = ojInt(timeout, 15000)
  return req
end function

function ojRequestTo(server, token, method, path, params, body)
  includeJson = (body <> invalid)
  headers = ojAuthHeaders(token, includeJson)
  url = ojMakeUrl(server, path, params)
  return ojRequest(method, url, headers, body, 15000)
end function

function ojApiRequest(sess, method, path, params, body)
  if sess = invalid then return ojRequest(method, "", {}, body, 15000)
  return ojRequestTo(ojField(sess, "server", ""), ojField(sess, "token", ""), method, path, params, body)
end function

function ojLoadSession()
  sec = CreateObject("roRegistrySection", "OrphanJelly")
  sess = {}
  sess.server = ojNormalizeServer(ojStr(sec.Read("server")))
  sess.token = ojTrim(ojStr(sec.Read("token")))
  sess.userId = ojTrim(ojStr(sec.Read("userId")))
  sess.userName = ojTrim(ojStr(sec.Read("userName")))
  sess.serverName = ojTrim(ojStr(sec.Read("serverName")))
  sess.deviceId = ojDeviceId()
  return sess
end function

function ojSaveSession(server, token, userId, userName, serverName)
  sec = CreateObject("roRegistrySection", "OrphanJelly")
  sec.Write("server", ojNormalizeServer(server))
  sec.Write("token", ojStr(token))
  sec.Write("userId", ojStr(userId))
  sec.Write("userName", ojStr(userName))
  sec.Write("serverName", ojStr(serverName))
  sec.Flush()
end function

function ojSaveServer(server)
  sec = CreateObject("roRegistrySection", "OrphanJelly")
  sec.Write("server", ojNormalizeServer(server))
  sec.Flush()
end function

function ojClearSession()
  sec = CreateObject("roRegistrySection", "OrphanJelly")
  sec.Write("token", "")
  sec.Write("userId", "")
  sec.Write("userName", "")
  sec.Write("serverName", "")
  sec.Flush()
end function

function ojIsLoggedIn(sess)
  if sess = invalid then return false
  return ojStr(ojField(sess, "server", "")) <> "" and ojStr(ojField(sess, "token", "")) <> "" and ojStr(ojField(sess, "userId", "")) <> ""
end function

function ojTaskError(task)
  if task = invalid then return "Request failed"
  status = ojInt(task.status, 0)
  err = ojTrim(ojStr(task.error))
  if err <> "" then return err
  body = ojStr(task.response)
  data = ojParseJson(body)
  if data <> invalid and type(data) = "roAssociativeArray" then
    msg = ojTrim(ojStr(ojField(data, "Message", "")))
    if msg = "" then msg = ojTrim(ojStr(ojField(data, "error", "")))
    if msg = "" then msg = ojTrim(ojStr(ojField(data, "Error", "")))
    if msg <> "" then return msg
  end if
  if status = 401 then return "Not authorized. Sign in again or check your password."
  if status = 403 then return "The server refused this action."
  if status = 404 then return "Not found on the server."
  if status >= 500 then return "Server error (HTTP " + ojStr(status) + ")."
  if status = 0 then return "Could not reach the server."
  return "Request failed (HTTP " + ojStr(status) + ")."
end function

function ojImageUrl(sess, itemId, maxHeight)
  if sess = invalid then return ""
  id = ojStr(itemId)
  if id = "" then return ""
  params = {}
  params.AddReplace("maxHeight", ojInt(maxHeight, 400))
  params.AddReplace("quality", 90)
  params.AddReplace("api_key", ojStr(ojField(sess, "token", "")))
  return ojMakeUrl(ojField(sess, "server", ""), "/Items/" + id + "/Images/Primary", params)
end function

function ojItemPoster(sess, item)
  if item = invalid then return ""
  id = ojStr(ojField(item, "Id", ""))
  itemType = ojStr(ojField(item, "Type", ""))
  if itemType = "Episode" then
    sid = ojStr(ojField(item, "SeriesId", ""))
    if sid <> "" then id = sid
  end if
  return ojImageUrl(sess, id, 400)
end function

function ojPlaybackUrl(sess, itemId, sourceId, playSessionId, audioIndex, subtitleIndex)
  if sess = invalid then return ""
  params = {}
  params.AddReplace("DeviceId", ojStr(ojField(sess, "deviceId", ojDeviceId())))
  params.AddReplace("MediaSourceId", ojStr(sourceId))
  params.AddReplace("VideoCodec", "h264")
  params.AddReplace("AudioCodec", "aac")
  params.AddReplace("MaxStreamingBitrate", "20000000")
  params.AddReplace("TranscodingMaxAudioChannels", "2")
  params.AddReplace("h264-profile", "high,main,baseline,constrainedbaseline")
  params.AddReplace("h264-level", "41")
  params.AddReplace("PlaySessionId", ojStr(playSessionId))
  params.AddReplace("ApiKey", ojStr(ojField(sess, "token", "")))
  params.AddReplace("SegmentContainer", "ts")
  params.AddReplace("MinSegments", "1")
  params.AddReplace("BreakOnNonKeyFrames", "true")
  if audioIndex <> invalid and ojInt(audioIndex, -1) >= 0 then
    params.AddReplace("AudioStreamIndex", ojInt(audioIndex, -1))
  end if
  if subtitleIndex <> invalid and ojInt(subtitleIndex, -1) >= 0 then
    params.AddReplace("SubtitleStreamIndex", ojInt(subtitleIndex, -1))
  end if
  return ojMakeUrl(ojField(sess, "server", ""), "/Videos/" + ojStr(itemId) + "/master.m3u8", params)
end function

function ojPlaybackInfoFromUrl(url)
  info = {}
  u = ojStr(url)
  q = ojParseQuery(u)
  tok = ojQueryGet(q, "ApiKey")
  if tok = "" then tok = ojQueryGet(q, "api_key")
  info.token = tok
  info.mediaSourceId = ojQueryGet(q, "MediaSourceId")
  info.playSessionId = ojQueryGet(q, "PlaySessionId")
  itemId = ""
  server = ojUrlOrigin(u)
  p = ojIndexOf(u, "/Videos/")
  if p >= 0 then
    server = Mid(u, 0, p)
    rest = Mid(u, p + 8, Len(u) - p - 8)
    slash = ojIndexOf(rest, "/")
    if slash > 0 then itemId = Mid(rest, 0, slash)
  end if
  info.server = server
  info.itemId = itemId
  return info
end function

function ojPlaybackBody(itemId, sourceId, playSessionId, positionTicks, paused)
  body = {}
  body.AddReplace("ItemId", ojStr(itemId))
  body.AddReplace("MediaSourceId", ojStr(sourceId))
  body.AddReplace("PlaySessionId", ojStr(playSessionId))
  body.AddReplace("PositionTicks", positionTicks)
  body.AddReplace("IsPaused", paused)
  body.AddReplace("PlayMethod", "Transcode")
  body.AddReplace("CanSeek", true)
  return body
end function

function ojStreamList(streams, typeName)
  out = []
  if streams = invalid then return out
  if type(streams) <> "roArray" then return out
  for each st in streams
    if st <> invalid and LCase(ojStr(ojField(st, "Type", ""))) = LCase(typeName) then
      out.Push(st)
    end if
  end for
  return out
end function

function ojStreamLabel(st)
  if st = invalid then return "Track"
  title = ojTrim(ojStr(ojField(st, "DisplayTitle", "")))
  if title = "" then title = ojTrim(ojStr(ojField(st, "Title", "")))
  if title = "" then title = ojTrim(ojStr(ojField(st, "Language", "")))
  if title = "" then title = "Track " + ojStr(ojField(st, "Index", "?"))
  return title
end function
