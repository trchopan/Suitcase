local M = {}
local yabai = require("lib.yabai")

local function canToggleFloat(window)
  return window["root-window"] and window["has-ax-reference"] and window["can-move"]
    and window.subrole == "AXStandardWindow" and window.level == 0
    and not window["is-sticky"] and not window["is-native-fullscreen"]
    and type(window["is-floating"]) == "boolean"
end

function M.setup(config, shell)
  local log = hs.logger.new("layout", "warning")
  local command = string.format("%q -m", config.yabai)
  local settingsKey = "layout_toggle.bsp"
  local saved = hs.settings.get(settingsKey) or {}
  local spaces = saved.spaces or {}
  local overrides = saved.overrides or {}
  local lastToggleAt = 0
  local busy = false
  local toggleRequested = false

  local query = string.format([[
set spaces (%s query --spaces | string collect)
or exit 1
set windows (%s query --windows | string collect)
or exit 1
printf '{"spaces":%%s,"windows":%%s}\n' "$spaces" "$windows"
]], command, command)

  local function reconcile(snapshot, toggle, done)
    local focusedSpace
    local active = {}
    local spaceIndexes = {}
    for _, space in ipairs(snapshot.spaces) do
      local key = tostring(space.id)
      spaceIndexes[key] = space.index
      if space["has-focus"] then focusedSpace = space end
      if space.type == "bsp" then
        active[space.index] = spaces[key]
      end
    end

    local layout
    local spaceKey
    local leaving
    if toggle then
      if not focusedSpace then
        done(false)
        return
      end
      spaceKey = tostring(focusedSpace.id)
      leaving = focusedSpace.type == "bsp"
      layout = leaving and "float" or "bsp"
      active[focusedSpace.index] = not leaving and {} or nil
    end

    local windowsByID = {}
    local first = {}
    for _, window in ipairs(snapshot.windows) do
      windowsByID[tostring(window.id)] = window
      if active[window.space] and (window.app == "Vivaldi" or window.app == "Ghostty")
        and canToggleFloat(window) and yabai.isStandardWindow(window) then
        local candidates = first[window.space] or {}
        candidates[window.app] = candidates[window.app] or window
        first[window.space] = candidates
      end
    end

    local changed = false
    for index, selection in pairs(active) do
      for _, app in ipairs({"Vivaldi", "Ghostty"}) do
        local remembered = selection[app]
        local window = remembered and windowsByID[tostring(remembered.id)]
        if not window or window.space ~= index or window.app ~= app or window.pid ~= remembered.pid
          or not canToggleFloat(window) or not yabai.isStandardWindow(window) then
          local candidate = first[index] and first[index][app]
          selection[app] = candidate and {id = candidate.id, pid = candidate.pid}
          if remembered or candidate then changed = true end
        end
      end
    end

    local commands = {}
    local changes = {}
    local layoutCommand
    if layout then
      layoutCommand = string.format("%s space %d --layout %s\nor exit 1\necho layout-changed",
        command, focusedSpace.index, layout)
      if leaving then
        table.insert(commands, layoutCommand)
      else
        table.insert(commands, "set -l float_failed 0")
      end
    end

    for id, original in pairs(overrides) do
      local window = windowsByID[id]
      if not window or window.pid ~= original.pid then
        overrides[id] = nil
        changed = true
      end
    end

    for _, window in ipairs(snapshot.windows) do
      if canToggleFloat(window) then
        local id = tostring(window.id)
        local selection = active[window.space]
        local original = overrides[id]
        local current = window["is-floating"]
        local desired
        if selection then
          local selected = selection[window.app]
          desired = not selected or selected.id ~= window.id
        elseif original then
          desired = original.floating
        end

        if desired ~= nil and desired ~= current then
          -- Yabai retiles an un-floated window into the focused Space.
          if desired or (focusedSpace and window.space == focusedSpace.index) then
            local update = string.format("%s window %d --toggle float; and echo %d", command, window.id, window.id)
            if layout == "bsp" then update = update .. "; or set float_failed 1" end
            table.insert(commands, update)
            changes[id] = {original = original or {pid = window.pid, floating = current}, restoring = not selection}
          end
        elseif original and (not selection or current == original.floating) then
          overrides[id] = nil
          changed = true
        end
      end
    end

    if layoutCommand and not leaving then
      table.insert(commands, "test $float_failed -eq 0; or exit 1")
      table.insert(commands, layoutCommand)
    end
    if layout then
      local padding = leaving and 0 or 5
      if leaving then
        table.insert(commands, "if pgrep -x borders >/dev/null; killall borders >/dev/null 2>&1; end")
      else
        table.insert(commands, [[
if not pgrep -x borders >/dev/null
    nohup borders active_color=0xff00FF31 inactive_color=0x00000000 width=5.0 >/dev/null 2>&1 &
end]])
      end
      for _, setting in ipairs({"top_padding", "bottom_padding", "left_padding", "right_padding", "window_gap"}) do
        table.insert(commands, string.format("%s config %s %d", command, setting, padding))
      end
    end

    local function finish(stdout)
      local layoutChanged = false
      for line in stdout:gmatch("[^\r\n]+") do
        if line == "layout-changed" then
          layoutChanged = true
        elseif changes[line] then
          local change = changes[line]
          overrides[line] = not change.restoring and change.original or nil
          changes[line] = nil
          changed = true
        end
      end
      if layoutChanged then
        spaces[spaceKey] = active[focusedSpace.index]
        changed = true
      end
      if not layout or layoutChanged then
        for key in pairs(spaces) do
          local index = spaceIndexes[key]
          if not index or not active[index] then
            spaces[key] = nil
            changed = true
          end
        end
      end
      if changed then
        hs.settings.set(settingsKey, {spaces = spaces, overrides = overrides})
      end
      if next(changes) then log.w("Could not update all floating windows") end
      done(not layout or layoutChanged)
    end

    if #commands == 0 then
      finish("")
    elseif not shell.runShell(table.concat(commands, "\n"), function(_, stdout) finish(stdout) end) then
      finish("")
    end
  end

  local function refresh()
    if busy or (not toggleRequested and not next(spaces) and not next(overrides)) then return end
    local toggle = toggleRequested
    toggleRequested = false
    busy = true

    local function done(ok)
      busy = false
      if not ok then
        if toggle then hs.alert.show("Could not toggle yabai layout") end
        log.w("Could not update yabai layout")
      end
    end

    if not shell.runShell(query, function(exitCode, stdout)
      local snapshot = exitCode == 0 and yabai.decode(stdout)
      if snapshot and type(snapshot.spaces) == "table" and type(snapshot.windows) == "table" then
        reconcile(snapshot, toggle, done)
      else
        done(false)
      end
    end) then
      done(false)
    end
  end

  hs.hotkey.bind(config.modifiers.hyper, 44, function()
    local now = hs.timer.secondsSinceEpoch()
    if now - lastToggleAt < 0.2 then return end
    lastToggleAt = now
    toggleRequested = not toggleRequested
    refresh()
  end)

  -- A window can enter a BSP Space without a window-created event (for example, when moved from another Space).
  M.timer = hs.timer.doEvery(1, refresh)
end

return M
