sub onContent()
  c = m.top.itemContent
  if c = invalid then return
  ojApplyTheme(m.top)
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
