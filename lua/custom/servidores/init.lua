------------------------------------------------------------------
-- SERVIDORES E ACESSO REMOTO — menu :Servers e índice da pasta.
--
--   :Servers            menu principal
--   :Servers portas | rede | remoto | checks | tuneis | servicos | docker | firewall | monitor
--   :Servers preparar | deploy | stack | vps
--   :Servers painel | exportar | importar | ocultos | seguranca | compartilhar | ssh-local | chaves
--
-- Onde fica cada coisa (lua/custom/servidores/):
--   dados_salvos.lua          servers.json, lista de servidores, exportar/importar
--   ssh.lua                   comando ssh, rodar no servidor, testar conexão, explicar erro
--   portas_e_rede_local.lua   portas (deste PC ou de um servidor) e rede local
--   monitor.lua               checagens, monitor e aviso na barra de status
--   tuneis_ssh.lua            túneis SSH
--   servicos.lua              systemd, docker, firewall
--   gerenciar_servidores.lua  cadastrar/remover servidor, menu do servidor, comandos
--   painel_geral.lua          <leader>ks: tudo o que está no ar
--   este_pc/        outros aparelhos entrando NESTE PC por SSH (chaves, receber chave)
--   seguranca/      o que este PC está expondo, com prazo
--   compartilhar/   mostrar pasta/app deste PC (rede local ou link da internet)
--   publicar/       preparar servidor, containers, deploy, Oracle Cloud
-- A janela de lista usada pelas telas fica em lua/custom/base/janela_de_lista.lua.
------------------------------------------------------------------
local M = {}
local Dados = require("custom.servidores.dados_salvos")
local Monitor = require("custom.servidores.monitor")
local Rede = require("custom.servidores.portas_e_rede_local")
local Remotos = require("custom.servidores.gerenciar_servidores")
local Servicos = require("custom.servidores.servicos")
local Tuneis = require("custom.servidores.tuneis_ssh")
---------------------------------------------------------------
-- Menu principal
---------------------------------------------------------------
M.sections = {
  {
    "painel",
    "Painel: servidores, apps, containers e rede (visão geral)",
    function()
      require("custom.servidores.painel_geral").open()
    end,
  },
  { "portas", "Portas locais (o que está escutando)", Rede.local_ports },
  { "rede", "Rede local (IPs, gateway, DNS, IP público)", Rede.network },
  { "remoto", "Servidores (SSH)", Remotos.remote },
  { "checks", "Checagens e monitor", Monitor.checks_view },
  { "tuneis", "Túneis SSH", Tuneis.tunnels_view },
  {
    "servicos",
    "Serviços locais (systemd)",
    function()
      Servicos.services(nil)
    end,
  },
  {
    "docker",
    "Docker local",
    function()
      Servicos.docker(nil)
    end,
  },
  {
    "firewall",
    "Firewall local (ufw)",
    function()
      Servicos.firewall(nil)
    end,
  },
  {
    "preparar",
    "Preparar servidor novo (segurança + Docker)",
    function()
      require("custom.servidores.publicar.preparar_servidor").prepare()
    end,
  },
  {
    "deploy",
    "Publicar / deploy do projeto atual",
    function()
      require("custom.servidores.publicar").project()
    end,
  },
  {
    "stack",
    "Stack de containers de um servidor",
    function()
      require("custom.servidores.publicar.containers_do_servidor").stack_menu()
    end,
  },
  {
    "vps",
    "Criar VPS na Oracle Cloud (Free Tier)",
    function()
      require("custom.servidores.publicar.oracle_cloud").oci_create()
    end,
  },
  { "monitor", "Ligar/desligar monitor", Monitor.monitor_toggle },
  {
    "editar",
    "Editar servers.json",
    function()
      vim.cmd.edit(vim.fn.fnameescape(Dados.config.file))
    end,
  },
  {
    "seguranca",
    "Segurança: o que este PC está expondo (riscos)",
    function()
      require("custom.servidores.seguranca").open()
    end,
  },
  {
    "compartilhar",
    "Compartilhar pasta ou app (rede local / internet, com prazo)",
    function()
      require("custom.servidores.compartilhar").open()
    end,
  },
  {
    "ssh-local",
    "Este PC: permitir acesso SSH (só chave, rede local, com prazo)",
    function()
      require("custom.servidores.este_pc").local_ssh()
    end,
  },
  {
    "chaves",
    "Este PC: chaves SSH autorizadas (quem pode entrar)",
    function()
      require("custom.servidores.este_pc.chaves_ssh").open()
    end,
  },
  { "exportar", "Exportar servidores (levar para outra máquina)", Dados.export },
  { "importar", "Importar servidores de um arquivo exportado", Dados.import },
  { "ocultos", "Mostrar de novo hosts do ~/.ssh/config ocultados", Remotos.hidden_menu },
}

function M.open(section)
  for _, s in ipairs(M.sections) do
    if s[1] == section then
      return s[3]()
    end
  end
  vim.ui.select(M.sections, {
    prompt = "Servidores e rede",
    format_item = function(s)
      local extra = s[1] == "monitor" and (Monitor.monitor_running() and "  [ligado]" or "  [desligado]") or ""
      return s[2] .. extra
    end,
  }, function(s)
    if s then
      s[3]()
    end
  end)
end

return M
