sub init()
  m.poster = m.top.findNode("poster")
  m.posterBg = m.top.findNode("posterBg")
  m.focusRing = m.top.findNode("focusRing")
  m.title = m.top.findNode("title")
  m.subtitle = m.top.findNode("subtitle")
end sub

sub onContentChanged()
  c = m.top.itemContent
  if c = invalid then return
  url = c.posterUrl
  if url = invalid then url = ""
  m.poster.uri = ojStr(url)
  if ojStr(url) = "" then
    m.poster.visible = false
  else
    m.poster.visible = true
  end if
  t = c.title
  if t = invalid then t = ""
  m.title.text = ojStr(t)
  d = c.description
  if d = invalid then d = ""
  m.subtitle.text = ojStr(d)
end sub

sub onFocusChanged()
  if m.top.itemHasFocus = true then
    m.focusRing.visible = true
  else
    m.focusRing.visible = false
  end if
end sub
