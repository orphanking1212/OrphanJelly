sub Main(args)
  screen = CreateObject("roSGScreen")
  port = CreateObject("roMessagePort")
  input = CreateObject("roInput")
  input.setMessagePort(port)
  screen.setMessagePort(port)
  scene = screen.CreateScene("Main")
  screen.show()
  if args = invalid then args = {}
  scene.launchArgs = args
  while true
    msg = wait(0, port)
    msgType = type(msg)
    if msgType = "roInputEvent" then
      if msg.isInput() then
        info = msg.getInfo()
        if info <> invalid then
          scene.inputArgs = info
        end if
      end if
    else if msgType = "roSGScreenEvent" then
      if msg.isScreenClosed() then
        return
      end if
    end if
  end while
end sub
