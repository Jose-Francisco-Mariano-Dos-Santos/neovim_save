-- Servidor (LSP), formatador e linter de cada linguagem, com preferência e nível de
-- instalação: a tabela fica em lua/custom/codigo/ferramentas_de_linguagem.lua (:Ferramentas).
-- Aqui ela só é entregue a cada plugin, por cima do que os extras do LazyVim pedem.
-- Modelos de .clang-format, .editorconfig, rustfmt.toml e ruff.toml: <leader>T, categoria formato/.
-- Sem `init` aqui: ele não se soma entre specs e anularia o de abertura.lua, que liga o LSP.
local function F()
  return require("custom.codigo.ferramentas_de_linguagem")
end

return {
  {
    "neovim/nvim-lspconfig",
    opts = function(_, opts)
      opts.servers = opts.servers or {}
      F().servers(opts.servers)
    end,
  },
  {
    "stevearc/conform.nvim",
    optional = true,
    opts = function(_, opts)
      F().formatters(opts)
    end,
  },
  {
    "mfussenegger/nvim-lint",
    optional = true,
    opts = function(_, opts)
      F().linters(opts)
    end,
  },
  {
    "mason-org/mason.nvim",
    opts = function(_, opts)
      opts.ensure_installed = F().ensure(opts.ensure_installed)
      vim.schedule(F().watch_mason)
    end,
  },
  {
    "nvim-treesitter/nvim-treesitter",
    opts = function(_, opts)
      opts.ensure_installed = F().parsers(opts.ensure_installed or {})
    end,
  },
}
