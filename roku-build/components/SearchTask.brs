' Keeps every title of the library and answers searches while somebody types.
sub init()
  m.top.functionName = "runSearches"
end sub

sub runSearches()
  port = CreateObject("roMessagePort")
  m.top.observeField("query", port)
  setup = ojSearchSetup()
  index = []
  got = ojKidsRequest("GET", m.top.url, m.top.headers, "", 90000, false)
  if got.status = 200 then
    for each item in ojParseItems(ojParseJson(got.body))
      index.Push({ item: item, entry: ojSearchEntry(ojField(item, "Name", ""), setup) })
    end for
  end if
  ' what was asked while the titles were loading
  ask = m.top.query
  while true
    if ask <> invalid then answer(ask, index, setup)
    msg = wait(0, port)
    ask = invalid
    ' only the newest question matters
    while msg <> invalid
      if type(msg) = "roSGNodeEvent" then ask = msg.getData()
      msg = port.GetMessage()
    end while
  end while
end sub

sub answer(ask, index, setup)
  hits = ojSearchRank(ojStr(ask.text), index, setup)
  most = 80
  if ask.full <> true then most = 5
  items = []
  best = 0
  for each h in hits
    if items.Count() = 0 then best = h.score
    if items.Count() < most then items.Push(h.item)
  end for
  m.top.found = { "seq": ask.seq, "full": ask.full = true, "items": items, "best": best }
end sub
