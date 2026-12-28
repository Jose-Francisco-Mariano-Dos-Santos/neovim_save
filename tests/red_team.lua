-- Red Team: ferramentas de pentest (lua/custom/red_team/). Confere que a lista
-- está coerente, que a instalação sai de fonte oficial e que o sistema é
-- respeitado (nem tudo existe no Windows). Roda sem plugins.
local H = ...
local ok, section = H.ok, H.section

local R = require("custom.red_team")

--- sistema de mentira, para testar sem depender do PC real
local function sys(opts)
  opts = opts or {}
  return {
    is_win = opts.win or false,
    is_mac = opts.mac or false,
    is_linux = not opts.win and not opts.mac,
    has = function(bin)
      return (opts.have or {})[bin] == true
    end,
  }
end

section("Red Team: o módulo e as funções existem")
ok(type(R.open) == "function", "open()")
ok(type(R.tools) == "table" and next(R.tools), "tem a lista de ferramentas")
ok(type(R.sections) == "table" and #R.sections > 0, "tem as seções")
ok(type(R.install_cmd) == "function" and type(R.status) == "function", "install_cmd() e status()")

section("Red Team: toda ferramenta está completa e num repositório do GitHub")
do
  local bad = {}
  for id, t in pairs(R.tools) do
    for _, campo in ipairs({ "bin", "name", "desc", "repo", "run" }) do
      if type(t[campo]) ~= "string" or t[campo] == "" then
        bad[#bad + 1] = id .. "." .. campo
      end
    end
    -- repo é "dono/projeto", sem espaço nem URL (o painel monta github.com/<repo>)
    if type(t.repo) == "string" and not t.repo:match("^[%w._-]+/[%w._-]+$") then
      bad[#bad + 1] = id .. ".repo=" .. tostring(t.repo)
    end
  end
  ok(#bad == 0, "bin/name/desc/repo/run preenchidos e repo no formato dono/projeto", table.concat(bad, " "))
end

section("Red Team: cada ferramenta aparece em exatamente uma seção")
do
  local seen, bad = {}, {}
  for _, sec in ipairs(R.sections) do
    ok(type(sec[1]) == "string" and type(sec[2]) == "table", "seção '" .. tostring(sec[1]) .. "' bem formada")
    for _, id in ipairs(sec[2]) do
      if not R.tools[id] then
        bad[#bad + 1] = id .. " (não existe)"
      elseif seen[id] then
        bad[#bad + 1] = id .. " (repetida)"
      end
      seen[id] = true
    end
  end
  for id in pairs(R.tools) do
    if not seen[id] then
      bad[#bad + 1] = id .. " (fora de toda seção)"
    end
  end
  ok(#bad == 0, "sem id solto, repetido ou inexistente", table.concat(bad, " "))
end

section("Red Team: instalação de fonte oficial, por sistema")
do
  -- no Linux toda ferramenta tem um caminho (gerenciador, go/cargo/pipx ou script)
  local lin = sys({ have = { ["apt-get"] = true } })
  local sem_linux = {}
  for id, t in pairs(R.tools) do
    local cmd = R.install_cmd(t, lin)
    if type(cmd) ~= "string" or cmd == "" then
      sem_linux[#sem_linux + 1] = id
    end
  end
  ok(#sem_linux == 0, "todas instaláveis no Linux", table.concat(sem_linux, " "))

  -- comandos usam só fontes confiáveis (nada de 'curl | bash' solto nem pipe para sh)
  local suspeito = {}
  for id, t in pairs(R.tools) do
    for _, s in ipairs({ sys(), sys({ have = { ["apt-get"] = true } }), sys({ mac = true }), sys({ win = true }) }) do
      local cmd = R.install_cmd(t, s)
      if cmd and (cmd:match("|%s*sh%f[%s]") or cmd:match("|%s*bash%f[%s]")) then
        suspeito[#suspeito + 1] = id
      end
      -- todo download vem de domínio oficial conhecido
      for url in (cmd or ""):gmatch("https?://([%w.-]+)") do
        local oficial = url:match("github%.com$") or url:match("githubusercontent%.com$") or url:match("rapid7%.com$")
        if not oficial then
          suspeito[#suspeito + 1] = id .. " baixa de " .. url
        end
      end
    end
  end
  ok(#suspeito == 0, "nenhum comando usa fonte não oficial ou 'curl | bash'", table.concat(suspeito, " "))

  -- No Windows, o que não tem choco/cargo/pipx fica como 'unsupported' (via WSL)
  local win = sys()
  win.is_win, win.is_linux = true, false
  ok(R.install_cmd(R.tools.naabu, win) == nil, "ferramenta só-Go não instala no Windows (vai pela WSL)")
  ok(R.install_cmd(R.tools.nmap, win):match("^choco "), "nmap no Windows usa o choco", R.install_cmd(R.tools.nmap, win))
end

section("Red Team: status reflete o que está instalado")
do
  local lin = sys({ have = { ["apt-get"] = true } })
  ok(R.status(R.tools.nmap, lin) == "missing", "sem o nmap: 'missing'")
  lin.has = function(b)
    return b == "nmap" or b == "apt-get"
  end
  ok(R.status(R.tools.nmap, lin) == "installed", "com o nmap no PATH: 'installed'")
  local win = sys()
  win.is_win, win.is_linux = true, false
  ok(R.status(R.tools.naabu, win) == "unsupported", "só-Go no Windows: 'unsupported'")
end

section("Red Team: o painel abre sem erro")
do
  local good, view = pcall(R.open)
  ok(good and view and vim.api.nvim_buf_is_valid(view.buf), "open() devolve uma janela", not good and view or nil)
  if good and view then
    local n, total = R.counts()
    ok(
      type(n) == "number" and type(total) == "number" and total >= n,
      "counts() conta as instaladas",
      n .. "/" .. total
    )
    view.close()
  end
end

section("Red Team: lint do modelo de dados")
do
  ok(#R.lint() == 0, "a lista está coerente (sem id solto, repetido ou incompleto)", table.concat(R.lint(), " | "))
end

section("Red Team: relatório e cobertura mínima de categorias")
do
  local linhas = R.report()
  ok(type(linhas) == "table" and linhas[1]:match("^# Red Team"), "report() tem o cabeçalho", linhas[1])
  -- precisa de pelo menos uma ferramenta por grande categoria (não encolher sem querer)
  local alvo = {
    ["Active Directory"] = "impacket",
    OSINT = "trufflehog",
    cripto = "cyberchef",
    ["pacotes"] = "tshark",
  }
  local faltando = {}
  for nome, id in pairs(alvo) do
    if not R.tools[id] then
      faltando[#faltando + 1] = nome .. " (" .. id .. ")"
    end
  end
  ok(#faltando == 0, "as categorias-chave têm ferramenta", table.concat(faltando, " "))
  -- a instalação do impacket/bloodhound/certipy sai do pipx ou pacote oficial
  local lin = sys({ have = { ["apt-get"] = true } })
  for _, id in ipairs({ "impacket", "bloodhound", "certipy", "trufflehog", "dalfox" }) do
    ok(type(R.install_cmd(R.tools[id], lin)) == "string", id .. " instala no Linux", id)
  end
end

section("Red Team: each() percorre tudo uma vez")
do
  local vistos = 0
  R.each(function(_, t, id)
    vistos = vistos + 1
    if not t then
      ok(false, "each não deu uma ferramenta para " .. id)
    end
  end)
  local _, total = R.counts()
  ok(vistos == total, "each() visita exatamente as ferramentas contadas", vistos .. " vs " .. total)
end
