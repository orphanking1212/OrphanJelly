sub init()
  m.video = m.top.findNode("video")
  m.video.setCertificatesFile("common:/certs/ca-bundle.crt")
  m.video.initClientCertificates()
  m.top.observeField("command", "onCommand")
  m.video.setFocus(true)
end sub

sub onCommand()
  c = m.top.command
  if c.url <> invalid
    item = CreateObject("roSGNode", "ContentNode")
    item.url = c.url
    item.streamFormat = "hls"
    if c.title <> invalid then item.title = c.title
    if c.start <> invalid then item.playStart = val(c.start)
    m.video.content = item
    m.video.control = "play"
  else if c.cmd = "pause"
    m.video.control = "pause"
  else if c.cmd = "resume"
    m.video.control = "resume"
  else if c.cmd = "seek" and c.at <> invalid
    m.video.seek = val(c.at)
  end if
end sub
