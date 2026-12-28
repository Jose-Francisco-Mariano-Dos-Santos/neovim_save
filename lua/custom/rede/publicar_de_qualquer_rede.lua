------------------------------------------------------------------
-- REDE · PUBLICAR DE QUALQUER REDE: um só lugar para pôr uma app/pasta deste
-- PC na internet, tentando os caminhos do mais simples ao que fura mais
-- bloqueio. A ordem (cascata):
--   1. cloudflared  (link grátis, sem conta)         → <leader>kie
--   2. pinggy (443) (quando a Cloudflare é bloqueada) → automático no passo 1
--   3. chisel       (seu servidor; passa como web)    → <leader>kic
--   4. internet do celular (hotspot) quando nada sai  → <leader>kih
-- Os passos 1 e 2 já são feitos pelo módulo Compartilhar; aqui damos a visão
-- da cascata e levamos para o caminho certo.
------------------------------------------------------------------
local M = {}
local Exec = require("custom.servidores.executar_com_previa")

local HELP = {
  "# Publicar de qualquer rede",
  "",
  "A ideia é sempre conseguir mostrar a sua app, mesmo numa rede que bloqueia tudo.",
  "Tente nesta ordem:",
  "",
  "1. **Link automático (cloudflared → pinggy)** — grátis, sem conta, sem mexer no",
  "   roteador. Se a rede bloquear a porta 7844 da Cloudflare, cai sozinho no link",
  "   reserva pela porta 443 (pinggy). Cobre a maioria dos casos. → Compartilhar.",
  "2. **Chisel (seu servidor)** — se até o link reserva for bloqueado, o chisel",
  "   tunela por cima de HTTP(S) e costuma passar. Precisa de uma VPS sua. → `<leader>kic`.",
  "3. **Internet do celular (hotspot)** — quando a rede não deixa NADA sair, troque",
  "   a saída para o celular (cabo USB ou Wi-Fi). → `<leader>kih`.",
  "",
  "Para algo ficar **sempre** no ar (domínio, HTTPS), publique numa VPS: `<leader>kw`.",
}

function M.open()
  require("custom.base.avisos_e_perguntas").select(
    {
      { "share", "1. Link automático pela internet (cloudflared → pinggy)" },
      { "chisel", "2. Chisel — túnel pelo meu servidor (fura mais bloqueio)" },
      { "hotspot", "3. Internet do celular (quando nada mais sai)" },
      { "help", "Como escolher? (explicação)" },
    },
    "Publicar de qualquer rede",
    function(x)
      return x[2]
    end,
    function(x)
      if x[1] == "share" then
        require("custom.servidores.compartilhar").app()
      elseif x[1] == "chisel" then
        require("custom.rede.chisel").open()
      elseif x[1] == "hotspot" then
        require("custom.rede.hotspot").open()
      else
        Exec.explain("Publicar de qualquer rede", HELP)
      end
    end
  )
end

return M
