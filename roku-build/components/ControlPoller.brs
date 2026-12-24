sub init()
  m.top.functionName = "runPoller"
end sub

sub runPoller()
  base = ojTrim(ojStr(m.top.controlUrl))
  if base = "" then return
  while ojEndsWith(base, "/")
    base = ojMid(base, 0, Len(base) - 1)
  end while
  since = ojInt(m.top.since, 0)
  if since < 0 then since = 0
  port = CreateObject("roMessagePort")
  tickCount = 0
  while true
    if m.top.stopPoller = true then exit while
    finalBody = ojTrim(ojStr(m.top.finalStatus))
    if finalBody <> "" then
      ojHttpRequest("POST", base + "/status", ojContentHeaders(), finalBody, 3000)
      exit while
    end if
    body = ojTrim(ojStr(m.top.statusBody))
    if body <> "" then
      ojHttpRequest("POST", base + "/status", ojContentHeaders(), body, 3000)
    end if
    pollUrl = base + "/poll?since=" + ojStr(since)
    res = ojHttpRequest("GET", pollUrl, {}, "", 4000)
    if res <> invalid and ojInt(res.status, 0) >= 200 and ojInt(res.status, 0) < 300 then
      data = ojParseJson(res.body)
      if data <> invalid and type(data) = "roAssociativeArray" then
        cmds = ojField(data, "commands", invalid)
        if cmds <> invalid and type(cmds) = "roArray" then
          hasAny = false
          for each c in cmds
            if c <> invalid and type(c) = "roAssociativeArray" then
              seq = ojInt(ojField(c, "seq", 0), 0)
              if seq > since then
                since = seq
                hasAny = true
              end if
            end if
          end for
          if hasAny then
            tickCount = tickCount + 1
            m.top.commands = cmds
            m.top.tick = tickCount
          end if
        end if
      end if
    end if
    wait(400, port)
  end while
end sub
