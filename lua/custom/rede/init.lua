------------------------------------------------------------------
-- REDE · INDEPENDÊNCIA DE CONEXÃO — reúne tudo que trata da SAÍDA desta
-- máquina para a internet: proxy, VPN, Tor, hotspot, chisel, túneis,
-- compartilhar e publicar de qualquer rede. Atalhos em <leader>ki*.
--
--   :Rede                 menu
--   :Rede saida | proxy | vpn | tor | hotspot | chisel | publicar
--   :Rede tuneis | compartilhar | local | firewall   (vêm de servidores/)
--
-- Onde fica cada coisa (lua/custom/rede/):
--   conexao_atual.lua              como esta máquina sai (IP, VPN/proxy/Tor, vazamento)
--   proxy.lua                      proxy do terminal (http/socks5, ssh -D, proxychains)
--   vpn.lua                        WireGuard / OpenVPN / Tailscale
--   tor.lua                        Tor (SOCKS 9050, torsocks, identidade nova)
--   hotspot.lua                    internet do celular / criar hotspot (nmcli)
--   chisel.lua                     túnel TCP sobre HTTP(S) (fura SSH bloqueado)
--   publicar_de_qualquer_rede.lua  cascata para publicar de qualquer rede
-- Os itens "movidos" (túneis, compartilhar, rede local, firewall) continuam
-- em lua/custom/servidores/ — aqui só apontamos para eles.
------------------------------------------------------------------
local M = {}

M.sections = {
  {
    "saida",
    "Saída: como esta máquina sai para a internet (+ vazamento)",
    function()
      require("custom.rede.conexao_atual").open()
    end,
  },
  {
    "proxy",
    "Proxy do terminal (http/socks5, ssh -D, proxychains)",
    function()
      require("custom.rede.proxy").open()
    end,
  },
  {
    "vpn",
    "VPN (WireGuard / OpenVPN / Tailscale)",
    function()
      require("custom.rede.vpn").open()
    end,
  },
  {
    "tor",
    "Tor (SOCKS 9050, torsocks, identidade nova)",
    function()
      require("custom.rede.tor").open()
    end,
  },
  {
    "hotspot",
    "Hotspot / internet do celular",
    function()
      require("custom.rede.hotspot").open()
    end,
  },
  {
    "chisel",
    "Chisel: túnel TCP sobre HTTP(S)",
    function()
      require("custom.rede.chisel").open()
    end,
  },
  {
    "publicar",
    "Publicar de qualquer rede (cascata)",
    function()
      require("custom.rede.publicar_de_qualquer_rede").open()
    end,
  },
  -- movidos de servidores/ (apontam para o mesmo código)
  {
    "tuneis",
    "Túneis SSH (porta remota → local)",
    function()
      require("custom.servidores.tuneis_ssh").tunnels_view()
    end,
  },
  {
    "compartilhar",
    "Compartilhar pasta/app (rede local / internet)",
    function()
      require("custom.servidores.compartilhar").open()
    end,
  },
  {
    "local",
    "Rede local (IPs, gateway, DNS, IP público)",
    function()
      require("custom.servidores.portas_e_rede_local").network()
    end,
  },
  {
    "firewall",
    "Firewall local (ufw)",
    function()
      require("custom.servidores.servicos").firewall(nil)
    end,
  },
}

function M.open(section)
  for _, s in ipairs(M.sections) do
    if s[1] == section then
      return s[3]()
    end
  end
  vim.ui.select(M.sections, {
    prompt = "Rede / independência de conexão",
    format_item = function(s)
      return s[2]
    end,
  }, function(s)
    if s then
      s[3]()
    end
  end)
end

return M
