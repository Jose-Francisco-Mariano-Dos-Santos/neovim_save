------------------------------------------------------------------
-- INSTALAÇÃO DO ARSENAL: o que já está neste PC e como instalar o que falta,
-- SEMPRE de fonte oficial: gerenciador de pacotes, go/cargo/pipx/gem/npm ou o
-- instalador do próprio projeto. Só decide: quem mostra a prévia e roda é o
-- painel (init.lua).
--
--   M.find(t)      caminho do executável, ou nil
--   M.status(t)    "installed" | "missing" | "unsupported" (neste sistema)
--   M.options(t)   todos os jeitos de instalar aqui, do preferido ao último
--   M.install_cmd(t)  o comando escolhido e o programa de que ele depende
--   M.run_cmd(t)   a linha que abre a ferramenta, com o caminho certo
--   M.repo_url(t)  o repositório no GitHub, para conferir o código
--
-- `t` é uma ferramenta do catálogo. `sys` é injetável para teste.
------------------------------------------------------------------
local M = {}
local O = require("custom.base.sistema_operacional") -- Linux / macOS / Windows

-- campo da ferramenta = { comando, programa de que ele depende }
local METHODS = {
  apt = { "sudo apt-get install -y --no-remove %s", "apt-get" },
  brew = { "brew install %s", "brew" },
  choco = { "choco install -y %s", "choco" },
  snap = { "sudo snap install %s", "snap" },
  go = { "go install %s@latest", "go" },
  cargo = { "cargo install %s", "cargo" },
  pipx = { "pipx install %s", "pipx" },
  -- na pasta do usuário, sem sudo, e com o executável onde o PATH enxerga
  gem = { 'gem install --user-install --bindir "$HOME/.local/bin" %s', "gem" },
  npm = { "npm install -g %s", "npm" },
}

-- preferência por sistema; "script" é o instalador do próprio projeto
local ORDER = {
  win = { "choco", "cargo", "pipx", "npm" },
  mac = { "brew", "go", "cargo", "pipx", "gem", "npm", "script" },
  linux = { "apt", "go", "cargo", "pipx", "gem", "npm", "snap", "script", "brew" },
}

--- o nome do pacote apt que existe NESTA distribuição (o Kali tem vários que o
--- Debian e o Ubuntu não têm), ou nil
local function apt_package(t, sys)
  if not sys.has("apt-get") then
    return nil
  end
  for _, name in ipairs(type(t.apt) == "table" and t.apt or { t.apt }) do
    if not sys.apt_has or sys.apt_has(name) then
      return name
    end
  end
end

--- Jeitos oficiais de instalar `t` neste sistema: primeiro os que já dá para
--- usar, depois os que ainda precisam de um programa (go, cargo, pipx...).
---@param t table ferramenta do catálogo
---@param sys? table sistema_operacional (injetável para teste)
---@return {cmd: string, needs: string, method: string, ready: boolean}[]
function M.options(t, sys)
  sys = sys or O
  local ready, later = {}, {}
  for _, method in ipairs(sys.is_win and ORDER.win or (sys.is_mac and ORDER.mac or ORDER.linux)) do
    local cmd, needs
    if method == "script" then
      local script = t.script or {}
      cmd, needs = script[sys.is_mac and "mac" or "linux"], script.needs or "curl"
    elseif t[method] then
      local package = t[method]
      if method == "apt" then
        package = apt_package(t, sys)
      end
      cmd, needs = package and METHODS[method][1]:format(package), METHODS[method][2]
    end
    if cmd then
      local has = sys.has(needs)
      local list = has and ready or later
      list[#list + 1] = { cmd = cmd, needs = needs, method = method, ready = has }
    end
  end
  return vim.list_extend(ready, later)
end

--- Comando oficial para instalar `t` NESTE sistema (nil = não há caminho aqui) e
--- o programa de que ele depende, para o painel avisar quando falta.
---@return string? cmd, string? needs
function M.install_cmd(t, sys)
  local first = M.options(t, sys)[1]
  if first then
    return first.cmd, first.needs
  end
end

--- começa com "#!": é um script, não um programa compilado
local function is_script(path)
  local f = io.open(path, "rb")
  if not f then
    return false
  end
  local head = f:read(2)
  f:close()
  return head == "#!"
end

--- Caminho do executável de `t` no PATH, ou nil. Com `native`, pula scripts
--- homônimos (o `httpx` do Python não é o da ProjectDiscovery).
function M.find(t)
  for _, bin in ipairs(vim.list_extend({ t.bin }, t.alt or {})) do
    if t.native and not O.is_win then
      for dir in (vim.env.PATH or ""):gmatch("[^" .. O.list_sep .. "]+") do
        local path = dir .. "/" .. bin
        if O.has(path) and not is_script(path) then
          return path
        end
      end
    elseif O.has(bin) then
      return vim.fn.exepath(bin)
    end
  end
end

--- um pacote de dados (sem executável) existe se alguma das pastas existir
local function data_present(t)
  for _, p in ipairs(t.paths or {}) do
    if vim.uv.fs_stat(p) then
      return true
    end
  end
  return false
end

--- Estado da ferramenta: pronta, dá para instalar, ou sem instalação aqui.
---@return "installed"|"missing"|"unsupported"
function M.status(t, sys)
  local there
  if t.web then
    there = true
  elseif t.data then
    there = data_present(t)
  elseif sys then
    there = sys.has(t.bin)
  else
    there = M.find(t) ~= nil
  end
  if there then
    return "installed"
  end
  return M.options(t, sys)[1] and "missing" or "unsupported"
end

--- Linha de shell que abre `t`. Usa o caminho completo do executável: o `sudo`
--- não procura em ~/.local/bin nem em ~/go/bin, e o nome varia com o pacote.
function M.run_cmd(t)
  local path = not t.data and not O.is_win and M.find(t)
  if not path then
    return t.run
  end
  local from, to = t.run:find(t.bin, 1, true)
  -- só troca quando o executável é o comando (no começo ou depois do sudo)
  if not from or not (from == 1 or t.run:sub(1, from - 1) == "sudo ") then
    return t.run
  end
  return t.run:sub(1, from - 1) .. O.quote(path) .. t.run:sub(to + 1)
end

--- a ferramenta só mostra a ajuda e termina (não tem tela própria)
function M.only_help(t)
  return t.data == true or t.run:lower():match("%s%-+h[elp]*$") ~= nil or t.run:match("^man ") ~= nil
end

--- endereço do repositório oficial, para conferir o código
function M.repo_url(t)
  return "https://github.com/" .. t.repo
end

return M
