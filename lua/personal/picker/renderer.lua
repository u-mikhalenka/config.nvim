local api = vim.api
local matcher = require("personal.picker.matcher")
local Renderer = {}
Renderer.__index = Renderer
local ns = api.nvim_create_namespace("personal.picker")

local function buffer()
  local buf = api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].filetype = "personal_picker"
  vim.b[buf].completion = false
  return buf
end

function Renderer.open(text)
  local input, list = buffer(), buffer()
  api.nvim_buf_set_lines(input, 0, -1, false, { text })
  local width = math.min(100, math.floor(vim.o.columns * 0.78))
  local height = math.min(16, math.max(1, vim.o.lines - 7))
  local row = math.max(0, math.floor((vim.o.lines - height - 6) / 3))
  local left = math.floor((vim.o.columns - width - 2) / 2)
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

function Renderer:close()
  for _, win in ipairs({ self.results_win, self.prompt }) do
    if api.nvim_win_is_valid(win) then
      api.nvim_win_close(win, true)
    end
  end
end

function Renderer:read_query()
  local lines = api.nvim_buf_get_lines(self.input, 0, -1, false)
  local text = table.concat(lines, " ")
  if #lines > 1 then
    api.nvim_buf_set_lines(self.input, 0, -1, false, { text })
  end
  return text
end

function Renderer:show_error()
  api.nvim_buf_set_lines(self.list, 0, -1, false, { "  Search failed. Press F5 to retry." })
end

function Renderer:format_row(item, debug_scores)
  local file = item.file
  local prefix = debug_scores and ("[%s%s/%d] "):format(item.rank, item.local_file and "+" or "", item.cost) or ""
  local label = "  " .. prefix .. vim.fn.strtrans(file.name)
  local path = vim.fn.strtrans(file.dir)
  local room = self.width - vim.fn.strdisplaywidth(label) - 3
  if room < 2 then
    path = ""
  elseif vim.fn.strdisplaywidth(path) > room then
    path = "…" .. vim.fn.strcharpart(path, math.max(0, vim.fn.strchars(path) - room + 1))
  end
  return label .. "  " .. path, #label, 2 + #prefix
end

function Renderer:highlight(row, offset, pos, length)
  if not pos then
    return
  end
  local start = offset + pos - 1
  api.nvim_buf_set_extmark(self.list, ns, row, start, { end_col = start + length, hl_group = "IncSearch" })
end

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

function Renderer:render(session)
  local state, size = session.state, session:count()
  local last = math.min(size, state.top + self.height - 1)
  local lines, cols, offsets = {}, {}, {}
  for i = state.top, last do
    local row = i - state.top + 1
    lines[row], cols[row], offsets[row] = self:format_row(state.results[i], session.debug_scores)
  end
  if size == 0 then
    lines[1] = state.files and "  No matches" or "  Searching…"
  end
  api.nvim_buf_clear_namespace(self.list, ns, 0, -1)
  api.nvim_buf_set_lines(self.list, 0, -1, false, lines)
  for i = state.top, last do
    local row = i - state.top
    self:highlight_terms(row, offsets[row + 1], state.results[i].file, state.query)
    if i == state.index then
      api.nvim_buf_set_extmark(self.list, ns, row, 0, { line_hl_group = "Visual" })
    else
      api.nvim_buf_set_extmark(self.list, ns, row, cols[row + 1], { end_col = #lines[row + 1], hl_group = "Comment" })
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
