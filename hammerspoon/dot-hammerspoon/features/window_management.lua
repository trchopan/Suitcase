local M = {}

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

  local windowSlots = {}
  local slotKeys = {"a", "s", "d", "w", "e"}
  local assignmentModal = hs.hotkey.modal.new(hyper, "z")

  function assignmentModal:entered()
    hs.alert.show("Assign window: a s d w e")
  end

  assignmentModal:bind({}, "escape", function()
    assignmentModal:exit()
  end)

  for _, key in ipairs(slotKeys) do
    local slotKey = key

    assignmentModal:bind({}, slotKey, function()
      assignmentModal:exit()
      shell.runShell(string.format("%q -m query --windows --window", config.yabai), function(exitCode, stdout)
        if exitCode ~= 0 then
          hs.alert.show("Could not query the focused window")
          return
        end

        local decoded, window = pcall(hs.json.decode, stdout)
        if not decoded or not window or not window.id then
          hs.alert.show("Could not read the focused window")
          return
        end

        windowSlots[slotKey] = window.id
        hs.alert.show(string.format("Assigned %s: %s", slotKey, window.app or window.id))
      end)
    end)

    hs.hotkey.bind(hyper, slotKey, function()
      local windowID = windowSlots[slotKey]
      if not windowID then
        hs.alert.show(string.format("No window assigned to %s", slotKey))
        return
      end

      local command = string.format([[
%q -m query --windows --window %d >/dev/null 2>&1
or exit 2
%q -m window --focus %d
]], config.yabai, windowID, config.yabai, windowID)

      shell.runShell(command, function(exitCode)
        if exitCode == 2 then
          windowSlots[slotKey] = nil
          hs.alert.show(string.format("Window assigned to %s no longer exists", slotKey))
        elseif exitCode ~= 0 then
          hs.alert.show(string.format("Could not focus window assigned to %s", slotKey))
        end
      end)
    end)
  end

  bind(hyper, "x", "yabai -m window --toggle float")
end

return M
