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
  local slotKeys = {"a", "s", "d", "f", "c", "v"}
  local appSlots = {d = "Ghostty", f = "Slack", c = "Telegram", v = "Discord"}
  local browserSlots = {a = "choptr", s = "Works"}
  local browserSettings = "window_management.vivaldi."
  -- Yabai does not expose profiles. Use the last known title to recover a missing ID.
  local browserSeeds = {
    a = {id = 15171, pid = 7742, app = "Vivaldi"},
    s = {
      id = 15167,
      pid = 7742,
      app = "Vivaldi",
      title = "GitHub - feschber/lan-mouse: mouse & keyboard sharing via LAN · GitHub - Vivaldi",
    },
  }
  local browserWindows = {}
  for key, seed in pairs(browserSeeds) do
    local saved = hs.settings.get(browserSettings .. key)
    if seed.title and saved and not saved.title and saved.id == seed.id and saved.pid == seed.pid then
      saved.title = seed.title
    end
    browserWindows[key] = saved or seed
  end

  local assignmentModal = hs.hotkey.modal.new(hyper, "z")

  local function isVivaldiWindow(window)
    return window.app == "Vivaldi" and window.subrole == "AXStandardWindow" and window.level == 0
  end

  local function rememberBrowserWindow(key, window)
    local previous = browserWindows[key]
    if previous.id == window.id and previous.pid == window.pid and previous.title == window.title then
      return
    end

    local assignment = {id = window.id, pid = window.pid, app = window.app, title = window.title}
    browserWindows[key] = assignment
    hs.settings.set(browserSettings .. key, assignment)
  end

  local function queryWindows(selector, onSuccess)
    local command = string.format("%q -m query --windows%s", config.yabai, selector)
    local started = shell.runShell(command, function(exitCode, stdout)
      if exitCode ~= 0 then
        hs.alert.show("Could not query yabai windows")
        return
      end

      local decoded, windows = pcall(hs.json.decode, stdout)
      if not decoded or type(windows) ~= "table" then
        hs.alert.show("Could not read yabai windows")
        return
      end

      onSuccess(windows)
    end)
    if not started then
      hs.alert.show("Could not start the yabai window query")
    end
  end

  local function refreshSlots(showResult)
    queryWindows("", function(windows)
      local byID = {}
      local byApp = {}
      for _, window in ipairs(windows) do
        byID[window.id] = window
        if window.subrole == "AXStandardWindow" and window.level == 0 then
          if not byApp[window.app] or window["has-focus"] then
            byApp[window.app] = window
          end
        end
      end

      local function findOpenWindow(assignment)
        local window = assignment and byID[assignment.id]
        if window and window.pid == assignment.pid and window.app == assignment.app then
          return window
        end
      end

      local missingBrowserKeys = {}
      local claimedBrowserIDs = {}
      for _, key in ipairs(slotKeys) do
        local app = appSlots[key]
        if app then
          local current = findOpenWindow(windowSlots[key])
          windowSlots[key] = current and current.app == app and current or byApp[app]
        elseif browserSlots[key] then
          local window = findOpenWindow(browserWindows[key])
          windowSlots[key] = window
          if window then
            claimedBrowserIDs[window.id] = true
            rememberBrowserWindow(key, window)
          else
            table.insert(missingBrowserKeys, key)
          end
        end
      end

      if #missingBrowserKeys == 1 then
        local key = missingBrowserKeys[1]
        local title = browserWindows[key].title
        if title and title ~= "" then
          local candidate
          for _, window in ipairs(windows) do
            if isVivaldiWindow(window) and window.title == title and not claimedBrowserIDs[window.id] then
              if candidate then
                candidate = nil
                break
              end
              candidate = window
            end
          end

          if candidate then
            windowSlots[key] = candidate
            rememberBrowserWindow(key, candidate)
          end
        end
      end

      if showResult then
        local missing = {}
        for _, key in ipairs(slotKeys) do
          if not windowSlots[key] then
            if browserSlots[key] then
              table.insert(missing, string.format("%s (%s: focus it, then Hyper+z → %s)", key, browserSlots[key], key))
            elseif appSlots[key] then
              table.insert(missing, string.format("%s (%s)", key, appSlots[key]))
            end
          end
        end
        hs.alert.show(#missing == 0 and "Window shortcuts refreshed" or "Unassigned: " .. table.concat(missing, ", "))
      end
    end)
  end

  function assignmentModal:entered()
    hs.alert.show("e: refresh shortcuts · Assign focused window: " .. table.concat(slotKeys, ", "))
  end

  assignmentModal:bind({}, "escape", function()
    assignmentModal:exit()
  end)

  assignmentModal:bind({}, "e", function()
    assignmentModal:exit()
    refreshSlots(true)
  end)

  for _, key in ipairs(slotKeys) do
    local slotKey = key

    assignmentModal:bind({}, slotKey, function()
      assignmentModal:exit()
      queryWindows(" --window", function(window)
        if not window.id then
          hs.alert.show("Could not read the focused window")
          return
        end

        local profile = browserSlots[slotKey]
        if profile then
          if not isVivaldiWindow(window) then
            hs.alert.show("Focus the Vivaldi window for " .. profile)
            return
          end

          rememberBrowserWindow(slotKey, window)
        end

        windowSlots[slotKey] = window
        hs.alert.show(string.format("Assigned %s: %s", slotKey, profile or window.app))
      end)
    end)

    hs.hotkey.bind(hyper, slotKey, function()
      local window = windowSlots[slotKey]
      if not window then
        hs.alert.show(string.format("No window assigned to %s. Refresh with Hyper+z → e", slotKey))
        return
      end

      local command = string.format([[
%q -m query --windows --window %d >/dev/null 2>&1
 or exit 2
 %q -m window --focus %d
]], config.yabai, window.id, config.yabai, window.id)

      shell.runShell(command, function(exitCode)
        if exitCode == 2 then
          if windowSlots[slotKey] == window then
            windowSlots[slotKey] = nil
            hs.alert.show(string.format("Window for %s closed. Refresh with Hyper+z → e", slotKey))
          end
        elseif exitCode ~= 0 then
          hs.alert.show(string.format("Could not focus window assigned to %s", slotKey))
        end
      end)
    end)
  end

  refreshSlots(false)
  bind(hyper, "x", "yabai -m window --toggle float")
end

return M
