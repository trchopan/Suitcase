local M = {}

function M.isStandardWindow(window)
  return window.subrole == "AXStandardWindow" and window.level == 0
    and window["has-ax-reference"] and not window["is-minimized"] and not window["is-hidden"]
end

function M.decode(output)
  local ok, data = pcall(hs.json.decode, output)
  if ok and type(data) == "table" then
    return data
  end
end

return M
