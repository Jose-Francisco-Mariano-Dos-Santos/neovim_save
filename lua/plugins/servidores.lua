-- Servidores e acesso remoto (lua/custom/servidores/): atalhos <leader>k*.
-- Rótulos curtos do painel de atalhos ficam em lua/custom/interface/atalhos/rotulos.lua.
local function keys()
  local keys = {}
  local function servers(section, desc, key)
    keys[#keys + 1] = {
      key,
      function()
        require("custom.servidores").open(section)
      end,
      desc = desc,
    }
  end
  keys[#keys + 1] = {
    "<leader>ks",
    function()
      require("custom.servidores.painel_geral").open()
    end,
    desc = "Painel: servidores e apps",
  }
  servers("portas", "Este PC: Portas abertas", "<leader>kp")
  servers("remoto", "Servidor: Lista e SSH", "<leader>kr")
  servers("checks", "Monitor: Checagens", "<leader>km")
  servers("servicos", "Este PC: Serviços systemd", "<leader>kS")
  -- rede local (kn), túneis (kt), firewall (kf) e compartilhar (ke) foram para o
  -- subgrupo <leader>ki* (lua/plugins/rede.lua); o código segue em servidores/.
  -- preparar servidor, containers, publicar e Oracle (lua/custom/servidores/publicar/)
  local function publish(mod, fn, desc, key)
    keys[#keys + 1] = {
      key,
      function()
        require(mod)[fn]()
      end,
      desc = desc,
    }
  end
  publish("custom.servidores.publicar.preparar_servidor", "prepare", "Servidor: Preparar novo", "<leader>kb")
  publish("custom.servidores.publicar", "project", "Publicar: projeto atual", "<leader>kw")
  publish("custom.servidores.publicar.containers_do_servidor", "stack_menu", "Servidor: Containers", "<leader>kx")
  publish("custom.servidores.publicar.oracle_cloud", "oci_create", "Servidor: Criar VPS Oracle", "<leader>kv")
  keys[#keys + 1] = {
    "<leader>ko",
    function()
      require("custom.servidores.gerenciar_servidores").pick_server(
        require("custom.servidores.gerenciar_servidores").run_command_checked
      )
    end,
    desc = "Servidor: Executar comando",
  }
  keys[#keys + 1] = {
    "<leader>kz",
    function()
      require("custom.servidores.seguranca").open()
    end,
    desc = "Segurança: o que está exposto",
  }
  keys[#keys + 1] = {
    "<leader>kh",
    function()
      require("custom.servidores.este_pc").local_ssh()
    end,
    desc = "Este PC: acesso SSH",
  }
  keys[#keys + 1] = {
    "<leader>kA",
    function()
      require("custom.servidores.este_pc.chaves_ssh").open()
    end,
    desc = "Este PC: Chaves autorizadas",
  }
  return keys
end

return {
  {
    "folke/snacks.nvim",
    keys = keys(),
  },
}
