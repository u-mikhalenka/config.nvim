-- nvim --headless -u NONE -i NONE -l tests/picker_session.lua
vim.opt.rtp:prepend(vim.fn.getcwd())
local Session = require("personal.picker.session")
local root = vim.fn.getcwd()
local function open(state)
  local session = Session.new(root, {}, state)
  session:open()
  return session
end

-- Close before the event loop can deliver ripgrep's exit callback.
local first = open()
local task = first.task
assert(not task:completed())
first:close()
local ok, err = task:pwait(3000)
assert(not ok and task:completed(), tostring(err))
assert(first.state.files == nil)
assert(not vim.api.nvim_win_is_valid(first.view.results_win))

local picker = open(first.state)
-- Type while discovery is still pending.
vim.api.nvim_buf_set_lines(picker.view.input, 0, -1, false, { "picker" })
picker:sync_query()
picker.task:wait(3000)
assert(#picker.state.results >= 2)
picker:move(1)
local selected = picker.state.results[2].file.path
picker:refresh()
picker.task:wait(3000)
assert(picker.state.results[picker.state.index].file.path == selected)
picker:close()

local resumed = open(picker.state)
assert(not resumed.task)
assert(resumed.view:read_query() == "picker")
assert(resumed.state.index == 2)
assert(resumed.state.results[2].file.path == selected)
resumed:close()
print("Picker session tests passed")
