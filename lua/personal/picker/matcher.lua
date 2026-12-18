local M = {}

---@class personal.picker.File
---@field path string Project-relative file path.
---@field dir string Project-relative parent directory, or an empty string.
---@field name string
---@field initials string
---@field extension? string
---@field lower string Lowercase basename.
---@field lower_path string Lowercase project-relative path.

---@class personal.picker.QueryTerm
---@field dir? string Directory scope, delimited by slashes.
---@field term string

---@class personal.picker.Query
---@field text string
---@field sensitive boolean
---@field terms personal.picker.QueryTerm[]

---@class personal.picker.Match
---@field file personal.picker.File
---@field rank number
---@field cost integer
---@field local_file boolean

-- Lower ranks win before LSP proximity and distance are considered.
local rank = {
  EXACT = 1,
  BASENAME = 2,
  PREFIX = 3,
  WORD = 4,
  SUBSTRING = 5,
  DIRECTORY_EXTENSION = 6,
  FUZZY_NAME = 7,
  PATH = 8,
  FUZZY_PATH = 9,
}

---@param paths string[]
---@return personal.picker.File[] files
function M.index(paths)
  local files = {}
  for _, path in ipairs(paths) do
    local dir, name = path:match("^(.*)/([^/]+)$")
    name = name or path
    -- Keep word initials separate: in SignalGraph the first g belongs to Signal.
    local initials = name:gsub("(%l)(%u)", "%1 %2"):gsub("(%w)%w*", "%1"):gsub("%W", "")
    files[#files + 1] = {
      initials = initials,
      extension = name:match("%.([%w][%w]+)$"),
      path = path,
      dir = dir or "",
      name = name,
      lower = name:lower(),
      lower_path = path:lower(),
    }
  end
  return files
end

---@param text string
---@param term string
---@return integer? gaps
local function subsequence(text, term)
  local pos, gaps = 0, 0
  for i = 1, #term do
    local next_pos = text:find(term:sub(i, i), pos + 1, true)
    if not next_pos then
      return
    end
    if pos > 0 then
      gaps = gaps + next_pos - pos - 1
    end
    pos = next_pos
  end
  return gaps
end

--- A query can omit the dot before an extension, e.g. signalmd or modelts.
--- Require two characters on both sides so short abbreviations stay fuzzy.
---@param file personal.picker.File
---@param term string
---@param sensitive boolean
---@return string? stem
---@return string? extension
function M.extension_parts(file, term, sensitive)
  local ext = file.extension
  if not ext or #term < #ext + 2 then
    return
  end
  if not sensitive then
    ext = ext:lower()
  end
  if term:sub(-#ext) == ext and term:sub(-#ext - 1, -#ext - 1) ~= "." then
    return term:sub(1, -#ext - 1), ext
  end
end

---@param file personal.picker.File
---@param term string
---@param sensitive boolean
---@param scoped string? Directory scope, if present.
---@return integer? category
---@return integer? distance
local function classify(file, term, sensitive, scoped)
  local name = sensitive and file.name or file.lower
  local start = name:find(term, 1, true)
  if start == 1 then
    if name == term then
      return rank.EXACT, 0
    end
    if name:match("^(.+)%.[^.]+$") == term then
      return rank.BASENAME, 0
    end
    return rank.PREFIX, 0
  end
  if start then
    local first = start
    while start do
      local prev = file.name:sub(start - 1, start - 1)
      if not prev:match("%w") or (prev:match("%l") and file.name:sub(start, start):match("%u")) then
        return rank.WORD, start
      end
      start = name:find(term, start + 1, true)
    end
    return rank.SUBSTRING, first
  end
  local stem, ext = M.extension_parts(file, term, sensitive)
  if stem then
    local base = name:sub(1, -#ext - 2)
    local pos = base:find(stem, 1, true)
    if pos == 1 then
      return base == stem and rank.BASENAME or rank.PREFIX, #base - #stem
    elseif pos then
      return rank.WORD, pos
    elseif not scoped then
      local dir = sensitive and file.dir or file.dir:lower()
      if dir:find(stem, 1, true) then
        return rank.DIRECTORY_EXTENSION, 0
      end
    end
  end
  if #term > 1 and #term <= #file.initials then
    local initials = sensitive and file.initials or file.initials:lower()
    local skip = subsequence(initials, term)
    if skip then
      return rank.WORD, skip
    end
  end
  local gaps = subsequence(name, term)
  if gaps then
    return rank.FUZZY_NAME, gaps
  end
  if scoped then
    return
  end
  local path = sensitive and file.path or file.lower_path
  if path:find(term, 1, true) then
    return rank.PATH, 0
  end
  local distance = subsequence(path, term)
  if distance then
    return rank.FUZZY_PATH, distance
  end
end

---@param a personal.picker.Match
---@param b personal.picker.Match
---@return boolean
local function before(a, b)
  if a.rank ~= b.rank then
    return a.rank < b.rank
  end
  if a.local_file ~= b.local_file then
    return a.local_file
  end
  if a.cost ~= b.cost then
    return a.cost < b.cost
  end
  if #a.file.name ~= #b.file.name then
    return #a.file.name < #b.file.name
  end
  if #a.file.path ~= #b.file.path then
    return #a.file.path < #b.file.path
  end
  return a.file.path < b.file.path
end

---@param text string
---@return personal.picker.Query query
function M.parse(text)
  local query = { text = text, sensitive = text:find("%u") ~= nil, terms = {} }
  for token in text:gmatch("%S+") do
    local dir, term = token:match("^(.*)/(.-)$")
    table.insert(query.terms, { dir = dir and "/" .. dir .. "/", term = term or token })
  end
  return query
end

---@param file personal.picker.File
---@param query personal.picker.Query
---@param history table<string, integer>? Required for a query with no terms.
---@return number? category
---@return integer? cost
local function score(file, query, history)
  if #query.terms == 0 then
    ---@cast history -nil
    return history[file.path] or math.huge, 0
  end
  local worst, cost = 0, 0
  for _, part in ipairs(query.terms) do
    if part.dir then
      local path = query.sensitive and file.path or file.lower_path
      if not ("/" .. path):find(part.dir, 1, true) then
        return
      end
    end
    if part.term ~= "" then
      local category, distance = classify(file, part.term, query.sensitive, part.dir)
      if not category then
        return
      end
      worst, cost = math.max(worst, category), cost + distance
    end
  end
  return worst, cost
end

--- Roots are project-relative directory prefixes with a trailing slash.
---@param path string
---@param roots string[]
---@return boolean
local function in_workspace(path, roots)
  for _, prefix in ipairs(roots) do
    if path:sub(1, #prefix) == prefix then
      return true
    end
  end
  return false
end

---@param files personal.picker.File[]
---@param query personal.picker.Query
---@param roots string[]
---@param history table<string, integer>? Required for a query with no terms.
---@return personal.picker.Match[] results
function M.search(files, query, roots, history)
  local results = {}
  for _, file in ipairs(files) do
    local category, cost = score(file, query, history)
    if category then
      results[#results + 1] = {
        file = file,
        rank = category,
        cost = cost,
        local_file = in_workspace(file.path, roots),
      }
    end
  end
  table.sort(results, before)
  return results
end

return M
