-- Engenharia reversa: painel em lua/custom/reverso/ (programa parado e rodando).
-- <leader>B abre o painel, como o <leader>r: as ações são letras dentro dele
-- (d desmontar, c descompilar, s strings, x hex, P processos, t strace…).
-- Comando :Reverso [arquivo] em custom/base/inicializacao.lua.
return {
  {
    "folke/snacks.nvim",
    keys = {
      {
        "<leader>B",
        function()
          require("custom.reverso").open()
        end,
        desc = "Binários: Eng. Reversa",
      },
    },
  },
}
