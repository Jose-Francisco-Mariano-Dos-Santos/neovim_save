-- Fumaça das telas: abre cada painel com as perguntas (vim.ui.*) dubladas e falha
-- se abrir der erro. Foi assim que apareceu um crash só com o Tailscale deslogado;
-- rodando nos três sistemas do CI, pega o mesmo tipo de erro em macOS/Windows
-- (uma função que muda entre sistemas, um JSON com null, um comando que não existe).
local H = ...
local ok, section = H.ok, H.section

section("Telas abrem sem erro (perguntas dubladas)")

-- vim.ui.* e vim.notify dublados: nada pergunta nem imprime; guardamos o erro
local saved = { select = vim.ui.select, input = vim.ui.input, notify = vim.notify }
vim.ui.select = function(_, _, cb)
  cb(nil)
end
vim.ui.input = function(_, cb)
  cb(nil)
end
vim.notify = function() end

local screens = {
  {
    "Servers painel",
    function()
      require("custom.servidores.painel_geral").open()
    end,
  },
  {
    "Servers portas",
    function()
      require("custom.servidores").open("portas")
    end,
  },
  {
    "Rede local",
    function()
      require("custom.servidores").open("rede")
    end,
  },
  {
    "Serviços",
    function()
      require("custom.servidores").open("servicos")
    end,
  },
  {
    "Firewall",
    function()
      require("custom.servidores").open("firewall")
    end,
  },
  {
    "Túneis",
    function()
      require("custom.servidores").open("tuneis")
    end,
  },
  {
    "Monitor",
    function()
      require("custom.servidores").open("checks")
    end,
  },
  {
    "Segurança",
    function()
      require("custom.servidores.seguranca").open()
    end,
  },
  {
    "Chaves",
    function()
      require("custom.servidores.este_pc.chaves_ssh").open()
    end,
  },
  {
    "Espaço",
    function()
      require("custom.manutencao.espaco_em_disco").open()
    end,
  },
  {
    "Reverso",
    function()
      require("custom.reverso").open()
    end,
  },
  {
    "Rede saída",
    function()
      require("custom.rede.conexao_atual").open()
    end,
  },
  {
    "Rede proxy",
    function()
      require("custom.rede.proxy").open()
    end,
  },
  {
    "Rede VPN",
    function()
      require("custom.rede.vpn").open()
    end,
  },
  {
    "Rede Tor",
    function()
      require("custom.rede.tor").open()
    end,
  },
  {
    "Rede hotspot",
    function()
      require("custom.rede.hotspot").open()
    end,
  },
  {
    "Rede chisel",
    function()
      require("custom.rede.chisel").open()
    end,
  },
  {
    "Rede publicar",
    function()
      require("custom.rede.publicar_de_qualquer_rede").open()
    end,
  },
  {
    "Acesso de outra rede",
    function()
      require("custom.servidores.este_pc.acesso_remoto").open({ password = false })
    end,
  },
}

for _, s in ipairs(screens) do
  local err
  xpcall(s[2], function(e)
    err = e
  end)
  -- deixa os comandos assíncronos (vim.system) voltarem e renderizarem
  H.wait(function()
    return false
  end, 1200)
  -- fecha qualquer janela flutuante que a tela tenha aberto
  for _, w in ipairs(vim.api.nvim_list_wins()) do
    local cfg = vim.api.nvim_win_get_config(w)
    if cfg.relative and cfg.relative ~= "" then
      pcall(vim.api.nvim_win_close, w, true)
    end
  end
  ok(not err, "abre " .. s[1], err)
end

vim.ui.select, vim.ui.input, vim.notify = saved.select, saved.input, saved.notify
