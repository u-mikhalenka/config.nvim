local api = vim.api
local matcher = require("personal.picker.matcher")

---@class personal.picker.Renderer
---@field input integer
---@field list integer
---@field prompt integer
---@field results_win integer
---@field width integer
---@field height integer
local Renderer = {}
Renderer.__index = Renderer
local ns = api.nvim_create_namespace("personal.picker")

---@class personal.picker.Row
---@field text string
---@field name_start integer Zero-based byte offset.
---@field name_end integer Exclusive byte offset.
---@field icon_end? integer Exclusive byte offset.
---@field icon_hl? string

---@return integer buf
local function buffer()
  local buf = api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].filetype = "personal_picker"
  vim.b[buf].completion = false
  return buf
end

---@param text string Initial query text.
---@return personal.picker.Renderer
function Renderer.open(text)
  local input, list = buffer(), buffer()
  api.nvim_buf_set_lines(input, 0, -1, false, { text })
  local width = math.min(100, math.floor(vim.o.columns * 0.78))
  local height = math.min(16, math.max(1, vim.o.lines - 7))
  local row = math.max(0, math.floor((vim.o.lines - height - 6) / 3))
  local left = math.floor((vim.o.columns - width - 2) / 2)
  ---@param buf integer
  ---@param offset integer
  ---@param h integer
  ---@param focus boolean
  ---@return integer win
  local function window(buf, offset, h, focus)
    local win = api.nvim_open_win(buf, focus, {
      relative = "editor",
      row = row + offset,
      col = left,
      width = width,
      height = h,
      style = "minimal",
      border = "rounded",
      focusable = focus,
      title = focus and " Find file " or nil,
    })
    vim.wo[win].wrap = false
    vim.wo[win].winfixbuf = true
    return win
  end
  local results_win = window(list, 3, height, false)
  local prompt = window(input, 0, 1, true)
  api.nvim_win_set_cursor(prompt, { 1, 0 })
  return setmetatable(
    { input = input, list = list, prompt = prompt, results_win = results_win, width = width, height = height },
    Renderer
  )
end

--- Close both picker windows if they still exist.
function Renderer:close()
  for _, win in ipairs({ self.results_win, self.prompt }) do
    if api.nvim_win_is_valid(win) then
      api.nvim_win_close(win, true)
    end
  end
end

---@return string text Query text with pasted lines joined by spaces.
function Renderer:read_query()
  local lines = api.nvim_buf_get_lines(self.input, 0, -1, false)
  local text = table.concat(lines, " ")
  if #lines > 1 then
    api.nvim_buf_set_lines(self.input, 0, -1, false, { text })
  end
  return text
end

--- Replace the results with the scan error message.
function Renderer:show_error()
  api.nvim_buf_clear_namespace(self.list, ns, 0, -1)
  api.nvim_buf_set_lines(self.list, 0, -1, false, { "  Search failed. Press F5 to retry." })
end

---@param item personal.picker.Match
---@param debug_scores boolean?
---@param get_icon personal.picker.IconProvider?
---@return personal.picker.Row
function Renderer:format_row(item, debug_scores, get_icon)
  local file = item.file
  local icon, icon_hl
  local prefix = "  "
  if get_icon then
    icon, icon_hl = get_icon(item)
  end
  if icon then
    prefix = prefix .. icon .. " "
  end
  if debug_scores then
    prefix = prefix .. ("[%s%s/%d] "):format(item.rank, item.local_file and "+" or "", item.cost)
  end
  local label = prefix .. vim.fn.strtrans(file.name)
  local path = vim.fn.strtrans(file.dir)
  local room = self.width - vim.fn.strdisplaywidth(label) - 3
  if room < 2 then
    path = ""
  elseif vim.fn.strdisplaywidth(path) > room then
    path = "…" .. vim.fn.strcharpart(path, math.max(0, vim.fn.strchars(path) - room + 1))
  end
  return {
    text = label .. "  " .. path,
    name_start = #prefix,
    name_end = #label,
    icon_end = icon and 2 + #icon,
    icon_hl = icon_hl,
  }
end

---@param row integer Zero-based buffer row.
---@param offset integer Zero-based byte offset of the filename.
---@param pos integer? One-based byte position within the filename.
---@param length integer Match length in bytes.
function Renderer:highlight(row, offset, pos, length)
  if not pos then
    return
  end
  local start = offset + pos - 1
  api.nvim_buf_set_extmark(self.list, ns, row, start, { end_col = start + length, hl_group = "IncSearch" })
end

---@param row integer Zero-based buffer row.
---@param offset integer Zero-based byte offset of the filename.
---@param file personal.picker.File
---@param query personal.picker.Query
function Renderer:highlight_terms(row, offset, file, query)
  local text = vim.fn.strtrans(query.sensitive and file.name or file.lower)
  for _, part in ipairs(query.terms) do
    local term = part.term
    local pos = text:find(term, 1, true)
    if pos and #term > 0 then
      self:highlight(row, offset, pos, #term)
    else
      local stem, ext = matcher.extension_parts(file, term, query.sensitive)
      if stem then
        local start = text:sub(1, -#ext - 2):find(stem, 1, true)
        self:highlight(row, offset, start, #stem)
        self:highlight(row, offset, #text - #ext + 1, #ext)
      end
    end
  end
end

---@param session personal.picker.Session
function Renderer:render(session)
  local state, size = session.state, session:count()
  local last = math.min(size, state.top + self.height - 1)
  local lines, rows = {}, {}
  for i = state.top, last do
    local row = i - state.top + 1
    rows[row] = self:format_row(state.results[i], session.debug_scores, session.get_icon)
    lines[row] = rows[row].text
  end
  if size == 0 then
    lines[1] = state.files and "  No matches" or "  Searching…"
  end
  api.nvim_buf_clear_namespace(self.list, ns, 0, -1)
  api.nvim_buf_set_lines(self.list, 0, -1, false, lines)
  for i = state.top, last do
    local row = i - state.top
    local entry = rows[row + 1]
    if entry.icon_hl then
      api.nvim_buf_set_extmark(self.list, ns, row, 2, { end_col = entry.icon_end, hl_group = entry.icon_hl })
    end
    self:highlight_terms(row, entry.name_start, state.results[i].file, state.query)
    if i == state.index then
      api.nvim_buf_set_extmark(self.list, ns, row, 0, { line_hl_group = "Visual" })
    else
      api.nvim_buf_set_extmark(self.list, ns, row, entry.name_end, { end_col = #entry.text, hl_group = "Comment" })
    end
  end
  local title = (" %s  %d / %d "):format(vim.fs.basename(session.root), size > 0 and state.index or 0, #state.results)
  local footer = " F5: refresh "
  if #state.results > session.limit then
    footer = state.expanded and (" Ctrl-Space: first %d "):format(session.limit) or " Ctrl-Space: show all "
  end
  api.nvim_win_set_config(self.results_win, { title = title, footer = footer })
end

return Renderer
