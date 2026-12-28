------------------------------------------------------------------
-- REDE · CHISEL: túnel TCP/HTTP por cima de HTTP(S). Quando a rede bloqueia
-- SSH e até o cloudflared, o chisel costuma passar porque parece tráfego web
-- comum. Precisa de um SERVIDOR chisel seu (numa VPS pública):
--     no servidor:  chisel server --port 8080 --reverse
--     neste PC:     chisel client https://vps:8080 R:80:localhost:3000
-- Assim a porta 3000 deste PC aparece na porta 80 do servidor.
-- Instala o binário se faltar: ~/.local/bin no Linux, Homebrew no macOS.
------------------------------------------------------------------
local M = {}
local O = require("custom.base.sistema_operacional") -- Linux / macOS / Windows
local ui = require("custom.base.avisos_e_perguntas")
local Lista = require("custom.base.janela_de_lista")
local Exec = require("custom.servidores.executar_com_previa")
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

--- script que instala o chisel neste sistema, ou nil. O texto do Linux mora no
--- DevCheck (lua/custom/manutencao/devcheck.lua, que roda também sem a config): fonte única.
local function install_script()
  if O.is_mac then
    return "brew install chisel && chisel --version"
  elseif O.is_win then
    return nil
  end
  for _, group in ipairs(require("custom.manutencao.devcheck").groups) do
    for _, tool in ipairs(group.tools) do
      if tool.bin == "chisel" then
        return tool.script
      end
    end
  end
end
M._install_script = install_script -- para os testes

function M.ensure(cb)
  if M.bin() then
    return cb()
  end
  local script = install_script()
  if not script then
    return notify(
      "Aqui o chisel não é instalado sozinho: baixe o chisel_*_windows_amd64.gz em "
        .. "github.com/jpillora/chisel/releases, extraia o chisel.exe para uma pasta do PATH e abra de novo.",
      vim.log.levels.WARN
    )
  end
  ui.ask_yes("O chisel não está instalado. Instalar agora?", function()
    Exec.confirm_run(nil, "Instalar chisel", script, function(code)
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
  return ("%s R:%d:127.0.0.1:%d"):format(server_url, remote_port, local_port)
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
--- on_stop(código): chamado se o túnel cair sozinho (M.stop, de propósito, não chama)
function M.client_reverse(server_url, remote_port, local_port, cb, on_stop)
  local bin = M.bin()
  -- 127.0.0.1 e não "localhost": este pode resolver para ::1 e a app escutar só em IPv4
  local spec = ("R:%d:127.0.0.1:%d"):format(remote_port, local_port)
  local key = tunnel_key(server_url, remote_port, local_port)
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
        if on_stop then
          on_stop(res.code)
        end
      end
    end)
  )
  M.active[key] = proc
  require("custom.servidores.seguranca.acessos_abertos").track(proc, bin)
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
