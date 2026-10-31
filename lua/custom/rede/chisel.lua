------------------------------------------------------------------
-- REDE · CHISEL: túnel TCP/HTTP por cima de HTTP(S). Quando a rede bloqueia
-- SSH e até o cloudflared, o chisel costuma passar porque parece tráfego web
-- comum. Precisa de um SERVIDOR chisel seu (numa VPS pública):
--     no servidor:  chisel server --port 8080 --reverse
--     neste PC:     chisel client https://vps:8080 R:80:localhost:3000
-- Assim a porta 3000 deste PC aparece na porta 80 do servidor.
-- Instala o binário em ~/.local/bin se faltar (igual ao cloudflared).
------------------------------------------------------------------
local M = {}
local O = require("custom.base.os") -- Linux / macOS / Windows
local ui = require("custom.base.ui")
local Lista = require("custom.base.lista")
local Exec = require("custom.servidores.executar")
local notify = ui.notifier("Chisel")

local function state_file()
  return vim.fn.stdpath("state") .. "/rede_chisel.json"
end

local function load()
  local f = io.open(state_file(), "r")
  local d = {}
  if f then
    local ok, dec = pcall(vim.json.decode, f:read("*a"))
    f:close()
    d = ok and type(dec) == "table" and dec or {}
  end
  return d
end

local function save(d)
  local f = assert(io.open(state_file(), "w"))
  f:write(vim.json.encode(d))
  f:close()
end

function M.bin()
  local p = vim.fn.exepath("chisel")
  if p ~= "" then
    return p
  end
  for _, c in ipairs({ vim.fn.expand("~/.local/bin/chisel"), "/opt/homebrew/bin/chisel", "/usr/local/bin/chisel" }) do
    if vim.fn.executable(c) == 1 then
      return c
    end
  end
end

local function install_script()
  if O.is_mac then
    return "brew install chisel && chisel --version"
  end
  return [[
set -e
case "$(uname -m)" in x86_64) A=amd64 ;; aarch64|arm64) A=arm64 ;; *) echo "arquitetura não suportada"; exit 1 ;; esac
V=$(curl -fsSL https://api.github.com/repos/jpillora/chisel/releases/latest | grep -o '"tag_name": *"[^"]*"' | head -1 | cut -d'"' -f4)
V=${V#v}
mkdir -p ~/.local/bin
curl -fL "https://github.com/jpillora/chisel/releases/download/v${V}/chisel_${V}_linux_${A}.gz" | gunzip > ~/.local/bin/chisel
chmod +x ~/.local/bin/chisel
~/.local/bin/chisel --version
]]
end

function M.ensure(cb)
  if M.bin() then
    return cb()
  end
  ui.ask_yes("O chisel não está instalado. Instalar agora (~/.local/bin)?", function()
    Exec.confirm_run(nil, "Instalar chisel", install_script(), function(code)
      if code == 0 and M.bin() then
        cb()
      end
    end)
  end)
end

M.active = {} ---@type table<string, vim.SystemObj>

--- servidor chisel salvo (usado pela cascata de Compartilhar) ou nil
function M.server()
  return load().server
end

local function tunnel_key(server_url, remote_port, local_port)
  return ("%s R:%d:localhost:%d"):format(server_url, remote_port, local_port)
end

--- fecha um reverse tunnel específico (usado pelo close de Compartilhar)
function M.stop(server_url, remote_port, local_port)
  local key = tunnel_key(server_url, remote_port, local_port)
  if M.active[key] then
    pcall(function()
      M.active[key]:kill("sigterm")
    end)
    M.active[key] = nil
  end
end

--- reverse tunnel: a `local_port` deste PC vira a `remote_port` do servidor chisel
function M.client_reverse(server_url, remote_port, local_port, cb)
  local bin = M.bin()
  local spec = ("R:%d:localhost:%d"):format(remote_port, local_port)
  local key = server_url .. " " .. spec
  if M.active[key] then
    return notify("Esse túnel já está ativo")
  end
  local proc = vim.system(
    { bin, "client", server_url, spec },
    { text = true },
    vim.schedule_wrap(function(res)
      if M.active[key] then
        M.active[key] = nil
        notify(("Túnel chisel encerrado (código %d)"):format(res.code), vim.log.levels.WARN)
      end
    end)
  )
  M.active[key] = proc
  vim.defer_fn(function()
    if M.active[key] then
      notify(("Túnel chisel ativo: %s → %s:%d"):format(spec, server_url, remote_port))
      if cb then
        cb()
      end
    end
  end, 1500)
end

function M.open()
  Lista.view({
    title = "Chisel (túnel sobre HTTP/S)",
    fit = true,
    render = function(set)
      local d = load()
      local lines = {
        "  Túnel TCP por cima de HTTP(S) — passa onde SSH e cloudflared são bloqueados.",
        ("  Servidor chisel: %s"):format(d.server or "(não configurado — tecla S)"),
        ("  Binário: %s"):format(M.bin() or "não instalado (tecla i)"),
        "",
        "  TÚNEIS ATIVOS",
      }
      local hl = { { 0, "Comment" }, { 4, "Title" } }
      local items = {}
      local any = false
      for key in pairs(M.active) do
        any = true
        lines[#lines + 1] = "    ● " .. key
        items[#lines] = key
        hl[#hl + 1] = { #lines - 1, "DiagnosticOk" }
      end
      if not any then
        lines[#lines + 1] = "    (nenhum) — tecla A abre um (porta deste PC → servidor)"
      end
      set(lines, items, hl)
    end,
    keys = {
      {
        "S",
        function(_, v)
          ui.input("URL do seu servidor chisel (ex.: https://vps.exemplo:8080): ", load().server or "", function(url)
            if url == "" then
              return
            end
            if not url:match("^https?://[^/]+") then
              return notify("A URL precisa começar com http:// ou https:// e ter host[:porta]", vim.log.levels.WARN)
            end
            local d = load()
            d.server = url
            save(d)
            v.refresh()
          end)
        end,
        "definir servidor",
      },
      {
        "i",
        function(_, v)
          M.ensure(v.refresh)
        end,
        "instalar binário",
      },
      {
        "A",
        function(_, v)
          local d = load()
          if not d.server then
            return notify("Defina o servidor chisel primeiro (tecla S)", vim.log.levels.WARN)
          end
          M.ensure(function()
            ui.input_port("Porta deste PC (a app que você quer publicar): ", 3000, function(lp)
              ui.input_port("Porta no servidor (onde vai aparecer): ", 80, function(rp)
                M.client_reverse(d.server, rp, lp, v.refresh)
              end)
            end, { min = 1 })
          end)
        end,
        "novo túnel",
      },
      {
        "<CR>",
        function(key, v)
          if key and M.active[key] then
            pcall(function()
              M.active[key]:kill("sigterm")
            end)
            M.active[key] = nil
            v.refresh()
          end
        end,
        "fechar túnel",
      },
    },
  })
end

vim.api.nvim_create_autocmd("VimLeavePre", {
  group = vim.api.nvim_create_augroup("custom_rede_chisel", { clear = true }),
  callback = function()
    for _, proc in pairs(M.active) do
      pcall(function()
        proc:kill("sigterm")
      end)
    end
  end,
})

return M
