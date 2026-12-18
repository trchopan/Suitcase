local M = {}
local yabai = require("lib.yabai")

function M.setup(config, shell)
  local shiftAlt = config.modifiers.shiftAlt
  local shiftCtrl = config.modifiers.shiftCtrl
  local hyper = config.modifiers.hyper
  local bind = shell.bind

  bind(shiftAlt, "j", [[
set id (yabai -m query --windows --window next | jq -r '.id // empty')
if test -n "$id"
    yabai -m window --focus next
else
    yabai -m window --focus first
end
]])

  bind(shiftAlt, "k", [[
set id (yabai -m query --windows --window prev | jq -r '.id // empty')
if test -n "$id"
    yabai -m window --focus prev
else
    yabai -m window --focus last
end
]])

  bind(shiftAlt, "0", "yabai -m space --balance")
  bind(shiftCtrl, "space", "yabai -m space --mirror y-axis")
  bind(hyper, "1", "yabai -m window --space 1")
  bind(hyper, "2", "yabai -m window --space 2")

  bind(hyper, "3", "yabai -m window --grid 8:12:2:1:8:6")
  bind(hyper, "5", "yabai -m window --grid 1:1:0:0:1:1")
  bind(hyper, "4", "yabai -m window --grid 1:2:0:0:1:1")
  bind(hyper, "6", "yabai -m window --grid 1:2:1:0:1:1")
  bind(hyper, "9", "yabai -m window --grid 1:3:2:0:1:1")

  bind(shiftAlt, "return", "yabai -m window --swap first")
  bind(hyper, "j", "yabai -m window --swap next")
  bind(hyper, "k", "yabai -m window --swap prev")
  bind(hyper, "up", "yabai -m window --move rel:0:-100")
  bind(hyper, "down", "yabai -m window --move rel:0:100")
  bind(hyper, "left", "yabai -m window --move rel:-100:0")
  bind(hyper, "right", "yabai -m window --move rel:100:0")

  bind(hyper, "h", "yabai -m window --display prev")
  bind(hyper, "l", "yabai -m window --display next")
  bind(shiftAlt, 27, "yabai -m window --resize bottom_right:-75:0")
  bind(shiftAlt, 24, "yabai -m window --resize bottom_right:75:0")
  bind(hyper, 27, "yabai -m window --resize bottom_right:0:-75")
  bind(hyper, 24, "yabai -m window --resize bottom_right:0:75")

  local appSlots = {a = "Vivaldi", s = "Ghostty", d = "Telegram", f = "Slack", c = "Discord", v = "Finder"}
  local command = string.format("%q -m", config.yabai)
  local focusing = false

  local function focusAppWindow(app)
    if focusing then return end
    focusing = true

    local started = shell.runShell(command .. " query --windows --space", function(exitCode, stdout)
      local windows = exitCode == 0 and yabai.decode(stdout)
      if not windows then
        focusing = false
        hs.alert.show("Could not query yabai windows")
        return
      end

      local candidates = {}
      for _, window in ipairs(windows) do
        if window.app == app and yabai.isStandardWindow(window) then
          table.insert(candidates, window)
        end
      end
      if #candidates == 0 then
        focusing = false
        hs.alert.show("No " .. app .. " windows on this Space")
        return
      end

      -- Focusing a window can reorder the query results.
      table.sort(candidates, function(left, right) return left.id < right.id end)

      local settingsKey = "window_management.last_window." .. app
      local remembered = hs.settings.get(settingsKey)
      local target = candidates[1]
      for index, window in ipairs(candidates) do
        if window["has-focus"] then
          target = candidates[index + 1] or candidates[1]
          break
        end
        if remembered and window.id == remembered.id and window.pid == remembered.pid then
          target = window
        end
      end

      local function finishFocus(code)
        focusing = false
        if code == 0 then
          hs.settings.set(settingsKey, {id = target.id, pid = target.pid})
        else
          hs.alert.show("Could not focus " .. app)
        end
      end

      if target["has-focus"] then
        finishFocus(0)
      elseif not shell.runShell(string.format("%s window --focus %d", command, target.id), finishFocus) then
        finishFocus(1)
      end
    end)
    if not started then
      focusing = false
      hs.alert.show("Could not start the yabai window query")
    end
  end

  for key, app in pairs(appSlots) do
    hs.hotkey.bind(hyper, key, function() focusAppWindow(app) end)
  end

  bind(hyper, "x", "yabai -m window --toggle float")
end

return M
