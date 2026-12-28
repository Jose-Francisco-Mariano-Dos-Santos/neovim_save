-- Funções comuns dos testes. Cada tests/<área>.lua recebe esta tabela (local H = ...).
local root = vim.fs.dirname(vim.fs.dirname(vim.fs.normalize(debug.getinfo(1, "S").source:sub(2))))
vim.opt.rtp:prepend(root)

-- área de transferência só dos testes: a do sistema pode não responder (o xclip fica
-- esperando o dono da seleção) e guarda o que a pessoa copiou
do
  local clip = { {}, "v" }
  local function copy(lines, kind)
    clip = { lines, kind }
  end
  local function paste()
    return clip
  end
  vim.g.clipboard = {
    name = "testes",
    copy = { ["+"] = copy, ["*"] = copy },
    paste = { ["+"] = paste, ["*"] = paste },
  }
end

local H = { root = root, pass = 0, fail = 0, failures = {} }
H.O = require("custom.base.sistema_operacional")

function H.ok(cond, name, detail)
  if cond then
    H.pass = H.pass + 1
    io.stdout:write("  ok    " .. name .. "\n")
  else
    H.fail = H.fail + 1
    H.failures[#H.failures + 1] = name .. (detail and (" — " .. tostring(detail):sub(1, 400)) or "")
    io.stdout:write("  FALHA " .. name .. (detail and (" — " .. tostring(detail)) or "") .. "\n")
  end
end

function H.section(name)
  io.stdout:write("\n== " .. name .. "\n")
end

function H.wait(fn, ms)
  return vim.wait(ms or 15000, fn, 20)
end

--- troca funções (ex.: vim.ui.input) enquanto `fn` roda e depois devolve as originais
---@param tbl table
---@param fakes table<string, any>
function H.with(tbl, fakes, fn)
  local saved = {}
  for k, v in pairs(fakes) do
    saved[k] = tbl[k]
    tbl[k] = v
  end
  local res = { pcall(fn) }
  for k, v in pairs(saved) do
    tbl[k] = v
  end
  if not res[1] then
    error(res[2], 0)
  end
  return unpack(res, 2)
end

H.ESC = {} -- resposta "apertou Esc"

--- Simula a pessoa respondendo às perguntas de `fn`, na ordem de `answers`:
---   vim.ui.input  → texto (ou H.ESC)
---   vim.ui.select → texto contido no item mostrado, número do item (ou H.ESC)
---   vim.fn.confirm → número do botão
--- fn(r) recebe o mesmo r (dá para esperar avisos assíncronos: H.wait(function() return #r.msgs > 0 end))
--- Devolve { msgs = avisos (vim.notify), prompts = perguntas feitas, left = respostas não usadas }
function H.user(answers, fn)
  local r = { msgs = {}, prompts = {} }
  --- algum aviso contém `text`?
  function r.said(text)
    for _, m in ipairs(r.msgs) do
      if m.msg:find(text, 1, true) then
        return true
      end
    end
    return false
  end
  function r.all()
    return table.concat(
      vim.tbl_map(function(m)
        return m.msg
      end, r.msgs),
      " | "
    )
  end
  local i = 0
  local function nxt(prompt)
    r.prompts[#r.prompts + 1] = prompt
    i = i + 1
    return answers[i]
  end
  H.with(vim.ui, {
    input = function(o, cb)
      local a = nxt(o.prompt)
      cb(a ~= H.ESC and a or nil)
    end,
    select = function(items, o, cb)
      local a = nxt(o.prompt)
      local fmt = o.format_item or tostring
      if type(a) == "number" then
        return cb(items[a], a)
      end
      for idx, it in ipairs(items) do
        if a ~= H.ESC and a ~= nil and tostring(fmt(it)):find(a, 1, true) then
          return cb(it, idx)
        end
      end
      cb(nil)
    end,
  }, function()
    H.with(vim.fn, {
      confirm = function(msg)
        return nxt(msg) or 2
      end,
    }, function()
      H.with(vim, {
        notify = function(msg, level)
          r.msgs[#r.msgs + 1] = { msg = msg, level = level or vim.log.levels.INFO }
        end,
      }, function()
        fn(r)
      end)
    end)
  end)
  r.left = #answers - i
  return r
end

--- roda um caso isolado: um erro no meio vira FALHA dele, sem parar a área
function H.caso(name, fn)
  local good, err = pcall(fn)
  if not good then
    H.ok(false, name .. " (parou no meio)", err)
  end
end

--- escreve programas de mentira numa pasta → pasta. { nome = "corpo do sh" }
function H.fake_bin(programs)
  local bin = H.tmp .. "/bin-" .. vim.uv.hrtime()
  vim.fn.mkdir(bin, "p")
  for name, body in pairs(programs) do
    vim.fn.writefile(vim.split("#!/bin/sh\n" .. body, "\n"), bin .. "/" .. name)
    vim.fn.setfperm(bin .. "/" .. name, "rwxr-xr-x")
  end
  return bin
end

--- Servidor de mentira: um "ssh" no PATH que roda o comando neste PC, com a
--- pasta pessoal trocada por uma temporária. fn(home) — nada sai da máquina.
--- home/sem-rsync: o servidor não tem rsync. home/containers lista os containers que o "docker" mostra.
function H.fake_server(fn)
  local home = H.tmp .. "/servidor-" .. vim.uv.hrtime()
  vim.fn.mkdir(home, "p")
  local bin = H.fake_bin({
    ssh = ([[
while [ $# -gt 0 ]; do case "$1" in -o|-p|-i|-l) shift 2 ;; -*) shift ;; *) break ;; esac; done
shift
HOME='%s'; export HOME; cd "$HOME" || exit 255
if [ -e "$HOME/rede-cai" ]; then case "$*" in *"tar -xzf"*) head -c 20 | sh -c "$*"; exit 255 ;; esac; fi
cmd="$*"
if [ -e "$HOME/sem-rsync" ]; then cmd=$(printf '%%s' "$cmd" | sed 's/command -v rsync/false/'); case "$cmd" in rsync*) echo "bash: rsync: command not found" >&2; exit 127 ;; esac; fi
exec sh -c "$cmd"]]):format(home),
    docker = 'case "$1" in ps) cat "$HOME/containers" 2>/dev/null ;; esac; exit 0',
  })
  local path = vim.env.PATH
  vim.env.PATH = bin .. ":" .. path
  local good, err = pcall(fn, home)
  vim.env.PATH = path
  if not good then
    error(err, 0)
  end
end

--- servers.json temporário enquanto `fn` roda
function H.with_data(data, fn)
  local Dados = require("custom.servidores.dados_salvos")
  local saved = Dados.config.file
  Dados.config.file = H.tmp .. "/servers-" .. vim.uv.hrtime() .. ".json"
  Dados.save(data or {})
  local ok, err = pcall(fn, Dados)
  Dados.config.file = saved
  if not ok then
    error(err, 0)
  end
end

--- garante um cloudflared: o do sistema, ou baixa um para a pasta temporária
--- do teste (fica no PATH até o fim desta execução; nada é instalado) → caminho
function H.cloudflared()
  local Cloudflare = require("custom.servidores.compartilhar.link_cloudflare")
  if Cloudflare.bin() then
    return Cloudflare.bin()
  end
  local bin = H.tmp .. "/cfbin"
  vim.fn.mkdir(bin, "p")
  local arch = vim.uv.os_uname().machine
  local asset = H.O.is_mac and ("cloudflared-darwin-" .. (arch == "arm64" and "arm64" or "amd64") .. ".tgz")
    or ("cloudflared-linux-" .. ((arch == "aarch64" or arch == "arm64") and "arm64" or "amd64"))
  local url = "https://github.com/cloudflare/cloudflared/releases/latest/download/" .. asset
  local dl = vim.system({ "curl", "-fsSL", "-o", bin .. "/" .. asset, url }):wait(120000)
  if dl.code ~= 0 then
    return nil
  end
  if H.O.is_mac then
    vim.system({ "tar", "-xzf", bin .. "/" .. asset, "-C", bin }):wait()
  else
    vim.uv.fs_rename(bin .. "/" .. asset, bin .. "/cloudflared")
  end
  vim.fn.setfperm(bin .. "/cloudflared", "rwxr-xr-x")
  vim.env.PATH = bin .. ":" .. vim.env.PATH
  return Cloudflare.bin()
end

--- roda `cmd` no container isolado do celular (NVIM_TESTE_CELULAR, veja
--- tests/celular.lua). Assíncrono: os servidores testados rodam neste mesmo
--- Neovim e precisam do loop livre. → código, saída (nil sem celular)
function H.phone(cmd, ms)
  local login, port, key, known = (vim.env.NVIM_TESTE_CELULAR or ""):match("^([^:]+):(%d+):([^:]+):(.+)$")
  if not login then
    return nil
  end
  local res
  vim.system({
    "ssh",
    "-i",
    key,
    "-o",
    "IdentitiesOnly=yes",
    "-o",
    "BatchMode=yes",
    "-o",
    "ConnectTimeout=8",
    "-o",
    "UserKnownHostsFile=" .. known,
    "-p",
    port,
    login,
    cmd,
  }, { text = true }, function(o)
    res = o
  end)
  H.wait(function()
    return res ~= nil
  end, ms or 60000)
  if not res then
    return -1, "sem resposta do celular"
  end
  return res.code, vim.trim((res.stdout or "") .. (res.stderr or ""))
end

H.tmp = vim.fs.normalize(vim.fn.tempname())
vim.fn.mkdir(H.tmp, "p")
-- no macOS a pasta temporária é um link (/var → /private/var) e o Neovim devolve o caminho
-- real: sem isto a comparação de caminhos falha
if not H.O.is_win then
  H.tmp = vim.fs.normalize(vim.uv.fs_realpath(H.tmp) or H.tmp)
end
-- pergunta que o teste não esperava: sem ninguém no teclado o Neovim encerraria ali mesmo,
-- com código 0 (parecia sucesso)
vim.ui.input = function(opts, on_confirm)
  H.ok(false, "pergunta sem resposta no teste", (opts or {}).prompt)
  on_confirm(nil)
end
-- o estado real (prazo do SSH deste PC etc.) nunca é lido nem gravado pelos testes
require("custom.servidores.seguranca.acessos_abertos").config.state_file = H.tmp .. "/seguranca.json"
require("custom.servidores.servicos").stopped_file = H.tmp .. "/servicos-parados.json"
-- nem o firewall real: com o ufw ligado, abrir porta pediria sudo no meio do teste
-- (o teste da porta temporária liga o ufw de mentira quando precisa)
require("custom.servidores.seguranca.porta_temporaria").ufw_on = function()
  return false
end

return H
