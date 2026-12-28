------------------------------------------------------------------
-- ARSENAL: o painel das ferramentas de segurança. O mesmo painel serve ao Red
-- Team (atacar com autorização) e ao Blue Team (defender); <Tab> troca de time.
-- Mostra o que já está neste PC, abre, e instala o que falta sempre com prévia
-- do comando. Este arquivo é só a tela e as teclas:
--
--   catalogo.lua     os times e os campos de cada ferramenta
--   red_team.lua     ferramentas de ataque  (só dados)
--   blue_team.lua    ferramentas de defesa  (só dados)
--   instalacao.lua   estado de cada uma e o comando oficial, por sistema
--   relatorio.lua    contagem e relatório em markdown
--
--   :RedTeam  · <leader>H   M.open("red_team")
--   :BlueTeam · <leader>A   M.open("blue_team")
------------------------------------------------------------------
local M = {}
local O = require("custom.base.sistema_operacional") -- Linux / macOS / Windows
local Lista = require("custom.base.janela_de_lista")
local Exec = require("custom.servidores.executar_com_previa")
local Catalogo = require("custom.arsenal.catalogo")
local Instalacao = require("custom.arsenal.instalacao")
local Relatorio = require("custom.arsenal.relatorio")
local notify = require("custom.base.avisos_e_perguntas").notifier("Arsenal")

local SIGN = { installed = "✓", missing = "○", unsupported = "◌" }
-- a cor de cada time (com outro tema, valem as cores de erro e de informação)
vim.api.nvim_set_hl(0, "ArsenalRed", { link = "DiagnosticError", default = true })
vim.api.nvim_set_hl(0, "ArsenalBlue", { link = "DiagnosticInfo", default = true })
local GROUP = { installed = "DiagnosticOk", missing = "DiagnosticWarn", unsupported = "Comment" }

-- tecla "f": o que a lista mostra, em rodízio
local FILTERS = {
  { label = "todas" },
  { label = "só prontas", only = "installed" },
  { label = "só as que faltam", only = "missing" },
}

------------------------------------------------------------------
-- Ações das teclas: recebem a ferramenta sob o cursor e a janela
------------------------------------------------------------------

