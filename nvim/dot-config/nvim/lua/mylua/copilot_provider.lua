local M = {
  server_env = {},
}

local providers = {
  personal = true,
  work = true,
}

local function notify(msg, level)
  vim.notify("[Copilot] " .. msg, level or vim.log.levels.INFO)
end

local function profile_config_path(provider)
  local config = vim.env.XDG_CONFIG_HOME
  if not config or config == "" then
    config = vim.fn.expand("~/.config")
  end
  return vim.fs.joinpath(config, "github-copilot", "profiles", provider)
end

function M.switch(provider)
  if not providers[provider] then
    notify("Unknown provider '" .. tostring(provider) .. "'. Use: personal, work", vim.log.levels.ERROR)
    return
  end

  if vim.env.GITHUB_COPILOT_TOKEN or vim.env.GH_COPILOT_TOKEN then
    notify("Unset GITHUB_COPILOT_TOKEN and GH_COPILOT_TOKEN before selecting a profile", vim.log.levels.ERROR)
    return
  end

  local config = profile_config_path(provider)
  vim.fn.mkdir(config, "p", 448) -- 0700: Copilot stores credentials here
  if vim.fn.isdirectory(config) == 0 then
    notify("Could not create the '" .. provider .. "' profile directory: " .. config, vim.log.levels.ERROR)
    return
  end

  local client = vim.lsp.get_clients({ name = "copilot" })[1]
  vim.cmd.Copilot("disable")
  if client then
    -- Give the server time to close its database before Copilot starts a new client.
    vim.wait(1000, function()
      return vim.lsp.get_client_by_id(client.id) == nil
    end, 20)
  end
  M.server_env.XDG_CONFIG_HOME = config
  vim.g.copilot_enabled = 1
  vim.cmd.Copilot("enable")
  notify("Selected '" .. provider .. "'. Run :Copilot auth signin if this profile needs a sign-in.")
end

function M.setup_command()
  vim.api.nvim_create_user_command("CopilotProvider", function(opts)
    local provider, action = unpack(opts.fargs)
    if #opts.fargs == 1 then
      M.switch(provider)
    elseif #opts.fargs == 2 and providers[provider] and action == "save" then
      notify("Copilot saves credentials automatically. Run :CopilotProvider " .. provider .. " then :Copilot auth signin.")
    else
      notify("Usage: CopilotProvider <personal|work>", vim.log.levels.ERROR)
    end
  end, {
    nargs = "+",
    complete = function(arglead, line, cursorpos)
      if line:sub(1, cursorpos):match("CopilotProvider%s+%S+%s") then
        return {}
      end
      return vim.tbl_filter(function(provider)
        return vim.startswith(provider, arglead)
      end, { "personal", "work" })
    end,
  })
end

return M
