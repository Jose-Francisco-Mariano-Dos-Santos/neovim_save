-- Servidores e acesso remoto (lua/custom/servidores/): atalhos <leader>k*.
-- Rótulos curtos do which-key ficam em lua/custom/interface/wk_labels.lua.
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
      require("custom.servidores.painel").open()
    end,
    desc = "Painel: servidores e apps",
  }
  servers("portas", "Este PC: Portas abertas", "<leader>kp")
  servers("rede", "Este PC: IPs, DNS, IP público", "<leader>kn")
  servers("remoto", "Servidor: Lista e SSH", "<leader>kr")
  servers("checks", "Monitor: Checagens", "<leader>km")
  servers("tuneis", "Servidor: Túneis SSH", "<leader>kt")
  servers("servicos", "Este PC: Serviços systemd", "<leader>kS")
  servers("firewall", "Este PC: Firewall (ufw)", "<leader>kf")
  -- preparar servidor, stack de containers, deploy e Oracle (lua/custom/deploy.lua)
  local function deploy(fn, desc, key)
    keys[#keys + 1] = {
      key,
      function()
        require("custom.deploy")[fn]()
      end,
      desc = desc,
    }
  end
  deploy("prepare", "Servidor: Preparar novo", "<leader>kb")
  deploy("project", "Publicar: projeto atual", "<leader>kw")
  deploy("stack_menu", "Servidor: Containers", "<leader>kx")
  deploy("oci_create", "Servidor: Criar VPS Oracle", "<leader>kv")
  keys[#keys + 1] = {
    "<leader>ko",
    function()
      require("custom.servidores.remotos").pick_server(require("custom.servidores.remotos").run_command)
    end,
    desc = "Servidor: Executar comando",
  }
  keys[#keys + 1] = {
    "<leader>ke",
    function()
      require("custom.servidores.compartilhar").open()
    end,
    desc = "Compartilhar: pasta/app",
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
      require("custom.servidores.este_pc.chaves").open()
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
