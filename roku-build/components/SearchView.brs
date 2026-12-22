sub init()
  m.searchBar = m.top.findNode("searchBar")
  m.grid = m.top.findNode("grid")
  m.status = m.top.findNode("status")
  m.sess = invalid
  m.query = ""
  m.inGrid = false
  m.mode = ""
  m.dlg = invalid
  m.tasks = []
  m.reqSeq = 0
  m.dlg = invalid
  m.searchBar.observeField("itemSelected", "onSearchSelected")
  m.grid.observeField("itemSelected", "onGridSelected")
  m.top.observeField("activate", "onActivate")
end sub

sub onActivate()
  sess = ojLoadSession()
  if not ojIsLoggedIn(sess) then
    emitBack()
    return
  end if
  m.sess = sess
  m.query = ""
  m.inGrid = false
  m.grid.visible = false
  m.grid.content = invalid
  m.status.text = "Select the search box to find movies, shows and episodes."
  rebuildBar()
  m.searchBar.setFocus(true)
end sub

sub rebuildBar()
  root = CreateObject("roSGNode", "ContentNode")
  child = root.createChild("ContentNode")
  if m.query = "" then
    child.title = "Search: (press OK to type)"
  else
    child.title = "Search: " + m.query
  end if
  m.searchBar.content = root
end sub

sub onSearchSelected()
  openKeyboard()
end sub

sub openKeyboard()
  dlg = CreateObject("roSGNode", "KeyboardDialog")
  dlg.title = "Search Jellyfin"
  dlg.text = m.query
  dlg.buttons = ["OK", "Cancel"]
  dlg.observeField("buttonSelected", "onKeyboardSelected")
  m.dlg = dlg
  m.top.getScene().dialog = dlg
end sub

sub onKeyboardSelected()
  dlg = m.dlg
  if dlg = invalid then return
  btn = ojInt(dlg.buttonSelected, -1)
  txt = ojCompressSpace(ojTrim(ojStr(dlg.text)))
  dlg.close = true
  scene = m.top.getScene()
  if scene <> invalid then scene.dialog = invalid
  m.dlg = invalid
  m.searchBar.setFocus(true)
  if btn = 0 and txt <> "" then
    m.query = txt
    rebuildBar()
    runSearch()
  else
    rebuildBar()
  end if
end sub

sub runSearch()
  if m.sess = invalid then return
  m.status.text = "Searching for \"" + m.query + "\"..."
  m.grid.visible = false
  params = {}
  params.AddReplace("userId", ojStr(ojField(m.sess, "userId", "")))
  params.AddReplace("searchTerm", m.query)
  params.AddReplace("recursive", "true")
  params.AddReplace("includeItemTypes", "Movie,Series,Episode,BoxSet")
  params.AddReplace("sortBy", "SortName")
  params.AddReplace("sortOrder", "Ascending")
  params.AddReplace("limit", 80)
  params.AddReplace("fields", "PrimaryImageAspectRatio,Overview")
  req = ojApiRequest(m.sess, "GET", "/Items", params, invalid)
  startTask(req, "search")
end sub

sub startTask(req, tag)
  m.reqSeq = m.reqSeq + 1
  reqId = tag + "-" + ojStr(m.reqSeq)
  task = CreateObject("roSGNode", "ApiTask")
  task.tag = tag
  task.reqId = reqId
  task.method = ojStr(ojField(req, "method", "GET"))
  task.url = ojStr(ojField(req, "url", ""))
  h = ojField(req, "headers", invalid)
  if h = invalid then h = {}
  task.headers = h
  task.body = ojStr(ojField(req, "body", ""))
  task.timeout = ojInt(ojField(req, "timeout", 15000), 15000)
  task.observeField("done", "onTaskDone")
  m.tasks.Push(task)
  task.control = "RUN"
end sub

sub onTaskDone(ev)
  task = ev.getRoSGNode()
  if task = invalid then return
  rid = ojStr(task.reqId)
  remaining = []
  for each t in m.tasks
    if ojStr(t.reqId) <> rid then remaining.Push(t)
  end for
  m.tasks = remaining
  tag = ojStr(task.tag)
  if tag = "search" then handleSearch(task)
end sub

sub handleSearch(task)
  if task.ok <> true then
    if ojInt(task.status, 0) = 401 then
      ojClearSession()
      emitBack()
      return
    end if
    m.status.text = ojTaskError(task)
    return
  end if
  items = ojParseItems(ojParseJson(task.response))
  root = CreateObject("roSGNode", "ContentNode")
  for each item in items
    c = root.createChild("ContentNode")
    fillItemNode(c, item)
  end for
  m.grid.content = root
  if items.Count() = 0 then
    m.status.text = "No results for \"" + m.query + "\"."
    m.grid.visible = false
    m.searchBar.setFocus(true)
    m.inGrid = false
  else
    m.status.text = ""
    m.grid.visible = true
    m.grid.setFocus(true)
    m.inGrid = true
  end if
end sub

sub fillItemNode(c, item)
  if item = invalid then return
  if not ojHasField(c, "posterUrl") then c.addField("posterUrl", "string", false)
  if not ojHasField(c, "ojId") then c.addField("ojId", "string", false)
  if not ojHasField(c, "ojType") then c.addField("ojType", "string", false)
  c.title = ojStr(ojField(item, "Name", "Untitled"))
  c.description = ojItemSubtitle(item)
  c.posterUrl = ojItemPoster(m.sess, item)
  c.ojId = ojStr(ojField(item, "Id", ""))
  c.ojType = ojStr(ojField(item, "Type", ""))
end sub

sub onGridSelected()
  root = m.grid.content
  if root = invalid then return
  idx = ojInt(m.grid.itemSelected, -1)
  itemNode = root.getChild(idx)
  if itemNode = invalid then return
  item = {}
  item.id = ojStr(itemNode.ojId)
  item.title = ojStr(itemNode.title)
  item.type = ojStr(itemNode.ojType)
  ev = {}
  ev.action = "details"
  ev.item = item
  m.top.viewEvent = ev
end sub

sub emitBack()
  ev = {}
  ev.action = "back"
  m.top.viewEvent = ev
end sub

function onKeyEvent(key as string, press as boolean) as boolean
  if not press then return false
  k = LCase(ojStr(key))
  if k = "back" then
    if m.inGrid then
      m.inGrid = false
      m.searchBar.setFocus(true)
      return true
    end if
    emitBack()
    return true
  end if
  return false
end function
