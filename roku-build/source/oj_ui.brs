' Drawing shared by the player and the title page.

sub ojEmpty(node)
  node.removeChildrenIndex(node.getChildCount(), 0)
end sub

function ojText(parent, x, y, w, h, text, font, color)
  label = parent.createChild("Label")
  label.translation = [x, y]
  label.width = w
  label.height = h
  label.font = font
  label.color = color
  label.text = text
  return label
end function

' A round button with an icon. Wide ones carry their words, the others say them
' underneath while chosen. look: back, ink, onBack, onInk. Returns the width.
function ojButton(parent, x, y, icon, text, on, wide, look) as integer
  size = 52
  w = size
  if wide then w = 78 + Len(text) * 11
  back = look.back
  ink = look.ink
  if on then
    back = look.onBack
    ink = look.onInk
  end if
  shape = parent.createChild("Poster")
  shape.uri = "pkg:/images/round.png"
  if wide then shape.uri = "pkg:/images/pill.9.png"
  shape.translation = [x, y]
  shape.width = w
  shape.height = size
  shape.blendColor = back
  mark = parent.createChild("Poster")
  mark.uri = "pkg:/images/ic_" + icon + ".png"
  mark.translation = [x + 12, y + 12]
  mark.width = 28
  mark.height = 28
  mark.blendColor = ink
  if wide then
    label = ojText(parent, x + 46, y, w - 60, size, text, "font:SmallBoldSystemFont", ink)
    label.vertAlign = "center"
    label.horizAlign = "center"
  else if on then
    lx = x + w / 2 - 200
    label = ojText(parent, lx, y + 56, 400, 26, text, "font:SmallestBoldSystemFont", look.ink)
    label.horizAlign = "center"
    if lx < 0 then
      label.translation = [x, y + 56]
      label.horizAlign = "left"
    end if
  end if
  return w
end function

' The panel at the right for choosing something. marked is the row in use now, or -1.
sub ojPanel(panel, heading, rows, at, marked)
  ojEmpty(panel)
  back = panel.createChild("Rectangle")
  back.width = 440
  back.height = 720
  back.color = "0x0E0E12F5"
  ojText(panel, 30, 40, 390, 44, heading, "font:LargeBoldSystemFont", "0xFFFFFFFF")
  first = at - 4
  if first > rows.Count() - 10 then first = rows.Count() - 10
  if first < 0 then first = 0
  last = first + 9
  if last > rows.Count() - 1 then last = rows.Count() - 1
  for i = first to last
    y = 104 + (i - first) * 56
    ink = "0xFFFFFFFF"
    if i = at then
      bar = panel.createChild("Poster")
      bar.uri = "pkg:/images/row.9.png"
      bar.translation = [16, y]
      bar.width = 408
      bar.height = 50
      ink = "0x101014FF"
    end if
    text = rows[i]
    if i = marked then text = "● " + text
    label = ojText(panel, 32, y, 376, 50, text, "font:SmallBoldSystemFont", ink)
    label.vertAlign = "center"
  end for
  ojText(panel, 30, 676, 390, 26, "OK: choose    Back: close", "font:SmallestSystemFont", "0x9A9AA5FF")
  panel.visible = true
end sub
