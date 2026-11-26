local M = {}

function M.setup(config)
  local settings = config.modelShortcuts
  local running = false
  local generation = 0
  M.hotkeys = {}

  local function isGhostty()
    local app = hs.application.frontmostApplication()
    return app and app:name() == "Ghostty"
  end

  local function cancel()
    generation = generation + 1
    running = false
    if M.timer then M.timer:stop() end
    M.timer = nil
    local task = M.task
    M.task = nil
    if task then task:terminate() end
  end

  local function later(delay, callback)
    M.timer = hs.timer.doAfter(delay, callback)
  end

  local function switchModel(binding)
    if running or not isGhostty() then return end
    local window = hs.window.focusedWindow()
    if not window then return end
    local windowID = window:id()
    local startedAt = hs.timer.secondsSinceEpoch()
    running = true
    local sequence = generation
    local paneID, agent, steps

    local function hasFocus()
      local focused = hs.window.focusedWindow()
      return running and generation == sequence
        and isGhostty() and focused and focused:id() == windowID
    end

    local function queryPane(callback)
      if not hasFocus() then return cancel() end
      local task = hs.task.new(settings.herdr, function(exitCode, output)
        if generation ~= sequence then return end
        M.task = nil
        if M.timer then M.timer:stop() end
        M.timer = nil
        if exitCode ~= 0 or not hasFocus() then return cancel() end
        local ok, response = pcall(hs.json.decode, output)
        local pane = ok and type(response) == "table" and response.result and response.result.pane
        if type(pane) ~= "table" or not pane.focused or not pane.pane_id then return cancel() end
        callback(pane)
      end, {"pane", "current"})
      M.task = task
      if not task or not task:start() then return cancel() end
      later(settings.queryTimeout, cancel)
    end

    local function key(modifiers, name, delay)
      steps[#steps + 1] = {
        run = function() hs.eventtap.keyStroke(modifiers, name) end,
        delay = delay or settings.keyDelay,
      }
    end
    local function text(value, delay)
      steps[#steps + 1] = {
        run = function() hs.eventtap.keyStrokes(value) end,
        delay = delay or settings.keyDelay,
      }
    end

    local function buildSteps()
      steps = {}
      if agent == "opencode" then
        key({"ctrl"}, "x")
        key({}, "m", settings.pickerDelay)
      else
        text("/model")
        key({}, "return", settings.pickerDelay)
      end
      text(binding.models[agent], settings.searchDelay)
      if agent == "opencode" then
        key({}, "return", settings.pickerDelay)
      end
      key({}, "return")
    end

    local function runStep(index)
      if not hasFocus() then return cancel() end
      if steps and not steps[index] then return cancel() end
      queryPane(function(pane)
        if not paneID then
          if not binding.models[pane.agent] then return cancel() end
          paneID, agent = pane.pane_id, pane.agent
          buildSteps()
        elseif pane.pane_id ~= paneID or pane.agent ~= agent then
          return cancel()
        end
        local step = steps[index]
        step.run()
        later(step.delay, function() runStep(index + 1) end)
      end)
    end

    local function waitForRelease()
      if not hasFocus() then return cancel() end
      local modifiers = hs.eventtap.checkKeyboardModifiers()
      if modifiers.cmd or modifiers.alt or modifiers.ctrl or modifiers.shift or modifiers.fn then
        if hs.timer.secondsSinceEpoch() - startedAt >= 2 then return cancel() end
        later(0.02, waitForRelease)
        return
      end
      later(settings.keyDelay, function() runStep(1) end)
    end
    waitForRelease()
  end

  for _, binding in ipairs(settings.bindings) do
    local model = binding
    local hotkey = hs.hotkey.new(config.modifiers.hyper, model.key, function()
      switchModel(model)
    end)
    M.hotkeys[#M.hotkeys + 1] = hotkey
  end

  local function updateHotkeys(enabled)
    if not enabled then cancel() end
    for _, hotkey in ipairs(M.hotkeys) do
      if enabled then hotkey:enable() else hotkey:disable() end
    end
  end

  M.watcher = hs.application.watcher.new(function(name, event)
    if event == hs.application.watcher.activated then
      updateHotkeys(name == "Ghostty")
    elseif event == hs.application.watcher.deactivated and name == "Ghostty" then
      updateHotkeys(false)
    end
  end)
  M.watcher:start()
  M.focusWatcher = hs.window.filter.new("Ghostty")
  M.focusWatcher:subscribe(hs.window.filter.windowUnfocused, cancel)
  updateHotkeys(isGhostty())
end

return M
