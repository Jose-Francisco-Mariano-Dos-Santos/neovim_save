-- Atalhos extras do Claude Code (o extra ai.claudecode já traz <leader>ac/af/ar/aC/ab/as/aa/ad).
-- Os pedidos prontos ficam em lua/custom/codigo/pedidos_ao_claude.lua.
local function ai(fn, ...)
  local args = { ... }
  return function()
    require("custom.codigo.pedidos_ao_claude")[fn](unpack(args))
  end
end

return {
  {
    "coder/claudecode.nvim",
    optional = true,
    keys = {
      { "<leader>ae", ai("ask", "explain"), mode = { "n", "x" }, desc = "Explicar (seleção/arquivo)" },
      { "<leader>aR", ai("ask", "review"), mode = { "n", "x" }, desc = "Revisar (seleção/arquivo)" },
      { "<leader>aT", ai("ask", "tests"), mode = { "n", "x" }, desc = "Gerar Testes" },
      { "<leader>aD", ai("ask", "doc"), mode = { "n", "x" }, desc = "Documentar" },
      { "<leader>ax", ai("fix"), mode = { "n", "x" }, desc = "Corrigir Erros (linha/seleção)" },
      { "<leader>ap", ai("prompt"), mode = { "n", "x" }, desc = "Pedir Algo (com o trecho)" },
      { "<leader>am", "<cmd>ClaudeCodeSelectModel<cr>", desc = "Escolher Modelo" },
      {
        "<leader>aL",
        function()
          require("custom.codigo.aprender").open()
        end,
        desc = "Aprender (curso do zero, com professor)",
      },
      { "<leader>aq", "<cmd>ClaudeCodeCloseAllDiffs<cr>", desc = "Fechar Diffs Pendentes" },
      -- no explorer do snacks: adicionar o arquivo/seleção ao contexto
      { "<leader>as", "<cmd>ClaudeCodeTreeAdd<cr>", ft = "snacks_picker_list", desc = "Adicionar Arquivo(s)" },
    },
  },
}
