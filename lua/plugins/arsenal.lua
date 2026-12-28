-- Arsenal (lua/custom/arsenal/): painel das ferramentas de segurança, instaladas
-- de fonte oficial. <leader>H = Red Team (ataque), <leader>A = Blue Team (defesa).
-- Os comandos :RedTeam e :BlueTeam são registrados cedo em
-- lua/custom/base/inicializacao.lua.
return {
  {
    "folke/snacks.nvim",
    keys = {
      {
        "<leader>H",
        function()
          require("custom.arsenal").open("red_team")
        end,
        desc = "Red Team: ferramentas (pentest)",
      },
      {
        "<leader>A",
        function()
          require("custom.arsenal").open("blue_team")
        end,
        desc = "Blue Team: ferramentas (defesa)",
      },
    },
  },
}
