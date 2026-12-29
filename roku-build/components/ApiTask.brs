sub init()
  m.top.functionName = "runTask"
end sub

sub runTask()
  method = ojStr(m.top.method)
  if method = "" then method = "GET"
  timeout = m.top.timeout
  if timeout = invalid then timeout = 15000
  if m.top.afterSave = true then
    waitForSave()
    if m.top.flush = true then ojFlushPlaces()
  end if
  place = m.top.place
  if place <> invalid and place.Count() > 0 then ojKeepPlace(place) else place = invalid
  url = ojStr(m.top.url)
  clock = CreateObject("roTimespan")
  tries = 0
  while true
    result = ojKidsRequest(method, url, m.top.headers, ojStr(m.top.body), timeout, m.top.forKids = true)
    tries = tries + 1
    ' A server that was busy or a network that was just waking up: ask again.
    lost = result = invalid
    if not lost then lost = (result.status = 0 or result.status = 502 or result.status = 503 or result.status = 504)
    if not lost or url = "" or tries >= 3 or clock.TotalSeconds() >= 16 then exit while
    if UCase(method) <> "GET" and place = invalid then exit while
    Sleep(tries * 600)
  end while
  if place <> invalid and not lost then
    ' The server forgets places in the first minutes of a title.
    if result.status < 300 and place.length >= 300 and place.ticks >= 300000000 and place.ticks <= place.length * 1000000.0 then ojSetPlace(place)
    if result.status < 500 then ojForgetPlace(place.itemId)
  end if
  status = 0
  headers = {}
  if result <> invalid then
    status = ojInt(result.status, 0)
    m.top.response = ojStr(result.body)
    m.top.error = ojStr(result.error)
    rh = ojField(result, "headers", invalid)
    if rh <> invalid and type(rh) = "roAssociativeArray" then headers = rh
  else
    m.top.response = ""
    m.top.error = "No response"
  end if
  m.top.responseHeaders = headers
  m.top.setCookie = ojExtractSetCookie(headers, "connect.sid")
  m.top.status = status
  ok = false
  if ojStr(m.top.error) = "" and status >= 200 and status < 300 then ok = true
  m.top.ok = ok
  m.top.done = true
end sub

' What was watched a moment ago belongs in the answer, so its place is saved first.
sub waitForSave()
  clock = CreateObject("roTimespan")
  while ojInt(m.global.ojSaving, 0) > 0 and clock.TotalMilliseconds() < 4000
    Sleep(50)
  end while
end sub
