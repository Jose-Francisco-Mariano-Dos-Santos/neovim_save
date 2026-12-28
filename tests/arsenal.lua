-- Arsenal: ferramentas de segurança dos dois times (lua/custom/arsenal/). Confere
-- que os catálogos estão coerentes, que a instalação sai de fonte oficial, que o
-- sistema é respeitado (nem tudo existe no Windows) e que o painel funciona.
-- Roda sem plugins e não instala nada.
local H = ...
local ok, section = H.ok, H.section

local Painel = require("custom.arsenal")
local Catalogo = require("custom.arsenal.catalogo")
local Instalacao = require("custom.arsenal.instalacao")
local Relatorio = require("custom.arsenal.relatorio")
local O = require("custom.base.sistema_operacional")
local red, blue = Catalogo.get("red_team"), Catalogo.get("blue_team")

--- sistema de mentira, para testar sem depender do PC real
--- opts: win/mac, have = { programa = true }, apt = { pacote = true } (nil = todos)
local function sys(opts)
  opts = opts or {}
  return {
    is_win = opts.win or false,
    is_mac = opts.mac or false,
    is_linux = not opts.win and not opts.mac,
    has = function(bin)
      return (opts.have or {})[bin] == true
    end,
    apt_has = opts.apt and function(name)
      return opts.apt[name] == true
    end,
  }
end
local debian = sys({ have = { ["apt-get"] = true } })

