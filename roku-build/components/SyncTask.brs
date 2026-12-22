sub init()
  m.top.functionName = "listen"
end sub

' Minimal ws:// client (no TLS)
sub listen()
  sock = CreateObject("roStreamSocket")
  addr = CreateObject("roSocketAddress")
  addr.SetHostName(m.top.host)
  addr.SetPort(m.top.port)
  sock.SetSendToAddress(addr)
  if not sock.Connect() then return
  crlf = Chr(13) + Chr(10)
  sock.SendStr("GET " + m.top.path + " HTTP/1.1" + crlf + "Host: " + m.top.host + ":" + m.top.port.ToStr() + crlf + "Upgrade: websocket" + crlf + "Connection: Upgrade" + crlf + "Sec-WebSocket-Key: T3JwaGFuSmVsbHlSb2t1MQ==" + crlf + "Sec-WebSocket-Version: 13" + crlf + crlf)
  buf = CreateObject("roByteArray")
  chunk = CreateObject("roByteArray")
  chunk[4095] = 0
  upgraded = false
  timer = CreateObject("roTimespan")
  while not m.top.quit
    n = sock.GetCountRcvBuf()
    if n > 0 then
      if n > 4096 then n = 4096
      got = sock.Receive(chunk, 0, n)
      for i = 0 to got - 1
        buf.Push(chunk[i])
      end for
    else
      if not sock.IsConnected() then exit while
      sleep(50)
    end if
    if not upgraded then
      for i = 3 to buf.Count() - 1
        if buf[i] = 10 and buf[i - 1] = 13 and buf[i - 2] = 10 and buf[i - 3] = 13 then
          upgraded = true
          buf = tail(buf, i + 1)
          exit for
        end if
      end for
    end if
    while upgraded and buf.Count() >= 2
      size = buf[1] and 127
      start = 2
      if size = 126 then
        if buf.Count() < 4 then exit while
        size = buf[2] * 256 + buf[3]
        start = 4
      else if size = 127 then
        if buf.Count() < 10 then exit while
        size = buf[7] * 65536 + buf[8] * 256 + buf[9]
        start = 10
      end if
      if buf.Count() < start + size then exit while
      op = buf[0] and 15
      if op = 1 then
        body = CreateObject("roByteArray")
        for i = start to start + size - 1
          body.Push(buf[i])
        end for
        m.top.message = body.ToAsciiString()
      else if op = 9 then
        sendFrame(sock, 138, "")
      end if
      buf = tail(buf, start + size)
    end while
    if upgraded and timer.TotalSeconds() >= 25 then
      sendFrame(sock, 129, FormatJson({ "MessageType": "KeepAlive" }))
      timer.Mark()
    end if
  end while
  sock.Close()
end sub

function tail(a, from)
  out = CreateObject("roByteArray")
  for i = from to a.Count() - 1
    out.Push(a[i])
  end for
  return out
end function

' Short frames only; a zero mask leaves the payload unchanged
sub sendFrame(sock, first, text)
  data = CreateObject("roByteArray")
  if text <> "" then data.FromAsciiString(text)
  f = CreateObject("roByteArray")
  f.Push(first)
  f.Push(128 + data.Count())
  for i = 1 to 4
    f.Push(0)
  end for
  f.Append(data)
  sock.Send(f, 0, f.Count())
end sub
