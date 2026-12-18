local api = vim.api
local finder = require("personal.picker.finder")
local matcher = require("personal.picker.matcher")
local Renderer = require("personal.picker.renderer")
local keymaps = require("personal.picker.keymaps")

---@class personal.picker.Snapshot
---@field query personal.picker.Query
---@field index integer
---@field top integer
---@field expanded boolean
---@field results personal.picker.Match[]
---@field files? personal.picker.File[]

---@alias personal.picker.IconProvider fun(item: personal.picker.Match): string?, string?

---@class personal.picker.Session
---@field root string
---@field roots string[]
---@field origin integer
---@field limit integer
---@field get_icon? personal.picker.IconProvider
---@field state personal.picker.Snapshot
---@field view? personal.picker.Renderer Set by open().
---@field history? table<string, integer>
---@field debug_scores? boolean
---@field closed? boolean
---@field task? vim.async.Task<nil>
local Session = {}
Session.__index = Session

---@param root string
---@param roots string[]
---@param state personal.picker.Snapshot? Existing snapshot for this root.
---@param get_icon? personal.picker.IconProvider
---@return personal.picker.Session
function Session.new(root, roots, state, get_icon)
  return setmetatable({
    root = root,
    roots = roots,
    origin = api.nvim_get_current_win(),
    limit = 100,
    get_icon = get_icon,
    state = state or { query = matcher.parse(""), index = 1, top = 1, expanded = false, results = {} },
  }, Session)
end

--- Open the view and initialize this session's input and results.
function Session:open()
  self.view = Renderer.open(self.state.query.text)
  keymaps.setup(self)
  self:setup_autocmds()
  self:render()
  if not self.state.files then
    self:refresh()
  end
  vim.cmd.startinsert({ bang = true })
end

--- Keep the query in sync and close the picker when focus leaves the input.
function Session:setup_autocmds()
  api.nvim_create_autocmd({ "TextChanged", "TextChangedI", "TextChangedP" }, {
    buffer = self.view.input,
    ---@type fun()
    callback = function()
      self:sync_query()
    end,
  })
  api.nvim_create_autocmd("WinLeave", {
    buffer = self.view.input,
    once = true,
    callback = vim.schedule_wrap(
      --- Close outside the WinLeave event callback.
      function()
        self:close()
      end
    ),
  })
end

---@return integer count Number of results available for selection.
function Session:count()
  local total = #self.state.results
  return self.state.expanded and total or math.min(self.limit, total)
end

--- Clamp the selection and scroll position before redrawing.
function Session:render()
  local state, size, height = self.state, self:count(), self.view.height
  state.index = math.max(1, math.min(state.index, size))
  local last_top = math.max(1, size - height + 1)
  state.top = math.max(state.index - height + 1, math.min(state.top, state.index, last_top))
  self.view:render(self)
end

--- Read the input and rerank the results if the query changed.
function Session:sync_query()
  if self.closed then
    return
  end
  local text = self.view:read_query()
  if text == self.state.query.text then
    return
  end
  self.state.query = matcher.parse(text)
  self.state.index, self.state.expanded = 1, false
  self:search()
  self:render()
end

--- Rank the indexed files for the current query.
function Session:search()
  local state = self.state
  if not state.files then
    return
  end
  if #state.query.terms == 0 and not self.history then
    self.history = finder.history(self.root)
  end
  state.results = matcher.search(state.files, state.query, self.roots, self.history)
end

---@param delta integer Signed number of results to move.
function Session:move(delta)
  self.state.index = self.state.index + delta
  self:render()
end

--- Toggle between limited and full results.
function Session:toggle_limit()
  self.state.expanded = not self.state.expanded
  self:render()
end

--- Toggle match score display.
function Session:toggle_debug()
  self.debug_scores = not self.debug_scores
  self:render()
end

--- Reindex the files and restore the selection when possible.
---@async
function Session:scan()
  local files = finder.scan(self.root)
  if self.closed then
    return
  end
  local state = self.state
  local selected = state.results[state.index]
  state.files = files
  self:search()
  if selected then
    for i = 1, self:count() do
      if state.results[i].file.path == selected.file.path then
        state.index = i
        break
      end
    end
  end
  self:render()
end

--- Start a scan unless one is already running.
function Session:refresh()
  if self.task and not self.task:completed() then
    return
  end
  -- LuaLS cannot infer vim.async.run's argument pack from the method receiver.
  ---@diagnostic disable-next-line: param-type-mismatch
  self.task = vim.async.run(Session.scan, self)
  self.task:on_complete(vim.schedule_wrap(
    ---@param err? any Error raised by the scan, if any.
    function(err)
      if err and not self.closed then
        self.view:show_error()
        vim.notify(tostring(err), vim.log.levels.ERROR)
      end
    end
  ))
end

--- Cancel pending work and close the view.
function Session:close()
  if self.closed then
    return
  end
  self.closed = true
  if self.task and not self.task:completed() then
    self.task:close()
  end
  vim.cmd.stopinsert()
  self.view:close()
end

---@param cmd string Ex command used to open the selected file.
function Session:select(cmd)
  local selected = self.state.results[self.state.index]
  if not selected then
    return
  end
  local path = vim.fs.joinpath(self.root, selected.file.path)
  if vim.fn.filereadable(path) == 0 then
    vim.notify("File disappeared. Press F5 to refresh.", vim.log.levels.WARN)
    return
  end
  self:close()
  api.nvim_set_current_win(self.origin)
  api.nvim_cmd({ cmd = cmd, args = { path }, magic = { file = false } }, {})
end

return Session
