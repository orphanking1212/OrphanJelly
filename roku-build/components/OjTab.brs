sub onContent()
  if m.top.itemContent = invalid then return
  ojApplyTheme(m.top)
  m.top.findNode("text").text = m.top.itemContent.title
end sub

sub onFocus()
  m.top.findNode("line").visible = m.top.itemHasFocus
end sub
