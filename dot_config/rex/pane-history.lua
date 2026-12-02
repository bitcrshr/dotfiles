-- Run by the watcher service on the Rex server's machine: track focus changes
-- from keyboard, mouse, and Rex actions. The last_pane action in init.lua runs
-- in whichever client pressed the key, possibly on another machine, so it asks
-- this script for history through the server instead of sharing files.
assert(rex.call("client.set_label", { label = "rex-pane-history" }))
local history = {}
local function observe(session_id)
  local view = rex.session.view{ session_id = session_id }
  if not view then
    -- --all attaches only once the script body has run, so the startup scan
    -- below has to attach to each session itself to read its view.
    local attached = rex.session.attach{ session_id = session_id }
    view = attached and attached.view
  end
  if not view then return end
  for _, window in ipairs(view.windows or {}) do
    local id, current = window.window_id, window.focused_block_id
    if id and current then
      local old = history[id]
      if not old or old.current ~= current then
        history[id] = { current = current, previous = old and old.current }
      end
    end
  end
end

-- last_pane reads a window's history with get, then records its own switch
-- with set so repeat presses don't wait for the focus event to arrive here.
rex.on("client_perform_requested", function(_, ev)
  local args = ev.args or {}
  local reply = { call_id = ev.call_id }
  if ev.action == "pane_history.get" then
    reply.result = history[args.window_id] or {}
  elseif ev.action == "pane_history.set" then
    history[args.window_id] = { current = args.current, previous = args.previous }
    -- A reply needs a result or an error, or the requester waits it out.
    reply.result = history[args.window_id]
  else
    reply.error = { code = "not_found", message = "unknown action " .. tostring(ev.action) }
  end
  -- Not asserted: a requester that gave up shouldn't stop the watcher.
  rex.call("client.reply", reply)
end)
rex.on("session_view_changed", function(ctx) observe(ctx.session_id) end)
rex.on("window_closed", function(_, ev) history[ev.window_id] = nil end)
local result = assert(rex.call("session.list"))
for _, session in ipairs(result.sessions or {}) do observe(session.session_id) end
