local hints = require("personal.key_hints")
local cfg = require("personal.utils.config")

cfg.pack_add({
  src = "https://github.com/folke/which-key.nvim",
  enabled = hints.use_which_key,
  setup = function()
    local wk = require("which-key")
    wk.setup({ preset = "helix", delay = 50 })
    wk.add(vim.deepcopy(hints.groups))
  end,
  keys = {
    {
      "<c-w><space>",
      function()
        require("which-key").show({ keys = "<c-w>", loop = true })
      end,
      desc = "Window Hydra Mode (which-key)",
    },
  },
})
