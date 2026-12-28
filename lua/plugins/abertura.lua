------------------------------------------------------------------
-- Abertura: o arquivo aparece antes de o LSP, os linters e o git carregarem
-- (lua/custom/base/abertura_rapida.lua). `event` como função TROCA os eventos
-- do LazyVim; como lista, somaria.
------------------------------------------------------------------
local function after_file()
  return { "User ArquivoNaTela" }
end

return {
  {
    "neovim/nvim-lspconfig",
    event = after_file,
    init = function()
      local rapida = require("custom.base.abertura_rapida")
      rapida.defer_heavy_colors() -- antes: a cor vem antes do LSP
      rapida.setup()
    end,
  },
  { "lewis6991/gitsigns.nvim", event = after_file },
  { "mfussenegger/nvim-lint", event = after_file },
  {
    "mason-org/mason.nvim",
    opts = function()
      require("custom.base.abertura_rapida").reuse_mason_list()
    end,
  },
}
