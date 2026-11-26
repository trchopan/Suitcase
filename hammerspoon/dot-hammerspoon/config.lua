local home = os.getenv("HOME")

return {
  home = home,
  fish = "/opt/homebrew/bin/fish",
  tmux = "/opt/homebrew/bin/tmux",
  yabai = "/opt/homebrew/bin/yabai",
  nvim = "/opt/homebrew/bin/nvim",
  nvr = "/opt/homebrew/bin/nvr",
  spoonsDir = home .. "/.hammerspoon/Spoons",
  clipboardDir = home .. "/.local/share/hammerspoon/clipboard",
  editSession = "hs-edit",
  ghosttyTitle = "hs_nvim_edit",
  nvimSocket = home .. "/.local/share/hammerspoon/nvim.sock",
  maxClipboardBytes = 5 * 1024 * 1024,
  maxClipboardFiles = 100,
  modelShortcuts = {
    herdr = home .. "/.local/bin/herdr",
    queryTimeout = 1,
    keyDelay = 0.08,
    pickerDelay = 0.25,
    searchDelay = 0.15,
    bindings = {
      {key = "o", models = {opencode = "gpt-6.1 sol openai", agy = "3.8"}},
      {key = "p", models = {opencode = "gpt-5.6 luna openai", agy = "4 argon"}},
    },
  },
  modifiers = {
    shiftAlt = {"shift", "alt"},
    shiftCtrl = {"shift", "ctrl"},
    hyper = {"shift", "alt", "ctrl"},
  },
}
