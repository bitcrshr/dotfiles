-- Run by the watcher service: track focus changes from keyboard, mouse, and
-- Rex actions. Windows normally sets USERPROFILE rather than HOME.
local home = os.getenv("HOME") or os.getenv("USERPROFILE")
local directory = home .. "/.local/state/rex-pane-history/"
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
        local previous = old and old.current or ""
        history[id] = { current = current, previous = previous }
        local path = directory .. id
        local file = assert(io.open(path .. ".tmp", "w"))
        file:write(current, "\n", previous, "\n")
        file:close()
        -- Windows can't rename over an existing file; overwrite it in place.
        if not os.rename(path .. ".tmp", path) then
          os.remove(path .. ".tmp")
          file = assert(io.open(path, "w"))
          file:write(current, "\n", previous, "\n")
          file:close()
        end
      end
    end
  end
end

rex.on("session_view_changed", function(ctx) observe(ctx.session_id) end)
rex.on("window_closed", function(_, ev)
  history[ev.window_id] = nil
  os.remove(directory .. ev.window_id)
end)
local result = assert(rex.call("session.list"))
for _, session in ipairs(result.sessions or {}) do observe(session.session_id) end
