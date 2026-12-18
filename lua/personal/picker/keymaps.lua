local M = {}

---@generic T
---@param session personal.picker.Session
---@param keys string[]
---@param action fun(session: personal.picker.Session, arg: T)
---@param arg T
---@param modes? string|string[]
---@overload fun(session: personal.picker.Session, keys: string[], action: fun(session: personal.picker.Session), arg?: nil, modes?: string|string[])
local function bind(session, keys, action, arg, modes)
  --- Synchronize the query before running the mapped action.
  local function invoke()
    session:sync_query()
    action(session, arg)
  end
  for _, key in ipairs(keys) do
    vim.keymap.set(modes or { "i", "n" }, key, invoke, { buffer = session.view.input, nowait = true, silent = true })
  end
end

---@param session personal.picker.Session
function M.setup(session)
  local page = session.view.height
  local half_page = math.max(1, math.floor(page / 2))
  bind(session, { "j" }, session.move, 1, "n")
  bind(session, { "k" }, session.move, -1, "n")
  bind(session, { "<C-d>" }, session.move, half_page, "n")
  bind(session, { "<C-u>" }, session.move, -half_page, "n")
  bind(session, { "<Down>", "<C-n>" }, session.move, 1)
  bind(session, { "<Up>", "<C-p>" }, session.move, -1)
  bind(session, { "<PageDown>" }, session.move, page)
  bind(session, { "<PageUp>" }, session.move, -page)
  bind(session, { "<C-Space>" }, session.toggle_limit)
  bind(session, { "<F2>" }, session.toggle_debug)
  bind(session, { "<F5>" }, session.refresh)
  bind(session, { "<Esc>", "q" }, session.close, nil, "n")
  bind(session, { "<C-c>" }, session.close)
  bind(session, { "<CR>" }, session.select, "edit")
  bind(session, { "<C-v>" }, session.select, "vsplit")
  bind(session, { "<C-s>" }, session.select, "split")
  bind(session, { "<C-t>" }, session.select, "tabedit")
end

return M
