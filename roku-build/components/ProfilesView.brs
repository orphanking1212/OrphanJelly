' After signing in, and at every start once there is a PIN: the grown-up's
' profile or the kids'. Only leaving the kids' one asks for the PIN.
sub init()
  m.tiles = m.top.findNode("tiles")
  m.at = 0
  m.top.observeField("activate", "onActivate")
end sub

sub onActivate()
  m.at = 0
  if ojLoadKids().on then m.at = 1
  draw()
  refocus()
end sub

sub refocus()
  if m.top.visible then m.tiles.setFocus(true)
end sub

sub draw()
  kids = ojLoadKids()
  c = ojThemesUi()[ojThemeIndex()].c
  name = ojStr(ojLoadSession().userName)
  if name = "" then name = "Me"
  mine = "Everything"
  if kids.on then mine = "Asks for the PIN"
  limit = "up to 10"
  for each a in ojKidsAges()
    if a.age = kids.age then limit = a.label
  end for
  if Left(limit, 6) <> "up to " then limit = "for " + limit
  list = [
    { "name": name, "sign": UCase(Left(name, 1)), "note": mine, "back": c[1], "ink": c[0] }
    { "name": "Kids", "sign": "K", "note": "Titles " + limit, "back": "0xFBBF24FF", "ink": "0x1F1300FF" }
  ]
  m.tiles.removeChildrenIndex(m.tiles.getChildCount(), 0)
  for i = 0 to 1
    t = list[i]
    x = 380 + i * 290
    if i = m.at then
      ring = m.tiles.createChild("Poster")
      ring.uri = "pkg:/images/tile.png"
      ring.translation = [x - 6, 214]
      ring.width = 242
      ring.height = 242
      ring.blendColor = c[2]
    end if
    back = m.tiles.createChild("Poster")
    back.uri = "pkg:/images/tile.png"
    back.translation = [x, 220]
    back.width = 230
    back.height = 230
    back.blendColor = t.back
    sign = m.tiles.createChild("Label")
    big = CreateObject("roSGNode", "Font")
    big.uri = "font:LargeBoldSystemFont"
    big.size = 110
    sign.font = big
    sign.translation = [x, 220]
    sign.width = 230
    sign.height = 230
    sign.horizAlign = "center"
    sign.vertAlign = "center"
    sign.color = t.ink
    sign.text = t.sign
    label = m.tiles.createChild("Label")
    label.font = "font:MediumBoldSystemFont"
    label.translation = [x, 472]
    label.width = 230
    label.horizAlign = "center"
    label.color = c[3]
    if i = m.at then label.color = c[2]
    label.text = t.name
    note = m.tiles.createChild("Label")
    note.font = "font:SmallestSystemFont"
    note.translation = [x - 20, 510]
    note.width = 270
    note.horizAlign = "center"
    note.color = c[3]
    note.text = t.note
  end for
end sub

sub choose()
  kids = ojLoadKids()
  if m.at = 1 then
    if kids.pin = "" then
      ojChoosePin()
    else
      enter(true)
    end if
  else if kids.on then
    ojOpenKids()
  else
    enter(false)
  end if
end sub

sub onPin(what)
  enter(what = "chosen")
end sub

sub enter(forKids)
  kids = ojLoadKids()
  kids.on = forKids
  ojSaveKids(kids)
  m.top.viewEvent = { "action": "home" }
end sub

function onKeyEvent(key as string, press as boolean) as boolean
  if not press then return false
  k = LCase(ojStr(key))
  if k = "left" then
    m.at = 0
  else if k = "right" then
    m.at = 1
  else if k = "ok" then
    choose()
    return true
  else
    return false
  end if
  draw()
  return true
end function
