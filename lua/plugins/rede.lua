-- Rede / independência de conexão (lua/custom/rede/): subgrupo <leader>ki*.
-- Reúne proxy, VPN, Tor, hotspot, chisel, túneis, compartilhar e publicar de
-- qualquer rede. Rótulos curtos do painel de atalhos em custom/interface/atalhos/rotulos.lua.
-- (Layout funcional; o visual/ordem será refinado depois.)
local function rede(section)
  return function()
    require("custom.rede").open(section)
  end
end

return {
  {
    "folke/snacks.nvim",
    keys = {
      { "<leader>kis", rede("saida"), desc = "Rede: Saída (IP/VPN/Tor/vazamento)" },
      { "<leader>kip", rede("proxy"), desc = "Rede: Proxy do terminal" },
      { "<leader>kiv", rede("vpn"), desc = "Rede: VPN (WireGuard/OpenVPN/Tailscale)" },
      { "<leader>kio", rede("tor"), desc = "Rede: Tor (anonimato)" },
      { "<leader>kih", rede("hotspot"), desc = "Rede: Hotspot / internet do celular" },
      { "<leader>kic", rede("chisel"), desc = "Rede: Chisel (túnel sobre HTTP/S)" },
      { "<leader>kiP", rede("publicar"), desc = "Rede: Publicar de qualquer rede" },
      -- movidos para o subgrupo (o código continua em servidores/)
      { "<leader>kit", rede("tuneis"), desc = "Rede: Túneis SSH" },
      { "<leader>kie", rede("compartilhar"), desc = "Rede: Compartilhar pasta/app" },
      { "<leader>kin", rede("local"), desc = "Rede: Rede local (IPs/DNS)" },
      { "<leader>kif", rede("firewall"), desc = "Rede: Firewall (ufw)" },
    },
    -- O comando :Rede é registrado cedo em lua/custom/base/inicializacao.lua (o lazy.nvim
    -- não mescla `config`/`init`, então não sobrescrevemos o do snacks aqui).
  },
}
