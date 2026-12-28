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

--- monta as linhas: resumo, aviso do time e as ferramentas de cada categoria
local function render(team, filter, set)
  local lines, items, hl = {}, {}, {}
  local function add(line, group, item)
    lines[#lines + 1] = line
    items[#lines] = item -- só as ferramentas são selecionáveis
    if group then
      hl[#hl + 1] = { #lines - 1, group }
    end
  end

  local name_width = 0
  Catalogo.each(team, function(_, t)
    name_width = math.max(name_width, #t.name)
  end)
  local row = "  %s  %-" .. name_width .. "s  %s"

  local have, total, by_section = Relatorio.counts(team)
  local none = O.is_win and "só pela WSL" or "sem pacote aqui"
  add(("  %d de %d prontas   ·   ✓ pronta   ○ dá para instalar   ◌ %s"):format(have, total, none))
  add("  " .. team.notice, "Comment")
  if filter.only then
    add("  Mostrando " .. filter.label .. " (f muda).", "Comment")
  end

  local current
  Catalogo.each(team, function(section, t)
    local st = Instalacao.status(t)
    if filter.only and st ~= filter.only then
      return
    end
    if section ~= current then
      current = section
      local s = by_section[section]
      add("")
      add(("  %s  %d/%d"):format(section, s.have, s.total), "Title")
    end
    add(row:format(SIGN[st], t.name, t.desc), GROUP[st], t)
  end)
  set(lines, items, hl)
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
  return Lista.view({
    title = team.title .. " · ferramentas",
    width = 100,
    fit = true,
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
    footer = { "<CR> abrir", "i instalar", "g código", "f filtrar", "<Tab> " .. other.title, "? teclas" },
  })
end

--- Comandos :RedTeam e :BlueTeam: sem argumento abre o painel; "report", o relatório.
function M.command(id, arg)
  if arg == "report" then
    return Relatorio.show(Catalogo.get(id))
  end
  return M.open(id)
end

return M
