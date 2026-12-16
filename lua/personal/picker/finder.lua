local matcher = require("personal.picker.matcher")
local M = {}

function M.context()
  local cwd = vim.fn.getcwd()
  local file = vim.api.nvim_buf_get_name(0)
  local root = (file ~= "" and vim.fs.root(file, ".git")) or vim.fs.root(cwd, ".git")
  local roots = {}
  for _, client in ipairs(vim.lsp.get_clients({ bufnr = 0 })) do
    local dir = client.root_dir
    if dir then
      root = root or dir
      local rel = vim.fs.relpath(root, dir)
      if rel and rel ~= "." and rel ~= "" then
        roots[#roots + 1] = rel .. "/"
      end
    end
  end
  return root or cwd, roots
end

function M.history(root)
  local history, n = {}, 0
  local function add(path)
    if path == "" then
      return
    end
    local rel = vim.fs.relpath(root, path)
    if rel and not history[rel] then
      n = n + 1
      history[rel] = n
    end
  end
  local buffers = vim.fn.getbufinfo({ buflisted = 1 })
  table.sort(buffers, function(a, b)
    if a.lastused == b.lastused then
      return a.bufnr > b.bufnr
    end
    return a.lastused > b.lastused
  end)
  for _, buf in ipairs(buffers) do
    add(buf.name)
  end
  for _, path in ipairs(vim.v.oldfiles) do
    add(path)
  end
  return history
end

--- @async
function M.scan(root)
  local cmd = { "rg", "--files", "--hidden", "--null", "-g", "!.git" }
  local result = vim.async.await(3, vim.system, cmd, { cwd = root })
  -- vim.system completes in a fast event. Resume on the main loop before UI work.
  vim.async.await(vim.schedule)
  if result.code > 1 then
    error(result.stderr, 0)
  end
  local paths = vim.split(result.stdout, "\0", { plain = true, trimempty = true })
  return matcher.index(paths)
end

return M
