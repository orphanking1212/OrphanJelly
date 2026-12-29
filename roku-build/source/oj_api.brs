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
  result = { status: 0, body: "", error: "", headers: {} }
  u = ojTrim(ojStr(url))
  if u = "" then
    result.error = "No URL for request"
    return result
  end if
  verb = UCase(ojTrim(ojStr(method)))
  if verb = "" then verb = "GET"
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
  if verb = "POST" or verb = "PUT" then
    started = xfer.AsyncPostFromString(payload)
  else
    xfer.SetRequest(verb)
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
  resHeaders = event.GetResponseHeaders()
  if resHeaders <> invalid and type(resHeaders) = "roAssociativeArray" then
    result.headers = resHeaders
  end if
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
    ch = ojMid(seed, idx, 1)
    v = Asc(ch) + i * 7
    v = v - Int(v / 16) * 16
    out = out + ojMid(chars, v, 1)
  end for
  return out
end function

function ojAuthHeader(token)
  device = ojDeviceId()
  h = "MediaBrowser Client=""OrphanJelly"", Device=""Roku"", DeviceId=""" + device + """, Version=""" + ojAppVersion() + """"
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
    if ojIsString(body) then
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
  sess.lastUser = ojTrim(ojStr(sec.Read("lastUser")))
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
  if ojTrim(ojStr(userName)) <> "" then sec.Write("lastUser", ojTrim(ojStr(userName)))
  sec.Flush()
end function

function ojSaveServer(server, serverName)
  sec = CreateObject("roRegistrySection", "OrphanJelly")
  sec.Write("server", ojNormalizeServer(server))
  if serverName <> invalid then sec.Write("serverName", ojStr(serverName))
  sec.Flush()
end function

function ojLoadSeerr()
  sec = CreateObject("roRegistrySection", "OrphanJelly")
  s = {}
  s.url = ojNormalizeServer(ojStr(sec.Read("seerrUrl")))
  s.apiKey = ojTrim(ojStr(sec.Read("seerrApiKey")))
  s.sessionCookie = ojTrim(ojStr(sec.Read("seerrSessionCookie")))
  s.userName = ojTrim(ojStr(sec.Read("seerrUserName")))
  s.connected = s.url <> "" and (s.apiKey <> "" or s.sessionCookie <> "")
  return s
end function

function ojSaveSeerr(url, apiKey, sessionCookie, userName)
  sec = CreateObject("roRegistrySection", "OrphanJelly")
  sec.Write("seerrUrl", ojNormalizeServer(url))
  sec.Write("seerrApiKey", ojStr(apiKey))
  sec.Write("seerrSessionCookie", ojStr(sessionCookie))
  sec.Write("seerrUserName", ojStr(userName))
  sec.Flush()
end function

function ojClearSeerr()
  sec = CreateObject("roRegistrySection", "OrphanJelly")
  sec.Write("seerrUrl", "")
  sec.Write("seerrApiKey", "")
  sec.Write("seerrSessionCookie", "")
  sec.Write("seerrUserName", "")
  sec.Flush()
end function

function ojSeerrHeaders(seerr, includeJson)
  h = {}
  h.AddReplace("Accept", "application/json")
  if includeJson then h.AddReplace("Content-Type", "application/json")
  cookie = ojTrim(ojStr(ojField(seerr, "sessionCookie", "")))
  key = ojTrim(ojStr(ojField(seerr, "apiKey", "")))
  if cookie <> "" then
    h.AddReplace("Cookie", cookie)
  else if key <> "" then
    h.AddReplace("X-Api-Key", key)
  end if
  return h
end function

function ojSeerrRequest(seerr, method, path, params, body, timeout)
  if seerr = invalid then return ojRequest(method, "", {}, body, timeout)
  url = ojMakeUrl(ojField(seerr, "url", ""), path, params)
  headers = ojSeerrHeaders(seerr, body <> invalid)
  return ojRequest(method, url, headers, body, timeout)
end function

function ojSeerrAuthRequest(baseUrl, method, identifier, password)
  seerr = {}
  seerr.url = ojNormalizeServer(baseUrl)
  if method = "local" then
    body = {}
    body.AddReplace("email", ojStr(identifier))
    body.AddReplace("password", ojStr(password))
    return ojSeerrRequest(seerr, "POST", "/api/v1/auth/local", invalid, body, 15000)
  end if
  body = {}
  body.AddReplace("username", ojStr(identifier))
  body.AddReplace("email", ojStr(identifier))
  body.AddReplace("password", ojStr(password))
  return ojSeerrRequest(seerr, "POST", "/api/v1/auth/jellyfin", invalid, body, 15000)
end function

function ojCookieValueFromHeader(raw, cookieName)
  s = ojStr(raw)
  name = ojStr(cookieName)
  target = LCase(name) + "="
  low = LCase(s)
  idx = ojIndexOf(low, target)
  while idx >= 0
    okStart = true
    if idx > 0 then
      prev = ojMid(s, idx - 1, 1)
      if prev <> " " and prev <> Chr(10) and prev <> Chr(13) and prev <> "," and prev <> ";" then
        okStart = false
      end if
    end if
    if okStart then
      rest = ojMid(s, idx, Len(s) - idx)
      endIdx = Len(rest)
      for each sep in [";", ",", Chr(13), Chr(10)]
        p = ojIndexOf(rest, sep)
        if p >= 0 and p < endIdx then endIdx = p
      end for
      pair = ojTrim(ojMid(rest, 0, endIdx))
      if Len(pair) > Len(name) + 1 then return pair
    end if
    idx = ojIndexOfFrom(low, target, idx + 1)
  end while
  return ""
end function

function ojExtractSetCookie(headers, cookieName)
  if headers = invalid then return ""
  if type(headers) <> "roAssociativeArray" then return ""
  for each k in headers
    if LCase(ojStr(k)) = "set-cookie" then
      v = headers[k]
      vt = type(v)
      if vt = "roArray" then
        for each part in v
          c = ojCookieValueFromHeader(ojStr(part), cookieName)
          if c <> "" then return c
        end for
      else if vt = "roAssociativeArray" then
        for each kk in v
          c = ojCookieValueFromHeader(ojStr(v[kk]), cookieName)
          if c <> "" then return c
        end for
      else
        c = ojCookieValueFromHeader(ojStr(v), cookieName)
        if c <> "" then return c
      end if
    end if
  end for
  return ""
end function

function ojSeerrConnected(seerr)
  if seerr = invalid then return false
  url = ojTrim(ojStr(ojField(seerr, "url", "")))
  if url = "" then return false
  cookie = ojTrim(ojStr(ojField(seerr, "sessionCookie", "")))
  key = ojTrim(ojStr(ojField(seerr, "apiKey", "")))
  return cookie <> "" or key <> ""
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
  params.AddReplace("ApiKey", ojStr(ojField(sess, "token", "")))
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

' Quality steps, best first. Automatic starts with the original and moves down
' by itself when the connection is too slow. A chosen step always re-encodes, so
' the video really is that size.
function ojQualityLevels()
  return [
    { label: "Automatic", bitrate: 0, height: 0 },
    { label: "1080p · 10 Mbps", bitrate: 10000000, height: 1080 },
    { label: "720p · 4 Mbps", bitrate: 4000000, height: 720 },
    { label: "480p · 2 Mbps", bitrate: 2000000, height: 480 }
  ]
end function

function ojPlaybackUrl(sess, itemId, sourceId, playSessionId, audioIndex, subtitleIndex, quality, source, hevc)
  if sess = invalid then return ""
  params = {}
  params.AddReplace("DeviceId", ojStr(ojField(sess, "deviceId", ojDeviceId())))
  params.AddReplace("MediaSourceId", ojStr(sourceId))
  codec = ""
  rate = 0
  if source <> invalid then
    rate = ojNum(ojField(source, "Bitrate", 0), 0)
    for each st in ojStreamList(ojField(source, "MediaStreams", invalid), "Video")
      if codec = "" then codec = LCase(ojStr(ojField(st, "Codec", "")))
      if codec = "h264" and ojInt(ojField(st, "BitDepth", 8), 8) > 8 then codec = "h264 10 bit"
    end for
  end if
  asIs = (ojInt(subtitleIndex, -1) < 0 and ojInt(quality, 0) = 0)
  hevc = (hevc and asIs and codec = "hevc")
  params.AddReplace("VideoCodec", "h264")
  if hevc then params.AddReplace("VideoCodec", "hevc,h264")
  params.AddReplace("AudioCodec", "aac")
  ' The server repacks a file only when it fits under the limit, which starts far
  ' sooner than converting. So a big file needs a limit above its own size.
  limit = 12000000
  if asIs and (codec = "h264" or hevc) then
    limit = 20000000
    if rate * 1.2 > limit then limit = Int(rate * 1.2)
  end if
  params.AddReplace("VideoBitrate", ojStr(limit))
  params.AddReplace("AudioBitrate", "192000")
  if ojInt(subtitleIndex, -1) >= 0 then params.AddReplace("SubtitleMethod", "Encode")
  if limit < 20000000 then limit = 20000000
  params.AddReplace("MaxStreamingBitrate", ojStr(limit))
  params.AddReplace("TranscodingMaxAudioChannels", "2")
  params.AddReplace("h264-profile", "high,main,baseline,constrainedbaseline")
  params.AddReplace("h264-level", "41")
  params.AddReplace("PlaySessionId", ojStr(playSessionId))
  params.AddReplace("ApiKey", ojStr(ojField(sess, "token", "")))
  params.AddReplace("SegmentContainer", "ts")
  if hevc then params.AddReplace("SegmentContainer", "mp4")
  params.AddReplace("MinSegments", "1")
  ' Pieces that begin between key frames show up as torn pictures.
  params.AddReplace("BreakOnNonKeyFrames", "false")
  levels = ojQualityLevels()
  level = levels[ojClampInt(quality, 0, levels.Count() - 1)]
  if level.bitrate > 0 then
    params.AddReplace("MaxStreamingBitrate", ojStr(level.bitrate))
    params.AddReplace("VideoBitrate", ojStr(level.bitrate))
    ' The server ignores a height that comes without a width.
    params.AddReplace("MaxWidth", ojStr(Int(level.height * 16 / 9 + 0.5)))
    params.AddReplace("MaxHeight", ojStr(level.height))
    params.AddReplace("AllowVideoStreamCopy", "false")
    params.AddReplace("AllowAudioStreamCopy", "false")
  end if
  if audioIndex <> invalid and ojInt(audioIndex, -1) >= 0 then
    params.AddReplace("AudioStreamIndex", ojInt(audioIndex, -1))
  end if
  if subtitleIndex <> invalid and ojInt(subtitleIndex, -1) >= 0 then
    params.AddReplace("SubtitleStreamIndex", ojInt(subtitleIndex, -1))
    params.AddReplace("SubtitleMethod", "Encode")
  end if
  return ojMakeUrl(ojField(sess, "server", ""), "/Videos/" + ojStr(itemId) + "/master.m3u8", params)
end function

' Audio, subtitle and version choices of an item, for the player and for the
' details page. sourceId may be "" for the first version.
function ojTracks(item, sourceId)
  out = { sources: [], source: invalid, sourceId: ojStr(ojField(item, "Id", "")), audio: [], subs: [], audioIndex: -1, subtitleIndex: -1 }
  list = ojField(item, "MediaSources", invalid)
  if list <> invalid and type(list) = "roArray" then out.sources = list
  for each src in out.sources
    if out.source = invalid or (sourceId <> "" and ojStr(ojField(src, "Id", "")) = sourceId) then out.source = src
  end for
  streams = invalid
  defaultAudio = -1
  defaultSub = -1
  if out.source <> invalid then
    sid = ojStr(ojField(out.source, "Id", ""))
    if sid <> "" then out.sourceId = sid
    streams = ojField(out.source, "MediaStreams", invalid)
    defaultAudio = ojInt(ojField(out.source, "DefaultAudioStreamIndex", -1), -1)
    defaultSub = ojInt(ojField(out.source, "DefaultSubtitleStreamIndex", -1), -1)
  end if
  if streams = invalid then streams = ojField(item, "MediaStreams", invalid)
  for each st in ojStreamList(streams, "Audio")
    out.audio.Push({ index: ojInt(ojField(st, "Index", -1), -1), label: ojStreamLabel(st) })
  end for
  out.subs.Push({ index: -1, label: "Off" })
  for each st in ojStreamList(streams, "Subtitle")
    out.subs.Push({ index: ojInt(ojField(st, "Index", -1), -1), label: ojStreamLabel(st) })
  end for
  if out.audio.Count() > 0 then
    out.audioIndex = out.audio[0].index
    if ojChoiceExists(out.audio, defaultAudio) then out.audioIndex = defaultAudio
  end if
  if ojChoiceExists(out.subs, defaultSub) then out.subtitleIndex = defaultSub
  return out
end function

function ojChoiceExists(choices, index)
  for each c in choices
    if c.index = index then return true
  end for
  return false
end function

function ojChoiceLabel(choices, index)
  for each c in choices
    if c.index = index then return c.label
  end for
  return ""
end function

' The Video menu: other versions of the file first, then quality steps.
function ojVideoChoices(tracks)
  out = []
  if tracks.sources.Count() > 1 then
    for i = 0 to tracks.sources.Count() - 1
      src = tracks.sources[i]
      sid = ojStr(ojField(src, "Id", ""))
      label = ojStr(ojField(src, "Name", ""))
      if label = "" then label = "Version " + ojStr(i + 1)
      out.Push({ kind: "source", id: sid, label: label })
    end for
  end if
  levels = ojQualityLevels()
  for i = 0 to levels.Count() - 1
    out.Push({ kind: "quality", id: ojStr(i), label: levels[i].label })
  end for
  return out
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
  info.deviceId = ojQueryGet(q, "DeviceId")
  info.audioIndex = ojInt(ojQueryGet(q, "AudioStreamIndex"), -1)
  info.subtitleIndex = ojInt(ojQueryGet(q, "SubtitleStreamIndex"), -1)
  itemId = ""
  server = ojUrlOrigin(u)
  p = ojIndexOf(u, "/Videos/")
  if p >= 0 then
    server = ojMid(u, 0, p)
    rest = ojMid(u, p + 8, Len(u) - p - 8)
    slash = ojIndexOf(rest, "/")
    if slash > 0 then itemId = ojMid(rest, 0, slash)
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

function ojAppVersion()
  app = CreateObject("roAppInfo")
  if app = invalid then return "0"
  return app.GetVersion()
end function

' ---- subtitles from the internet, found by the server's own plugins
function ojSubtitleLanguages()
  return [{ id: "eng", label: "English" }, { id: "spa", label: "Spanish" }, { id: "fre", label: "French" }, { id: "ger", label: "German" }, { id: "ita", label: "Italian" }, { id: "por", label: "Portuguese" }, { id: "dut", label: "Dutch" }, { id: "pol", label: "Polish" }, { id: "rus", label: "Russian" }, { id: "ukr", label: "Ukrainian" }, { id: "tur", label: "Turkish" }, { id: "ara", label: "Arabic" }, { id: "hin", label: "Hindi" }, { id: "jpn", label: "Japanese" }, { id: "kor", label: "Korean" }, { id: "chi", label: "Chinese" }]
end function

function ojLanguageName(code)
  for each l in ojSubtitleLanguages()
    if l.id = code then return l.label
  end for
  return code
end function

' The subtitle language of the user's server profile, English without one.
function ojWantedSubtitleLanguage(user)
  code = ""
  if user <> invalid and type(user) = "roAssociativeArray" then
    code = ojTrim(ojStr(ojField(ojField(user, "Configuration", {}), "SubtitleLanguagePreference", "")))
  end if
  if code = "" then code = "eng"
  return code
end function

function ojSubtitleSearchRequest(sess, itemId, language)
  req = ojApiRequest(sess, "GET", "/Items/" + itemId + "/RemoteSearch/Subtitles/" + ojUrlEncode(language), invalid, invalid)
  req.timeout = 60000
  return req
end function

function ojSubtitleDownloadRequest(sess, itemId, subtitleId)
  req = ojApiRequest(sess, "POST", "/Items/" + itemId + "/RemoteSearch/Subtitles/" + ojUrlEncode(subtitleId), invalid, invalid)
  req.timeout = 60000
  return req
end function

' Search answers as choices, ending with the way to another language.
function ojFoundSubtitles(data)
  out = []
  if data <> invalid and type(data) = "roArray" then
    for each f in data
      id = ojStr(ojField(f, "Id", ""))
      label = ojTrim(ojStr(ojField(f, "Name", "")))
      if label = "" then label = "Subtitles"
      from = ojStr(ojField(f, "ProviderName", ""))
      if from <> "" then label = label + "  (" + from + ")"
      if id <> "" and out.Count() < 40 then out.Push({ id: id, label: label })
    end for
  end if
  out.Push({ id: "", label: "Another language..." })
  return out
end function

function ojSubtitleProblem(task)
  status = ojInt(task.status, 0)
  if status = 401 or status = 403 then return "Your account may not download subtitles. The server owner can allow it."
  return "Subtitles: " + ojTaskError(task)
end function

' The number of the subtitle in after that was not in before, or -1.
function ojNewSubtitle(before, after)
  count = {}
  for each c in before
    key = "k" + c.label
    count[key] = ojInt(ojField(count, key, 0), 0) + 1
  end for
  for each c in after
    key = "k" + c.label
    n = ojInt(ojField(count, key, 0), 0)
    if n = 0 then return c.index
    count[key] = n - 1
  end for
  return -1
end function

' A new file can renumber the streams: the same place in the list is the
' same sound track.
function ojSameTrack(before, after, index)
  for i = 0 to before.Count() - 1
    if before[i].index = index and i < after.Count() then return after[i].index
  end for
  return index
end function

' Every address worth trying for what someone typed, likeliest first; the same
' rules as the phone app's seerr_address.dart.
function ojSeerrAddresses(typed)
  out = []
  parts = CreateObject("roRegex", "^((?:https?://)?)([^/?#]+)([^?#]*)", "i").Match(ojTrim(ojStr(typed)))
  if parts.Count() < 3 then return out
  scheme = LCase(parts[1])
  host = parts[2]
  if LCase(host) = "http:" or LCase(host) = "https:" then return out
  path = ""
  if parts.Count() > 3 then path = parts[3]
  path = CreateObject("roRegex", "/+$", "").Replace(path, "")
  short = CreateObject("roRegex", "/(login|setup|discover|requests|issues|users|profile|settings|movie|tv|api/v1)(/.*)?$", "").Replace(path, "")
  port = CreateObject("roRegex", ":[0-9]+$", "").IsMatch(host)
  name = CreateObject("roRegex", "[a-z]", "i").IsMatch(host) and ojIndexOf(host, ".") >= 0 and not ojStartsWith(host, "[")
  schemes = ["http://", "https://"]
  if scheme = "https://" then
    schemes = ["https://"]
  else if scheme <> "" and port then
    schemes = ["http://"]
  else if name and not port then
    schemes = ["https://", "http://"]
  end if
  paths = [path]
  if short <> path then paths.Push(short)
  for each p in paths
    for each s in schemes
      out.Push(s + host + p)
    end for
  end for
  if not port and scheme <> "https://" then out.Push("http://" + host + ":5055")
  return out
end function
