------------------------------------------------------------------
-- COMPARTILHAR · LINK DA INTERNET: cloudflared "quick tunnel"
-- (https://<aleatório>.trycloudflare.com) — sem conta e sem abrir portas no
-- roteador. Instala o cloudflared se faltar (~/.local/bin, Homebrew, winget).
------------------------------------------------------------------
local M = {}
local O = require("custom.base.sistema_operacional") -- Linux / macOS / Windows

function M.bin()
  local p = vim.fn.exepath("cloudflared")
  if p ~= "" then
    return p
  end
  -- instalado agora mesmo (o PATH do Neovim ainda não sabe)
  local candidates = O.is_win
      and {
        (vim.env.LOCALAPPDATA or "") .. "/Microsoft/WinGet/Links/cloudflared.exe",
        (vim.env["ProgramFiles(x86)"] or "C:/Program Files (x86)") .. "/cloudflared/cloudflared.exe",
        (vim.env.ProgramFiles or "C:/Program Files") .. "/cloudflared/cloudflared.exe",
      }
    or { vim.fn.expand("~/.local/bin/cloudflared"), "/opt/homebrew/bin/cloudflared", "/usr/local/bin/cloudflared" }
  for _, c in ipairs(candidates) do
    if vim.fn.executable(c) == 1 then
      return c
    end
  end
end

--- instalador do cloudflared para este sistema
local function install_script()
  if O.is_win then
    return "winget install --id Cloudflare.cloudflared -e --accept-source-agreements --accept-package-agreements\nRead-Host 'Enter para fechar'"
  elseif O.is_mac then
    return "brew install cloudflared && cloudflared --version"
  end
  return [[
set -e
case "$(uname -m)" in x86_64) A=amd64 ;; aarch64|arm64) A=arm64 ;; *) echo "arquitetura não suportada"; exit 1 ;; esac
mkdir -p ~/.local/bin
curl -fL -o ~/.local/bin/cloudflared "https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-$A"
chmod +x ~/.local/bin/cloudflared
~/.local/bin/cloudflared --version
]]
end

-- escolas, empresas e Wi-Fi público costumam deixar sair só 80/443: o link
-- até é criado (pela 443), mas a conexão do túnel (porta 7844) não passa
M.BLOCKED = "a rede deste PC bloqueia a porta 7844 que o link da Cloudflare usa"
  .. " (comum em escolas, empresas e Wi-Fi público): o link não abriria."
  .. " Alternativas: usar a internet do celular (roteador/hotspot) neste PC,"
  .. " ou compartilhar só na rede local."

--- abre o túnel para <host>:port (padrão 127.0.0.1) → cb(url) só quando o
--- túnel está CONECTADO (não só com o link criado), ou cb(nil, erro)
--- explicado; retorna o processo.
--- on_stop(código): o cloudflared parou DEPOIS de o link estar no ar
function M.quick_tunnel(port, cb, host, on_stop)
  local bin = M.bin()
  local done, url, dial_fail = false, nil, false
  local function finish(u, err)
    if not done then
      done = true
      vim.schedule(function()
        cb(u, err)
      end)
    end
  end
  local proc = vim.system(
    { bin, "tunnel", "--no-autoupdate", "--url", ("http://%s:%d"):format(host or "127.0.0.1", port) },
    {
      text = true,
      stderr = function(_, data)
        data = data or ""
        -- "https://api.trycloudflare.com" aparece nas mensagens de ERRO do
        -- cloudflared (sem internet, limite de túneis): não é o link
        for u in data:gmatch("https://[%w%-]+%.trycloudflare%.com") do
          if u ~= "https://api.trycloudflare.com" then
            url = url or u
          end
        end
        if data:find("Registered tunnel connection", 1, true) and url then
          return finish(url)
        end
        if data:find("Failed to dial", 1, true) or data:find("failed to dial", 1, true) then
          dial_fail = true
        end
        -- o próprio cloudflared conclui que UDP e TCP para a Cloudflare estão fechados
        if data:find("blocked or unreachable", 1, true) then
          return finish(nil, M.BLOCKED)
        end
      end,
    },
    function(res)
      if done and on_stop then
        vim.schedule(function()
          on_stop(res.code)
        end)
      end
      finish(nil, "cloudflared terminou (código " .. tostring(res.code) .. ")")
    end
  )
  require("custom.servidores.seguranca.acessos_abertos").track(proc, bin)
  vim.defer_fn(function()
    if url or dial_fail then
      finish(nil, M.BLOCKED)
    else
      finish(nil, "o link não ficou pronto em 30 s (sem internet?)")
    end
  end, 30000)
  return proc
end

--- garante o cloudflared (oferece instalar) → cb() quando existir
function M.ensure(cb)
  if M.bin() then
    return cb()
  end
  vim.ui.select({ "Sim, instalar", "Não" }, {
    prompt = ("O link pela internet usa o cloudflared (grátis, sem conta). Instalar agora (%s)?"):format(
      O.is_win and "winget" or (O.is_mac and "Homebrew" or "~/.local/bin")
    ),
  }, function(c)
    if c and c:find("^Sim") then
      require("custom.servidores.executar_com_previa").confirm_run(
        nil,
        "Instalar cloudflared",
        install_script(),
        function(code)
          if code == 0 and M.bin() then
            cb()
          end
        end
      )
    end
  end)
end

return M
