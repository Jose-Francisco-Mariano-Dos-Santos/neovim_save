-- Banco de dados (<leader>D): conexões do projeto, a tela de cada tipo de banco
-- (lazysql, dblab para Oracle, vi-mongo, iredis) e o cliente dele, e rodar um
-- arquivo .sql (ou a seleção). A lógica fica em lua/custom/codigo/banco_de_dados.lua;
-- as telas o :DevCheck instala (grupo Back-end).
--
-- Substitui o vim-dadbod-ui do extra lang.sql (o extra continua: realce,
-- sqlfluff para formatar/apontar erros). Para voltar ao dadbod-ui: apague os
-- três `enabled = false` e o spec do blink.cmp abaixo.
local function call(mod, fn, ...)
  local args = { ... }
  return function()
    require(mod)[fn](unpack(args))
  end
end

--- linhas da seleção visual atual → { primeira, última } (e sai do modo visual)
local function selection()
  local a, b = vim.fn.line("v"), vim.fn.line(".")
  vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<Esc>", true, false, true), "nx", false)
  return { math.min(a, b), math.max(a, b) }
end

return {
  { "kristijanhusak/vim-dadbod-ui", enabled = false },
  { "kristijanhusak/vim-dadbod-completion", enabled = false },
  { "tpope/vim-dadbod", enabled = false },
  -- o extra lang.sql liga a fonte "dadbod" no autocompletar; sem o plugin ela daria erro
  {
    "saghen/blink.cmp",
    optional = true,
    opts = function(_, opts)
      local s = opts.sources or {}
      if s.providers then
        s.providers.dadbod = nil
      end
      if type(s.default) == "table" then
        s.default = vim.tbl_filter(function(x)
          return x ~= "dadbod"
        end, s.default)
      end
      if s.per_filetype then
        for ft, list in pairs(s.per_filetype) do
          if type(list) == "table" then
            s.per_filetype[ft] = vim.tbl_filter(function(x)
              return x ~= "dadbod"
            end, list)
          end
        end
      end
    end,
  },
  {
    "folke/snacks.nvim",
    keys = {
      { "<leader>Dd", call("custom.codigo.banco_de_dados", "open"), desc = "Bancos do projeto" },
      { "<leader>Dr", call("custom.codigo.banco_de_dados", "run"), desc = "Rodar o arquivo no banco" },
      {
        "<leader>Dr",
        function()
          require("custom.codigo.banco_de_dados").run(selection())
        end,
        mode = "x",
        desc = "Rodar a seleção no banco",
      },
      { "<leader>DR", call("custom.codigo.banco_de_dados", "run_choose"), desc = "Rodar em outra conexão" },
      {
        "<leader>DR",
        function()
          require("custom.codigo.banco_de_dados").run_choose(selection())
        end,
        mode = "x",
        desc = "Rodar a seleção em outra conexão",
      },
      { "<leader>Dl", call("custom.codigo.banco_de_dados", "lazysql"), desc = "lazysql (conexões salvas)" },
      { "<leader>Dn", call("custom.codigo.banco_de_dados", "paste"), desc = "Nova conexão (colar URL)" },
    },
  },
}
