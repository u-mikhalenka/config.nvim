local cfg = require("personal.utils.config")

cfg.pack_add({
  src = "https://github.com/folke/lazydev.nvim",
  setup = function()
    require("lazydev").setup({
      library = {
        "snacks.nvim",
      },
    })
  end,
})

cfg.pack_add({
  src = "https://github.com/saghen/blink.lib",
})

local function rebuild_blink()
  local build = require("blink.cmp").build({ force = true })
  build:on_resolve(vim.schedule_wrap(function()
    vim.notify("blink.cmp build finished. Restart Neovim to load the new matcher.")
  end))
end

vim.api.nvim_create_user_command("BlinkCmpRebuild", rebuild_blink, {
  desc = "Rebuild the blink.cmp Rust fuzzy matcher",
})

cfg.pack_add({
  src = "https://github.com/Saghen/blink.cmp",
  on_pack_changed = function(ev)
    if ev.data.kind == "install" or ev.data.kind == "update" then
      -- Wait for vim.pack.add to put both blink.lib and blink.cmp on the runtime path.
      vim.schedule(rebuild_blink)
    end
  end,
  setup = function()
    local cmp = require("blink.cmp")
    local implementation = "lua"
    if cmp.library_available() then
      local ok, err = pcall(require, "blink.cmp.fuzzy.rust")
      if ok then
        implementation = "rust"
      else
        local msg = "blink.cmp is using Lua. Run :BlinkCmpRebuild to retry Rust."
        vim.notify(msg .. "\n" .. tostring(err), vim.log.levels.WARN)
      end
    end
    cmp.setup({
      snippets = { preset = "luasnip" },
      sources = { default = { "lsp", "path", "snippets", "buffer" } },
      fuzzy = { implementation = implementation },
      cmdline = {
        enabled = true,
        keymap = { preset = "inherit" },
        completion = {
          menu = {
            auto_show = function(ctx)
              return vim.fn.getcmdtype() == ":"
              -- enable for inputs as well, with:
              -- or vim.fn.getcmdtype() == '@'
            end,
          },
        },
      },
      completion = {
        accept = { auto_brackets = { enabled = false } },
        ghost_text = { enabled = false },
        trigger = {
          show_on_keyword = true,
        },
        menu = {
          auto_show = true,
          draw = {
            columns = {
              { "label", "label_description", gap = 1 },
              { "kind_icon", "kind", gap = 1 },
            },
            treesitter = { "lsp" },
          },
        },
      },
    })
  end,
})

cfg.pack_add({
  src = "https://github.com/mason-org/mason.nvim",
  setup = function()
    require("shared.mason").setup()
  end,
})

cfg.pack_add({
  src = "https://github.com/neovim/nvim-lspconfig",
  setup = function()
    local typescript_settings = {
      inlayHints = {
        enumMemberValues = { enabled = true },
        functionLikeReturnTypes = { enabled = true },
        parameterNames = { enabled = "literals" },
        parameterTypes = { enabled = true },
        propertyDeclarationTypes = { enabled = true },
        variableTypes = { enabled = false },
      },
      preferences = {
        importModuleSpecifier = "non-relative",
      },
      suggest = {
        completeFunctionCalls = true,
      },
      updateImportsOnFileMove = {
        enabled = "always",
      },
    }

    vim.lsp.config("*", {
      capabilities = require("blink.cmp").get_lsp_capabilities(),
    })

    vim.lsp.config("vtsls", {
      settings = {
        complete_function_calls = true,
        javascript = vim.deepcopy(typescript_settings),
        typescript = typescript_settings,
        vtsls = {
          autoUseWorkspaceTsdk = true,
          enableMoveToFileCodeAction = true,
          experimental = {
            completion = {
              enableServerSideFuzzyMatch = true,
            },
            maxInlayHintLength = 30,
          },
          tsserver = {
            globalPlugins = {
              {
                name = "@angular/language-server",
                location = vim.fn.stdpath("data")
                  .. "/mason/packages/angular-language-server/node_modules/@angular/language-server",
                enableForWorkspaceTypeScriptVersions = false,
              },
            },
          },
        },
      },
      on_attach = function(client)
        client.commands["_typescript.didOrganizeImports"] = function() end
      end,
    })

    vim.lsp.config("angularls", {
      on_attach = function(client)
        -- HACK: Angular LS can trigger a duplicate rename popup.
        client.server_capabilities.renameProvider = false
      end,
    })

    vim.lsp.enable("cssls")
    vim.lsp.enable("lua_ls")
    vim.lsp.enable("vtsls")
    vim.lsp.enable("angularls")
    vim.lsp.config("cspell_ls", {
      filetypes = {
        "typescript",
        "javascript",
        "typescriptreact",
        "javascriptreact",
        "html",
        "css",
        "scss",
        "lua",
        "markdown",
      },
    })
    -- vim.lsp.enable("cspell_ls")
  end,
})

cfg.pack_add({
  src = "https://github.com/codethread/qmk.nvim",
  setup = function()
    require("qmk").setup({
      name = "LAYOUT_bfo9000", -- identify your layout name
      comment_preview = {
        keymap_overrides = {
          HERE_BE_A_LONG_KEY = "Magic", -- replace any long key codes
        },
      },
      layout = { -- create a visual representation of your final layout
        "x x x x x x x x x _ x x x x x x x x x",
        "x x x x x x x x x _ x x x x x x x x x",
        "x x x x x x x x x _ x x x x x x x x x",
        "x x x x x x x x x _ x x x x x x x x x",
        "x x x x x x x x x _ x x x x x x x x x",
        "x x x x x x x x x _ x x x x x x x x x",
      },
    })
  end,
})