for _, id in ipairs(Catalogo.teams) do
  local team = Catalogo.get(id)
  section(team.title .. ": o catálogo está coerente")
  ok(team.id == id and team.title and team.key and team.notice, "tem id, título, tecla e aviso")
  ok(#Catalogo.lint(team) == 0, "sem id solto, repetido ou incompleto", table.concat(Catalogo.lint(team), " | "))
  local seen = 0
  Catalogo.each(team, function()
    seen = seen + 1
  end)
  local have, total, by_section = Relatorio.counts(team)
  ok(seen == total and total == vim.tbl_count(team.tools), "each() e counts() passam por todas", seen .. "/" .. total)
  local sum = 0
  for _, s in pairs(by_section) do
    sum = sum + s.have
  end
  ok(sum == have, "a contagem por categoria soma o total", sum .. " vs " .. have)

  section(team.title .. ": instalação só de fonte oficial")
  local no_linux, suspect = {}, {}
  for name, t in pairs(team.tools) do
    if not t.web and not Instalacao.install_cmd(t, debian) then
      no_linux[#no_linux + 1] = name
    end
    for _, s in ipairs({ debian, sys(), sys({ mac = true }), sys({ win = true }) }) do
      for _, o in ipairs(Instalacao.options(t, s)) do
        if o.cmd:match("|%s*sh%f[%s%z]") or o.cmd:match("|%s*bash%f[%s%z]") then
          suspect[#suspect + 1] = name .. " (curl | sh)"
        end
        for url in o.cmd:gmatch("https?://([%w.-]+)") do
          if url ~= "github.com" and url ~= "raw.githubusercontent.com" then
            suspect[#suspect + 1] = name .. " baixa de " .. url
          end
        end
      end
    end
  end
  ok(#no_linux == 0, "todas têm caminho no Linux", table.concat(no_linux, " "))
  ok(#suspect == 0, "nenhum 'curl | sh' nem domínio desconhecido", table.concat(suspect, " "))

  section(team.title .. ": relatório")
  local lines = Relatorio.report(team)
  ok(lines[1]:find("# " .. team.title, 1, true) == 1, "cabeçalho com o nome do time", lines[1])
  ok(#vim.tbl_filter(function(l)
    return l:match("^%- %[")
  end, lines) == total, "uma linha por ferramenta")
end

section("Arsenal: a escolha do jeito de instalar")
do
  local tool = { bin = "x", apt = "x", go = "exemplo.com/x", brew = "x", choco = "x" }
  local both = { ["apt-get"] = true, go = true }
  ok(Instalacao.install_cmd(tool, sys({ have = both })):match("^sudo apt%-get"), "com o pacote na distribuição: apt")
  ok(
    Instalacao.install_cmd(tool, sys({ have = both, apt = {} })) == "go install exemplo.com/x@latest",
    "sem o pacote na distribuição (Debian × Kali): vai para o próximo caminho"
  )
  local o = Instalacao.options({ bin = "x", cargo = "x", pipx = "x" }, sys({ have = { pipx = true } }))
  ok(o[1].method == "pipx" and o[1].ready and not o[2].ready, "prefere o que já dá para usar neste PC")
  local two = { bin = "x", apt = { "nome-kali", "nome-debian" } }
  local cmd = Instalacao.install_cmd(two, sys({ have = both, apt = { ["nome-debian"] = true } }))
  ok(cmd and cmd:match("nome%-debian$"), "nome do pacote muda com a distribuição", cmd)
  local win = sys({ win = true })
  ok(Instalacao.install_cmd(red.tools.naabu, win) == nil, "só-Go no Windows: vai pela WSL")
  ok(Instalacao.status(red.tools.naabu, win) == "unsupported", "e o estado é 'unsupported'")
  ok(Instalacao.install_cmd(red.tools.nmap, win):match("^choco "), "nmap no Windows usa o choco")
end

section("Arsenal: o estado diz a verdade")
do
  ok(Instalacao.status(red.tools.nmap, debian) == "missing", "sem o nmap: 'missing'")
  ok(Instalacao.status(red.tools.nmap, sys({ have = { nmap = true } })) == "installed", "com o nmap: 'installed'")
  ok(Instalacao.status(red.tools.cyberchef) == "installed", "ferramenta web está sempre pronta")
  local all = sys({ have = { ["apt-get"] = true, x = true } })
  local data = { data = true, bin = "x", apt = "x", paths = { vim.fn.tempname() } }
  ok(Instalacao.status(data, all) == "missing", "pacote de dados sem a pasta: 'missing'")
  data.paths = { vim.fn.getcwd() }
  ok(Instalacao.status(data, all) == "installed", "pacote de dados com a pasta: 'installed'")
end

if not O.is_win then
  section("Arsenal: executável homônimo e caminho completo")
  local a, b = H.tmp .. "/arsenal-a", H.tmp .. "/arsenal-b"
  vim.fn.mkdir(a, "p")
  vim.fn.mkdir(b, "p")
  local function program(path, head)
    local f = assert(io.open(path, "wb"))
    f:write(head)
    f:close()
    assert(vim.uv.fs_chmod(path, 493)) -- 0755
  end
  program(a .. "/ferramenta-x", "#!/usr/bin/python3\n")
  local path = vim.env.PATH
  vim.env.PATH = a .. ":" .. b .. ":" .. path
  local tool = { bin = "ferramenta-x", run = "ferramenta-x -h", native = true }
  ok(Instalacao.find(tool) == nil, "script com o mesmo nome não conta como instalada")
  program(b .. "/ferramenta-x", "\127ELF")
  ok(Instalacao.find(tool) == b .. "/ferramenta-x", "acha a compilada, mais adiante no PATH")
  ok(Instalacao.run_cmd(tool) == "'" .. b .. "/ferramenta-x' -h", "abre a certa", Instalacao.run_cmd(tool))
  local other = { bin = "nome-kali-x", alt = { "ferramenta-x" }, run = "sudo nome-kali-x -h" }
  ok(
    Instalacao.run_cmd(other) == "sudo '" .. a .. "/ferramenta-x' -h",
    "outro nome de executável, com sudo",
    Instalacao.run_cmd(other)
  )
  vim.env.PATH = path
end
ok(
  Instalacao.only_help({ run = "nmap --help" }) and Instalacao.only_help({ run = "x -h" }),
  "ajuda: deixa o shell aberto"
)
ok(not Instalacao.only_help({ run = "termshark" }), "tela própria: não deixa shell sobrando")

section("Arsenal: o painel")
do
  local function press(keys)
    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(keys, true, false, true), "xt", false)
  end
  local function text()
    return table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n")
  end
  Painel.open("red_team")
  ok(text():find("Nmap", 1, true), "abre no Red Team")
  press("f")
  press("f")
  ok(text():find("Mostrando só as que faltam", 1, true) and not text():find("\n  ✓  ", 1, true), "f filtra")
  press("<Tab>")
  ok(text():find("Lynis", 1, true) and not text():find("Nmap", 1, true), "<Tab> troca para o Blue Team")
  press("<Tab>")
  ok(text():find("Nmap", 1, true), "<Tab> de novo volta")
  press("R")
  ok(text():find("# Red Team", 1, true) == 1, "R abre o relatório")
  press("q")

  -- instalar mostra a prévia do comando, sem rodar nada
  local options = Instalacao.options
  Instalacao.options = function()
    return {
      { cmd = "comando-um", needs = "um", method = "apt", ready = true },
      { cmd = "comando-dois", needs = "dois", method = "go", ready = false },
    }
  end
  local view = Painel.open("blue_team")
  local first = view.item()
  press("]")
  ok(view.item() and view.item() ~= first, "] vai para a categoria seguinte")
  press("[")
  ok(view.item() == first, "[ volta")
  press("i")
  ok(text():find("\ncomando-um", 1, true), "i mostra o comando antes de rodar")
  ok(text():find("# Outro caminho: comando-dois", 1, true), "e os outros caminhos, como comentário")
  press("q")
  Instalacao.options = options
  view.close()
  ok(blue.key ~= red.key, "cada time tem a sua tecla")
end
