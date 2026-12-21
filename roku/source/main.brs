sub Main(args)
  screen = CreateObject("roSGScreen")
  port = CreateObject("roMessagePort")
  screen.setMessagePort(port)
  input = CreateObject("roInput")
  input.setMessagePort(port)
  scene = screen.CreateScene("Player")
  screen.show()
  scene.command = args
  while true
    msg = wait(0, port)
    if type(msg) = "roInputEvent"
      if msg.isInput() then scene.command = msg.getInfo()
    else if type(msg) = "roSGScreenEvent"
      if msg.isScreenClosed() then return
    end if
  end while
end sub
