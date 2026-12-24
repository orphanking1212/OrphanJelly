sub init()
  m.top.functionName = "runTask"
end sub

sub runTask()
  method = ojStr(m.top.method)
  if method = "" then method = "GET"
  timeout = m.top.timeout
  if timeout = invalid then timeout = 15000
  result = ojKidsRequest(method, ojStr(m.top.url), m.top.headers, ojStr(m.top.body), timeout, m.top.forKids = true)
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
