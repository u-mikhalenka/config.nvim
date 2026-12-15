local finder = require("personal.picker.finder")
local Session = require("personal.picker.session")
local M = {}

-- Only the ranked snapshot lives across picker windows, never buffers or tasks.
local snapshots = {}

function M.open()
  local root, roots = finder.context()
  local session = Session.new(root, roots, snapshots[root])
  snapshots[root] = session.state
  session:open()
end

return M
