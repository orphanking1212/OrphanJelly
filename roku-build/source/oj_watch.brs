' What was watched: the exact place, the episodes around it, and what counts as the end.
' Same rules as tv/src/watch.ts, tv/src/util.ts and lib/core/playback.

' A video also "finishes" when the connection breaks. Only its last bit is the end.
function ojReallyEnded(at, length) as boolean
  if length <= 0 then return at > 30
  slack = length * 0.02
  if slack < 20 then slack = 20
  from = length - slack
  if from < length * 0.5 then from = length * 0.5
  return at >= from
end function

' The episodes before and after one. Specials stay among themselves.
function ojNeighbours(all, id)
  out = { before: invalid, after: invalid }
  special = false
  known = false
  for each e in all
    if ojStr(e.Id) = id then
      known = true
      special = (ojInt(e.ParentIndexNumber, 1) = 0)
    end if
  end for
  if not known then return out
  seen = {}
  last = invalid
  found = false
  for each e in all
    eid = ojStr(e.Id)
    if (ojInt(e.ParentIndexNumber, 1) = 0) = special and not seen.DoesExist(eid) then
      seen[eid] = true
      if found then
        out.after = e
        return out
      end if
      if eid = id then
        found = true
        out.before = last
      end if
      last = e
    end if
  end for
  return out
end function

' ---- places the server does not have yet
function ojPlaces()
  sec = CreateObject("roRegistrySection", "OrphanJelly")
  all = ojParseJson(ojStr(sec.Read("unsaved")))
  if all = invalid or type(all) <> "roAssociativeArray" then return {}
  return all
end function

sub ojKeepPlace(p)
  all = ojPlaces()
  all[p.itemId] = { "user": p.userId, "ticks": p.ticks, "at": p.at }
  ojWritePlaces(all)
end sub

sub ojForgetPlace(id)
  all = ojPlaces()
  if not all.DoesExist(id) then return
  all.Delete(id)
  ojWritePlaces(all)
end sub

sub ojWritePlaces(all)
  sec = CreateObject("roRegistrySection", "OrphanJelly")
  sec.Write("unsaved", FormatJson(all))
  sec.Flush()
end sub

function ojSend(req)
  return ojHttpRequest(req.method, req.url, req.headers, req.body, 8000)
end function

function ojSetPlace(p) as integer
  body = { "PlaybackPositionTicks": p.ticks, "LastPlayedDate": p.at }
  r = ojSend(ojRequestTo(p.server, p.token, "POST", "/UserItems/" + p.itemId + "/UserData", { "userId": p.userId }, body))
  if r.status = 404 then r = ojSend(ojRequestTo(p.server, p.token, "POST", "/Users/" + p.userId + "/Items/" + p.itemId + "/UserData", invalid, body))
  return r.status
end function

function ojSecondsOf(iso) as integer
  if Len(ojStr(iso)) < 19 then return 0
  d = CreateObject("roDateTime")
  d.FromISO8601String(Left(ojStr(iso), 19) + "Z")
  return d.AsSeconds()
end function

' Hands over places from when the server could not be reached, unless the title was watched elsewhere since.
sub ojFlushPlaces()
  all = ojPlaces()
  if all.Count() = 0 then return
  sess = ojLoadSession()
  if not ojIsLoggedIn(sess) then return
  now = CreateObject("roDateTime").AsSeconds()
  for each id in all.Keys()
    k = all[id]
    at = ojSecondsOf(k.at)
    if ojStr(k.user) = sess.userId and now - at >= 15 then
      r = ojSend(ojApiRequest(sess, "GET", "/Items", { "ids": id, "userId": sess.userId, "enableUserData": "true" }, invalid))
      if r.status < 200 or r.status >= 300 then return
      items = ojParseItems(ojParseJson(r.body))
      status = 200
      if items.Count() > 0 then
        data = ojUserData(items[0])
        length = ojNum(items[0].RunTimeTicks, 0)
        if ojSecondsOf(ojField(data, "LastPlayedDate", "")) <= at + 20 then
          if length > 0 and k.ticks > length * 0.9 then
            status = ojSend(ojApiRequest(sess, "POST", "/Users/" + sess.userId + "/PlayedItems/" + id, invalid, invalid)).status
          else
            status = ojSetPlace({ "server": sess.server, "token": sess.token, "userId": sess.userId, "itemId": id, "ticks": k.ticks, "at": k.at })
          end if
        end if
      end if
      if status = 0 or status >= 500 then return
      ojForgetPlace(id)
    end if
  end for
end sub

' ---- a new order for the rows of titles at every start and after a long break
' orders remembers the place of each title in each row, so nothing moves in between.
function ojShuffled(list, orders, row = "")
  keyed = []
  for each it in list
    id = row + ojStr(it.Id)
    if not orders.DoesExist(id) then orders[id] = Rnd(0)
    keyed.Push({ "n": orders[id], "x": it })
  end for
  keyed.SortBy("n")
  out = []
  for each k in keyed
    out.Push(k.x)
  end for
  return out
end function

function ojFirst(list, count)
  out = []
  for each it in list
    if out.Count() < count then out.Push(it)
  end for
  return out
end function
