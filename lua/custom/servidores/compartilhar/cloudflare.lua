------------------------------------------------------------------
-- COMPARTILHAR · LINK DA INTERNET: cloudflared "quick tunnel"
-- (https://<aleatório>.trycloudflare.com) — sem conta e sem abrir portas no
-- roteador. Instala o cloudflared se faltar (~/.local/bin, Homebrew, winget).
------------------------------------------------------------------
local M = {}
local O = require("custom.base.os") -- Linux / macOS / Windows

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

--- abre o túnel para <host>:port (padrão 127.0.0.1) → cb(url) ou cb(nil, erro); retorna o processo
function M.quick_tunnel(port, cb, host)
  local bin = M.bin()
  local done = false
  local function finish(url, err)
    if not done then
      done = true
      vim.schedule(function()
        cb(url, err)
      end)
    end
  end
  local proc = vim.system(
    { bin, "tunnel", "--no-autoupdate", "--url", ("http://%s:%d"):format(host or "127.0.0.1", port) },
    {
      text = true,
      stderr = function(_, data)
        -- "https://api.trycloudflare.com" aparece nas mensagens de ERRO do
        -- cloudflared (sem internet, limite de túneis): não é o link
        for url in (data or ""):gmatch("https://[%w%-]+%.trycloudflare%.com") do
          if url ~= "https://api.trycloudflare.com" then
            return finish(url)
          end
        end
      end,
    },
    function(res)
      finish(nil, "cloudflared terminou (código " .. tostring(res.code) .. ")")
    end
  )
  vim.defer_fn(function()
    finish(nil, "o link não ficou pronto em 30 s (sem internet?)")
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
      require("custom.servidores.executar").confirm_run(nil, "Instalar cloudflared", install_script(), function(code)
        if code == 0 and M.bin() then
          cb()
        end
      end)
    end
  end)
end

return M
