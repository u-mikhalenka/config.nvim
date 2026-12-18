local finder = require("personal.picker.finder")
local Session = require("personal.picker.session")
local M = {}

-- Only the ranked snapshot lives across picker windows, never buffers or tasks.
---@type table<string, personal.picker.Snapshot?>
local snapshots = {}

--- Open the file picker for the current project.
function M.open()
  local root, roots = finder.context()
  ---@param item personal.picker.Match
  ---@return string? icon
  ---@return string? highlight
  ---@return boolean? is_default
  local function get_icon(item)
    if _G.MiniIcons then
      return _G.MiniIcons.get("file", vim.fs.joinpath(root, item.file.path))
    end
  end
  local session = Session.new(root, roots, snapshots[root], get_icon)
  snapshots[root] = session.state
  session:open()
end

return M
