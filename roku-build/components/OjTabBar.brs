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
  m.xs = []
  m.ws = []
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
  fit = m.top.look <> "equal"
  ' Reuse the labels, so an updated list does not blink.
  while m.labels.getChildCount() > m.count
    m.labels.removeChildIndex(m.labels.getChildCount() - 1)
  end while
  m.xs = []
  m.ws = []
  x = 0
  for i = 0 to m.count - 1
    spot = m.labels.getChild(i)
    if spot = invalid then
      spot = m.labels.createChild("Group")
      if m.top.look = "pills" then
        pill = spot.createChild("Poster")
        pill.uri = "pkg:/images/pill.9.png"
        pill.height = 38
      end if
      label = spot.createChild("Label")
      label.id = "text"
      label.horizAlign = "center"
      label.vertAlign = "center"
      label.font = "font:SmallestBoldSystemFont"
      label.color = "0xFFFFFFFF"
      if not fit then
        label.wrap = true
        label.maxLines = 2
      end if
    end if
    label = spot.getChild(spot.getChildCount() - 1)
    label.width = 0
    label.height = 0
    label.text = root.getChild(i).title
    w = m.tabW - 4
    if fit then
      w = Int(label.boundingRect().width)
      if label.text <> "" and w < 1 then w = Len(label.text) * 11
      pad = 34
      if m.top.look = "pills" then pad = 36
      w = w + pad
      if label.text = "" then w = 0
    end if
    spot.translation = [x, 0]
    label.width = w
    label.height = 42
    if m.top.look = "pills" then
      label.height = 38
      spot.getChild(0).width = w
    end if
    m.xs.Push(x)
    m.ws.Push(w)
    x = x + w
    if not fit then x = x + 4
    if m.top.look = "pills" then x = x + 10
  end for
  ' More libraries than fit: the row slides along with the cursor.
  m.whole = x
  if not fit then ojApplyTheme(m.top)
  m.line.visible = m.top.look <> "pills"
  moveTo(m.pos, false)
end sub

' Colors of the two newer looks. The open page stays marked while the cursor
' is somewhere else.
sub paintTabs()
  if m.top.look = "equal" then return
  c = ojThemesUi()[ojThemeIndex()].c
  here = m.top.hasFocus()
  m.line.color = c[1]
  for i = 0 to m.labels.getChildCount() - 1
    spot = m.labels.getChild(i)
    label = spot.getChild(spot.getChildCount() - 1)
    label.color = c[2]
    if i = m.top.openItem then label.color = c[1]
    if m.top.look = "pills" then
      pill = spot.getChild(0)
      pill.blendColor = c[4]
      if i <> m.top.openItem then label.color = c[3]
      if here and i = m.pos then
        pill.blendColor = c[1]
        label.color = ojInkOn(c)
      end if
    end if
  end for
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
  at = m.pos
  ' Without the cursor the line rests under the open page.
  if m.top.look = "tabs" and not m.top.hasFocus() and m.top.openItem >= 0 and m.top.openItem < m.count then at = m.top.openItem
  goal = [m.xs[at] + 14, 43]
  wide = m.ws[at] - 28
  if wide < 0 then wide = 0
  m.line.width = wide
  if m.top.look = "pills" and m.whole > m.top.barWidth then
    shift = m.xs[m.pos] + m.ws[m.pos] - m.top.barWidth
    if shift < 0 then shift = 0
    m.labels.translation = [0 - shift, 0]
  else
    m.labels.translation = [0, 0]
  end if
  m.slide.control = "stop"
  if smooth then
    m.path.keyValue = [m.line.translation, goal]
    m.slide.control = "start"
  else
    m.line.translation = goal
  end if
  m.top.itemFocused = m.pos
  paintTabs()
end sub

sub onFocus()
  if m.top.hasFocus() then
    m.line.opacity = 1.0
  else
    m.line.opacity = 0.45
    stopRepeat()
  end if
  if m.top.look <> "equal" then moveTo(m.pos, false)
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
