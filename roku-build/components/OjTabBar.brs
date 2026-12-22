' A row of tabs with one underline that slides between them. The underline
' stays visible, dimmed, while the focus is somewhere else.
sub init()
  m.labels = m.top.findNode("labels")
  m.line = m.top.findNode("line")
  m.slide = m.top.findNode("slide")
  m.path = m.top.findNode("path")
  m.repeat = m.top.findNode("repeat")
  m.repeat.observeField("fire", "onRepeat")
  m.top.focusable = true
  m.pos = 0
  m.count = 0
  m.tabW = 120
  m.held = 0
  m.heldTicks = 0
  m.top.observeField("focusedChild", "onFocus")
  onFocus()
end sub

sub onContent()
  root = m.top.content
  if root = invalid then return
  m.count = root.getChildCount()
  if m.count = 0 then return
  m.tabW = Int(m.top.barWidth / m.count)
  if m.tabW > m.top.maxTabWidth then m.tabW = Int(m.top.maxTabWidth)
  ' Reuse the labels, so an updated list does not blink.
  while m.labels.getChildCount() > m.count
    m.labels.removeChildIndex(m.labels.getChildCount() - 1)
  end while
  for i = 0 to m.count - 1
    label = m.labels.getChild(i)
    if label = invalid then
      label = m.labels.createChild("Label")
      label.height = 42
      label.horizAlign = "center"
      label.vertAlign = "center"
      label.wrap = true
      label.maxLines = 2
      label.font = "font:SmallestBoldSystemFont"
      label.color = "0xFFFFFFFF"
    end if
    label.translation = [i * m.tabW, 0]
    label.width = m.tabW - 4
    label.text = root.getChild(i).title
  end for
  ojApplyTheme(m.top)
  m.line.width = m.tabW - 32
  m.line.visible = true
  moveTo(m.pos, false)
end sub

sub onJump()
  moveTo(m.top.jumpToItem, false)
end sub

sub moveTo(target, smooth)
  if m.count = 0 then
    m.pos = target
    return
  end if
  m.pos = ojClampInt(target, 0, m.count - 1)
  goal = [m.pos * m.tabW + 14, 43]
  m.slide.control = "stop"
  if smooth then
    m.path.keyValue = [m.line.translation, goal]
    m.slide.control = "start"
  else
    m.line.translation = goal
  end if
  m.top.itemFocused = m.pos
end sub

sub onFocus()
  if m.top.hasFocus() then
    m.line.opacity = 1.0
  else
    m.line.opacity = 0.45
    stopRepeat()
  end if
end sub

sub onRepeat()
  m.heldTicks = m.heldTicks + 1
  if m.heldTicks > 1 then moveTo(m.pos + m.held, true)
end sub

sub stopRepeat()
  m.held = 0
  m.repeat.control = "stop"
end sub

function onKeyEvent(key as string, press as boolean) as boolean
  k = LCase(ojStr(key))
  if not press then
    stopRepeat()
    return false
  end if
  if k = "left" or k = "right" then
    m.held = 1
    if k = "left" then m.held = -1
    m.heldTicks = 0
    moveTo(m.pos + m.held, true)
    m.repeat.control = "start"
    return true
  end if
  if k = "ok" then
    stopRepeat()
    m.top.itemSelected = m.pos
    return true
  end if
  return false
end function
