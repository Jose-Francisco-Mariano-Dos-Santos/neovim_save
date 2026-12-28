-- Red Team (lua/custom/red_team/): painel de ferramentas de teste de intrusão
-- (TUIs e consoles), instaladas de fonte oficial. Atalho <leader>H.
-- O comando :RedTeam é registrado cedo em lua/custom/base/inicializacao.lua.
return {
  {
    "folke/snacks.nvim",
    keys = {
      {
        "<leader>H",
        function()
          require("custom.red_team").open()
        end,
        desc = "Red Team: ferramentas (pentest)",
      },
    },
  },
}
