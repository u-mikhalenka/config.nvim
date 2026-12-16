local hints = require("personal.key_hints")
local cfg = require("personal.utils.config")

local function setup_clue()
  if hints.use_which_key then
    return
  end

  local miniclue = require("mini.clue")
  local groups = vim.tbl_map(function(group)
    return { mode = "n", keys = group[1], desc = group.group }
  end, hints.groups)

  miniclue.setup({
    window = {
      delay = 200,
      config = {
        width = "auto",
      },
    },
    triggers = {
      -- Leader triggers
      { mode = { "n", "x" }, keys = "<Leader>" },

      -- `[` and `]` keys
      { mode = "n", keys = "[" },
      { mode = "n", keys = "]" },

      -- Built-in completion
      { mode = "i", keys = "<C-x>" },

      -- `g` key
      { mode = { "n", "x" }, keys = "g" },

      -- Marks
      { mode = { "n", "x" }, keys = "'" },
      { mode = { "n", "x" }, keys = "`" },

      -- Registers
      { mode = { "n", "x" }, keys = "\"" },
      { mode = { "i", "c" }, keys = "<C-r>" },

      -- Window commands
      { mode = "n", keys = "<C-w>" },

      -- `z` key
      { mode = { "n", "x" }, keys = "z" },
    },

    clues = {
      groups,
      miniclue.gen_clues.square_brackets(),
      miniclue.gen_clues.builtin_completion(),
      miniclue.gen_clues.g(),
      miniclue.gen_clues.marks(),
      miniclue.gen_clues.registers(),
      miniclue.gen_clues.windows({
        submode_move = true,
        submode_navigate = true,
        submode_resize = true,
      }),
      miniclue.gen_clues.z(),
    },
  })
end

cfg.pack_add({
  src = "https://github.com/nvim-mini/mini.nvim",
  setup = function()
    require("mini.ai").setup({
      mappings = {
        around_next = "aN",
        inside_next = "iN",
        around_last = "aL",
        inside_last = "iL",
      },
    })
    require("mini.align").setup({
      mappings = {
        start = "<leader>cl",
        start_with_preview = "<leader>cL",
      },
    })
    require("mini.pairs").setup()
    require("mini.icons").setup()
    require("mini.files").setup(require("shared.mini_files").get_options())
    require("mini.pick").setup()
    require("mini.extra").setup()
    if false then
      require("mini.tabline").setup(require("shared.mini_tabline").get_options())
    end

    if false then
      local sl = require("shared.mini_statusline")
      require("mini.statusline").setup(sl.get_options())
      sl.init()
    end

    setup_clue()
  end,
  keys = {
    {
      "<leader>e",
      function()
        local path = vim.api.nvim_buf_get_name(0)

        if path == "" then
          path = vim.uv.cwd() or ""
        end

        require("mini.files").open(path)
      end,
      desc = "Open files",
    },
  },
})
