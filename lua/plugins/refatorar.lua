-- Refatoração com treesitter + LSP (C/C++, Go, JS/TS, Java, PHP, Lua, Python...).
-- Os atalhos são OPERADORES: no modo normal espere um movimento/textobject
-- (ex: <leader>cxf + ip = extrair o parágrafo numa função); no visual usam a seleção.
-- Em Java o jdtls continua com os próprios (<leader>jv/jc/jm).
local function op(mod, fn, opts, suffix)
  return function()
    return require(mod)[fn](opts) .. (suffix or "")
  end
end

local R, D = "refactoring", "refactoring.debug"
local below = { output_location = "below" }

return {
  {
    "ThePrimeagen/refactoring.nvim",
    dependencies = { "lewis6991/async.nvim" },
    cmd = "Refactor",
    keys = {
      { "<leader>cx", "", mode = { "n", "x" }, desc = "+refatorar" },
      { "<leader>cxf", op(R, "extract_func"), mode = { "n", "x" }, expr = true, desc = "Extrair Função" },
      {
        "<leader>cxF",
        op(R, "extract_func_to_file"),
        mode = { "n", "x" },
        expr = true,
        desc = "Extrair Função p/ Arquivo",
      },
      { "<leader>cxv", op(R, "extract_var"), mode = { "n", "x" }, expr = true, desc = "Extrair Variável" },
      { "<leader>cxi", op(R, "inline_var"), mode = { "n", "x" }, expr = true, desc = "Inline Variável" },
      { "<leader>cxI", op(R, "inline_func"), mode = { "n", "x" }, expr = true, desc = "Inline Função" },
      {
        "<leader>cxs",
        function()
          require(R).select_refactor()
        end,
        mode = { "n", "x" },
        desc = "Escolher Refatoração",
      },
      -- print-debug (insere prints marcados; <leader>cxc remove todos do arquivo)
      { "<leader>cxp", op(D, "print_var", below, "iw"), expr = true, desc = "Print da Variável (sob o cursor)" },
      { "<leader>cxp", op(D, "print_var", below), mode = "x", expr = true, desc = "Print das Variáveis (seleção)" },
      { "<leader>cxe", op(D, "print_exp", below, "_"), expr = true, desc = "Print da Expressão (linha)" },
      { "<leader>cxe", op(D, "print_exp", below), mode = "x", expr = true, desc = "Print da Expressão (seleção)" },
      { "<leader>cxl", op(D, "print_loc", below), expr = true, desc = "Print da Localização" },
      {
        "<leader>cxc",
        function()
          return "gg" .. require(D).cleanup({ restore_view = true }) .. "G"
        end,
        expr = true,
        desc = "Remover Prints de Debug (arquivo)",
      },
    },
  },
}
