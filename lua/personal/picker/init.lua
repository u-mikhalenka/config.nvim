local finder = require("personal.picker.finder")
local Session = require("personal.picker.session")
local M = {}

-- Only the ranked snapshot lives across picker windows, never buffers or tasks.
local snapshots = {}

function M.open()
  local root, roots = finder.context()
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