local function do_install(t, view)
  if t.web then
    return notify(t.name .. " abre no navegador: não precisa instalar (<CR> abre).")
  end
  O.apt_wait()
  local options = Instalacao.options(t)
  local chosen = options[1]
  if not chosen then
    local how = O.is_win and "não tem instalação direta no Windows: use pela WSL (Linux)."
      or "não tem pacote para este sistema. Veja como instalar no repositório (tecla g)."
    return notify(t.name .. " " .. how, vim.log.levels.WARN)
  end
  local note = { "Fonte oficial: " .. Instalacao.repo_url(t) }
  if not chosen.ready then
    note[#note + 1] = "Precisa de '" .. chosen.needs .. "' instalado antes (não encontrei no PATH)."
  end
  if t.note then
    note[#note + 1] = t.note
  end
  for i = 2, #options do
    note[#note + 1] = "Outro caminho: " .. options[i].cmd
  end
  local title = "Instalar " .. t.name
  Exec.confirm_run(
    nil,
    title,
    chosen.cmd,
    Exec.finished(title, function()
      if vim.api.nvim_buf_is_valid(view.buf) then
        view.refresh()
      end
    end),
    note,
    { admin = chosen.method == "choco" } -- o Chocolatey só instala como administrador
  )
end

local function do_launch(t, view)
  if Instalacao.status(t) ~= "installed" then
    return do_install(t, view)
  end
  if t.web then
    return vim.ui.open(t.run)
  end
  view.close()
  local cmd = Instalacao.run_cmd(t)
  -- sem tela própria: mostra a ajuda e deixa o shell aberto para usar a ferramenta
  Exec.terminal(Instalacao.only_help(t) and O.shell_and_stay(cmd) or O.shell(cmd), t.name)
end

local function do_copy(t)
  O.apt_wait()
  local cmd = Instalacao.install_cmd(t)
  if not cmd then
    return notify("Sem instalação direta aqui (veja o repositório com g).", vim.log.levels.WARN)
  end
  vim.fn.setreg("+", cmd)
  notify("Comando copiado: " .. cmd)
end

local function do_repo(t)
  vim.ui.open(Instalacao.repo_url(t))
end

--- tecla que age na ferramenta sob o cursor (nos títulos não faz nada)
local function on(fn)
  return function(t, view)
    if t then
      fn(t, view)
    end
  end
end

--- tecla que fecha o painel e abre outra tela
local function leave(fn)
  return function(_, view)
    view.close()
    fn()
  end
end

------------------------------------------------------------------
-- A tela
------------------------------------------------------------------

local BAR = 16 -- blocos da barra de progresso

--- a primeira linha: os times como abas (o aberto em cor) e quanto já está pronto
local function header(team, have, total)
  local line, parts = " ", {}
  local function put(text, group)
    parts[#parts + 1] = { #line, #line + #text, group }
    line = line .. text
  end
  for i, id in ipairs(Catalogo.teams) do
    local t = Catalogo.get(id)
    put(i > 1 and " │" or "", "PainelRegua")
    put(" " .. t.title, id == team.id and team.accent or "PainelApagado")
  end
  local full = have > 0 and math.max(1, math.floor(have / total * BAR)) or 0
  put("      ", "PainelTexto")
  put(("━"):rep(full), "PainelOk")
  put(("━"):rep(BAR - full), "PainelRegua")
  put(("  %d de %d prontas"):format(have, total), "PainelNome")
  return line, parts
end

--- a legenda dos sinais, com a cor de cada um
local function legend()
  local line, parts = "  ", {}
  for _, l in ipairs({
    { SIGN.installed, "pronta", "PainelOk" },
    { SIGN.missing, "dá para instalar", "PainelAviso" },
    { SIGN.unsupported, O.is_win and "só pela WSL" or "sem pacote aqui", "PainelApagado" },
  }) do
    parts[#parts + 1] = { #line, #line + #l[1], l[3] }
    parts[#parts + 1] = { #line + #l[1], #line + #l[1] + #l[2] + 1, "PainelApagado" }
    line = line .. l[1] .. " " .. l[2] .. "    "
  end
  return line, parts
end

--- monta as linhas: abas, aviso do time, legenda e as ferramentas de cada categoria
local function render(team, filter, set)
  local lines, items, hl = {}, {}, {}
  local function add(line, mark, item)
    lines[#lines + 1] = line
    items[#lines] = item -- só as ferramentas são selecionáveis
    if mark then
      mark[1] = #lines - 1
      hl[#hl + 1] = mark
    end
  end

  local name_width = 0
  Catalogo.each(team, function(_, t)
    name_width = math.max(name_width, #t.name)
  end)
  local row = "  %s  %-" .. name_width .. "s  %s"

  local have, total, by_section, states = Relatorio.counts(team)
  local line, parts = header(team, have, total)
  add(line, { partes = parts })
  add("  " .. team.notice, { nil, "Comment" })
  line, parts = legend()
  add(line, { partes = parts })
  if filter.only then
    add("  Mostrando " .. filter.label .. " (f muda).", { nil, "Comment" })
  end

  local current
  Catalogo.each(team, function(section, t)
    local st = states[t]
    if filter.only and st ~= filter.only then
      return
    end
    if section ~= current then
      current = section
      local s = by_section[section]
      add("")
      add("  " .. section, { nil, "Title", direita = ("%d/%d"):format(s.have, s.total) })
    end
    local text = row:format(SIGN[st], t.name, t.desc)
    local name_at = 4 + #SIGN[st]
    local mark = { nil, GROUP[st] }
    if st ~= "unsupported" then -- nome em destaque; a descrição, mais discreta
      mark.partes = {
        { name_at, name_at + name_width, "PainelNome" },
        { name_at + name_width, #text, "PainelApagado" },
      }
    end
    add(text, mark, t)
  end)
  set(lines, items, hl)
end

--- na linha do cursor: por onde a ferramenta será instalada
local function hint(t)
  if t.web then
    return "navegador"
  end
  if Instalacao.status(t) == "missing" then
    local o = Instalacao.options(t)[1]
    return (o.method == "script" and "instalador do projeto" or o.method)
      .. (o.ready and "" or " (falta " .. o.needs .. ")")
  end
end

--- o time seguinte, em rodízio
local function next_team(id)
  for i, other in ipairs(Catalogo.teams) do
    if other == id then
      return Catalogo.teams[i % #Catalogo.teams + 1]
    end
  end
end

--- Abre o painel de um time.
---@param id? "red_team"|"blue_team" (padrão: red_team)
function M.open(id)
  local team = Catalogo.get(id or "red_team")
  local other = Catalogo.get(next_team(team.id))
  local filter = 1
  local view
  -- a lista do apt chega depois: a janela abre na hora e se corrige sozinha
  O.apt_preload(function()
    if view and vim.api.nvim_buf_is_valid(view.buf) then
      view.refresh()
    end
  end)
  view = Lista.view({
    title = team.title .. " · ferramentas",
    width = 100,
    fit = true,
    accent = team.accent,
    hint = hint,
    render = function(set)
      render(team, FILTERS[filter], set)
    end,
    keys = {
      { "<CR>", on(do_launch), "abrir (ou instalar se faltar)" },
      { "i", on(do_install), "instalar de fonte oficial" },
      { "y", on(do_copy), "copiar o comando de instalação" },
      { "g", on(do_repo), "ver o código (repositório)" },
      {
        "f",
        function(_, view)
          filter = filter % #FILTERS + 1
          view.refresh()
        end,
        "filtrar: todas, só prontas, só as que faltam",
      },
      {
        "<Tab>",
        leave(function()
          M.open(other.id)
        end),
        "trocar para " .. other.title,
      },
      {
        "R",
        leave(function()
          Relatorio.show(team)
        end),
        "relatório do que está pronto",
      },
      {
        "t",
        leave(function()
          Exec.terminal(nil, "Terminal · " .. team.title)
        end),
        "abrir um terminal",
      },
    },
    footer = { "<CR> abrir", "i instalar", "f filtrar", "<Tab> " .. other.title, "? teclas" },
  })
  return view
end

--- Comandos :RedTeam e :BlueTeam: sem argumento abre o painel; "report", o relatório.
function M.command(id, arg)
  if arg == "report" then
    return Relatorio.show(Catalogo.get(id))
  end
  return M.open(id)
end

return M
