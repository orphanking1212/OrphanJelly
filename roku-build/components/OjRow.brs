sub onContent()
  c = m.top.itemContent
  if c = invalid then return
  onFocusChanged()
  card = c.thumb <> invalid
  for each id in ["thumb", "sub", "desc"]
    m.top.findNode(id).visible = card
  end for
  name = m.top.findNode("name")
  name.text = c.title
  if card then
    name.translation = [172, 4]
    m.top.findNode("thumb").uri = c.thumb
    m.top.findNode("sub").text = c.sub
    m.top.findNode("desc").text = c.desc
  else
    name.translation = [20, 30]
  end if
end sub

' Dark words on the bright bar of the chosen line.
sub onFocusChanged()
  c = ojThemesUi()[ojThemeIndex()].c
  on = m.top.itemHasFocus = true
  colors = { "name": c[2], "sub": c[3], "desc": c[2] }
  for each id in colors
    label = m.top.findNode(id)
    label.color = colors[id]
    if on then label.color = ojInkOn(c)
  end for
end sub
