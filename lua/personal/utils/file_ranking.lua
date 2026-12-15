-- Snacks still decides which files match. Rank plain queries by where they match.
local function rank(file, query, ignorecase)
  local name = file:match("[^/]+$") or file
  local text = ignorecase and name:lower() or name
  if text == query or text:match("^(.+)%.[^.]+$") == query then
    return 1
  end

  local start = text:find(query, 1, true)
  if start == 1 then
    return 2
  end
  if start then
    while start do
      local prev, curr = name:sub(start - 1, start - 1), name:sub(start, start)
      if not prev:match("%w") or (prev:match("%l") and curr:match("%u")) then
        return 3
      end
      start = text:find(query, start + 1, true)
    end
    return 4
  end

  local pos = 0
  for i = 1, #query do
    pos = text:find(query:sub(i, i), pos + 1, true)
    if not pos then
      local path = ignorecase and file:lower() or file
      return path:find(query, 1, true) and 6 or 7
    end
  end
  return 5
end

return function(opts)
  local current = vim.api.nvim_buf_get_name(0)
  local dir = current ~= "" and vim.fs.dirname(current)
  opts.sort = { fields = { "name_rank", "match_score:desc", "nearby:desc", "score:desc", "#text", "idx" } }
  opts.matcher.on_match = function(matcher, item)
    item.name_rank, item.match_score, item.nearby = nil, nil, nil
    local query = matcher.pattern
    -- Leave empty searches, paths and Snacks operators to the native sorter.
    if not item.file or not matcher.one or query == "" or query:find("[^%w_.%-]") then
      return
    end

    item.name_rank = rank(item.file, query, matcher.one.ignorecase)
    -- Smart adds history and cwd bonuses to score. Use those only to break ties.
    item.match_score = matcher.frecency and matcher:match(item) or item.score
    if dir then
      item.nearby = vim.fs.dirname(Snacks.picker.util.path(item)) == dir
    end
  end
end
