-- Front-end / back-end web: live server próprio, emmet, autotag e Laravel (Blade).
-- React/TS, Angular, Svelte, Tailwind, ESLint e Prettier vêm dos extras em lazyvim.json.
local has_php = vim.fn.executable("php") == 1

local function live(fn)
  return function()
    require("custom.liveserver")[fn]()
  end
end

return {
  {
    "folke/which-key.nvim",
    opts = { spec = { { "<leader>W", group = "+Web" } } },
  },

  -- Live Server (lua/custom/liveserver.lua) — carregado só ao usar
  {
    "folke/snacks.nvim",
    keys = {
      { "<leader>Ws", live("toggle"), desc = "Live Server (liga/desliga)" },
      { "<leader>Wo", live("open"), desc = "Abrir no Navegador" },
      { "<leader>Wn", function() require("custom.runner").tasks() end, desc = "Scripts npm / tarefas" },
      { "<leader>Wi", function() require("custom.runner").exec("npm install", vim.fs.root(0, "package.json")) end, desc = "npm install" },
    },
  },
  {
    "nvim-lualine/lualine.nvim",
    opts = function(_, opts)
      table.insert(opts.sections.lualine_x, 1, {
        function()
          return require("custom.liveserver").status()
        end,
        cond = function()
          return package.loaded["custom.liveserver"] ~= nil and require("custom.liveserver").port ~= nil
        end,
        color = function()
          return { fg = Snacks.util.color("String") }
        end,
      })
    end,
  },

  -- Emmet (div.card>ul>li*3 + <C-y>/completar) em HTML, CSS, JSX/TSX, Svelte, Angular, Blade, PHP
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        -- Só sobe dentro de projeto Angular (angular.json/nx.json); sem isso ele
        -- subia em qualquer .ts/.tsx e disputava CPU com o vtsls
        angularls = { workspace_required = true },
        html = {},
        cssls = {},
        emmet_language_server = {
          filetypes = {
            "html", "css", "scss", "sass", "less", "javascriptreact", "typescriptreact",
            "svelte", "vue", "htmlangular", "php", "blade",
          },
        },
      },
    },
  },

  -- Fecha/renomeia tags HTML/JSX automaticamente (reativado para React/Angular/Svelte)
  { "windwp/nvim-ts-autotag", ft = { "html", "javascriptreact", "typescriptreact", "svelte", "vue", "htmlangular", "php", "blade", "xml" } },

  -- Laravel: parser Blade, só com PHP instalado (filetype em custom/setup.lua).
  -- Artisan fica em <leader>rs (tarefas).
  {
    "nvim-treesitter/nvim-treesitter",
    opts = function(_, opts)
      if has_php then
        opts.ensure_installed = opts.ensure_installed or {}
        vim.list_extend(opts.ensure_installed, { "blade", "php_only" })
      end
    end,
  },
}
