local api = vim.api
local finder = require("personal.picker.finder")
local matcher = require("personal.picker.matcher")
local Renderer = require("personal.picker.renderer")
local keymaps = require("personal.picker.keymaps")

local Session = {}
Session.__index = Session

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

function Session:setup_autocmds()
  api.nvim_create_autocmd({ "TextChanged", "TextChangedI", "TextChangedP" }, {
    buffer = self.view.input,
    callback = function()
      self:sync_query()
    end,
  })
  api.nvim_create_autocmd("WinLeave", {
    buffer = self.view.input,
    once = true,
    callback = vim.schedule_wrap(function()
      self:close()
    end),
  })
end

function Session:count()
  local total = #self.state.results
  return self.state.expanded and total or math.min(self.limit, total)
end

function Session:render()
  local state, size, height = self.state, self:count(), self.view.height
  state.index = math.max(1, math.min(state.index, size))
  local last_top = math.max(1, size - height + 1)
  state.top = math.max(state.index - height + 1, math.min(state.top, state.index, last_top))
  self.view:render(self)
end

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

function Session:move(delta)
  self.state.index = self.state.index + delta
  self:render()
end

function Session:toggle_limit()
  self.state.expanded = not self.state.expanded
  self:render()
end

function Session:toggle_debug()
  self.debug_scores = not self.debug_scores
  self:render()
end

--- @async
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

function Session:refresh()
  if self.task and not self.task:completed() then
    return
  end
  self.task = vim.async.run(Session.scan, self)
  self.task:on_complete(vim.schedule_wrap(function(err)
    if err and not self.closed then
      self.view:show_error()
      vim.notify(tostring(err), vim.log.levels.ERROR)
    end
  end))
end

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
