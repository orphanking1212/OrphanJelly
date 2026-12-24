sub init()
  m.painted = -1
  m.poster = m.top.findNode("poster")
  m.posterBg = m.top.findNode("posterBg")
  m.focusRing = m.top.findNode("focusRing")
  m.title = m.top.findNode("title")
  m.subtitle = m.top.findNode("subtitle")
end sub

sub onContentChanged()
  c = m.top.itemContent
  if c = invalid then return
  ' Recoloring is slow, so not again for every card that scrolls by.
  theme = ojThemeIndex()
  if m.painted <> theme then
    m.painted = theme
    ojApplyTheme(m.top)
  end if
  url = c.posterUrl
  if url = invalid then url = ""
  m.poster.uri = ojStr(url)
  if ojStr(url) = "" then
    m.poster.visible = false
  else
    m.poster.visible = true
  end if
  m.top.findNode("seeAll").visible = c.ojType <> invalid and c.ojType = "All"
  t = c.title
  if t = invalid then t = ""
  m.title.text = ojStr(t)
  d = c.description
  if d = invalid then d = ""
  m.subtitle.text = ojStr(d)
  ' grids keep the original 2:3 card; home rows state their own art size
  w = 190
  art = 280
  x = 10
  if c.cardW <> invalid then
    w = c.cardW
    art = c.cardH
    x = 4
  end if
  for each node in [m.poster, m.posterBg]
    node.translation = [x, 4]
    node.width = w
    node.height = art
  end for
  m.focusRing.translation = [x - 4, 0]
  m.focusRing.width = w + 8
  m.focusRing.height = art + 8
  m.title.translation = [x, art + 10]
  m.title.width = w
  m.title.height = 22
  m.title.maxLines = 1
  m.subtitle.translation = [x, art + 32]
  m.subtitle.width = w
  m.subtitle.height = 20
  bar = m.top.findNode("bar")
  done = 0
  if c.progress <> invalid then done = c.progress
  bar.visible = done > 0
  if bar.visible then
    bar.translation = [x, art - 1]
    bar.width = w * done / 100
  end if
  mark = m.top.findNode("badge")
  back = m.top.findNode("badgeBack")
  mark.visible = c.badge <> invalid
  back.visible = mark.visible
  if mark.visible then
    mark.translation = [x + w - 38, 12]
    back.translation = mark.translation
    if c.badge >= 4 then
      mark.text = "✓"
      back.color = "0x22C55EFF"
    else
      mark.text = "…"
      back.color = "0xF59E0BFF"
    end if
  end if
end sub

sub onFocusChanged()
  if m.top.itemHasFocus = true then
    m.focusRing.visible = true
  else
    m.focusRing.visible = false
  end if
end sub
