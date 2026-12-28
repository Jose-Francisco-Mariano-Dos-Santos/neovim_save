-- DevCheck
local H = ...
local ok, section, wait, tmp, root, O, uv = H.ok, H.section, H.wait, H.tmp, H.root, H.O, vim.uv
---------------------------------------------------------------
section("DevCheck")
local DC = require("custom.manutencao.devcheck")
local st_ok, status = pcall(DC.status)
ok(st_ok and #status > 0, "verificação das ferramentas (" .. DC.os .. ")", status)
for _, os_name in ipairs({ "mac", "windows" }) do
  local saved = DC.os
  DC.os = os_name
  local pm = vim.tbl_filter(function(m)
    return m.os == os_name
  end, DC.managers)[1]
  local all = {}
  for _, g in ipairs(DC.groups) do
    vim.list_extend(all, g.tools)
  end
  local script = DC.install_script_other(all, pm)
  ok(script:find(os_name == "mac" and "brew install" or "winget install"), "script de instalação para " .. os_name)
  if os_name == "mac" then
    -- o bash 3.2 do macOS lê o script inteiro (sintaxe conferida com o bash daqui)
    local f = vim.fn.tempname() .. ".sh"
    vim.fn.writefile(vim.split(script, "\n"), f)
    local res = vim.fn.executable("bash") == 1 and vim.system({ "bash", "-n", f }, { text = true }):wait()
    ok(not res or res.code == 0, "macOS: o script gerado é bash válido", res and res.stderr)
  elseif O.is_win then
    -- no Windows de verdade: o PowerShell confere a sintaxe sem executar
    local f = vim.fn.tempname() .. ".ps1"
    local h = assert(io.open(f, "wb"))
    h:write(script)
    h:close()
    local res = vim
      .system({
        "powershell.exe",
        "-NoProfile",
        "-Command",
        ("$e=$null; [void][System.Management.Automation.Language.Parser]::ParseFile('%s',[ref]$null,[ref]$e); $e | %% { $_.Message }; exit $e.Count"):format(
          f
        ),
      }, { text = true })
      :wait()
    ok(res.code == 0, "Windows: o script gerado é PowerShell válido", res.stdout .. res.stderr)
  end
  DC.os = saved
end

section("DevCheck: dependências das placas (<leader>E) em cada sistema")
local placas
for _, g in ipairs(DC.groups) do
  if g.name:find("Placas", 1, true) then
    placas = g
  end
end
ok(placas ~= nil, "grupo das placas existe")
local function tool(label)
  for _, t in ipairs(placas and placas.tools or {}) do
    if (t.label or (type(t.bin) == "table" and t.bin[1] or t.bin)) == label then
      return t
    end
  end
end
local function manager(name)
  return vim.tbl_filter(function(m)
    return m.name == name
  end, DC.managers)[1]
end
--- o que o DevCheck faria com `tools` em outro sistema → script, manual
local function plan(os_name, pm_name, tools)
  local saved_os, saved_pm = DC.os, DC.manager
  DC.os = os_name
  DC.manager = function()
    return manager(pm_name)
  end
  local script, manual = DC.install_script(tools)
  DC.os, DC.manager = saved_os, saved_pm
  return script, table.concat(manual, " | ")
end
local pio, gbash, serial, link = tool("platformio"), tool("bash (Git)"), tool("grupo dialout"), tool("esp")
ok(pio and gbash and serial and link, "platformio, bash do Git, grupo da serial e o esp no terminal estão na lista")
if pio and gbash and serial and link then
  -- Linux (apt, dnf, pacman, zypper): sem pacote de sistema, vai pelo instalador próprio, sem sudo
  for _, pm in ipairs({ "apt", "dnf", "pacman", "zypper" }) do
    local script, manual = plan("linux", pm, { pio, link })
    ok(
      script:find('python3 -m venv "$HOME/.local/platformio"', 1, true)
        and script:find("install -q -U platformio", 1, true)
        and manual == "",
      "Linux/" .. pm .. ": platformio num ambiente próprio em ~/.local",
      script .. manual
    )
    ok(
      script:find('ln -sf "' .. DC.config_dir .. '/bin/esp" "$B/esp"', 1, true),
      "Linux/" .. pm .. ": link do esp para o bin/esp desta config",
      script
    )
  end
  local script, manual = plan("linux", "apt", { serial })
  ok(
    script:find("usermod -aG", 1, true) and script:find("dialout", 1, true) and script:find("uucp", 1, true),
    "Linux: grupo da porta serial (dialout, ou uucp no Arch)",
    script
  )
  script, manual = plan("mac", "brew", { pio, link })
  ok(script:find("formula platformio", 1, true), "macOS: platformio pelo Homebrew", script)
  ok(
    script:find('ln -sf "' .. DC.config_dir .. '/bin/esp" "$B/esp"', 1, true) and manual == "",
    "macOS: o link do esp na pasta do Homebrew, sem passo manual",
    manual
  )
  script, manual = plan("windows", "winget", { pio, gbash })
  ok(script:find("'Git.Git'", 1, true), "Windows: bash do Git pelo winget", script)
  ok(
    script:find("New-Venv 'platformio'", 1, true) and manual == "",
    "Windows: platformio num ambiente Python próprio, sem passo manual",
    manual
  )

  -- cada sistema só vê o que é dele
  local function visible(os_name)
    local saved_os = DC.os
    DC.os = os_name
    local names = {}
    for _, g in ipairs(DC.status()) do
      if g.name == placas.name then
        for _, it in ipairs(g.items) do
          names[#names + 1] = it.tool.label or (type(it.tool.bin) == "table" and it.tool.bin[1] or it.tool.bin)
        end
      end
    end
    DC.os = saved_os
    return table.concat(names, ",")
  end
  ok(
    visible("linux") == "platformio,grupo dialout,esp",
    "Linux vê: platformio, grupo da serial, esp",
    visible("linux")
  )
  ok(visible("mac") == "platformio,esp", "macOS vê: platformio, esp", visible("mac"))
  ok(visible("windows") == "platformio,bash (Git)", "Windows vê: platformio, bash do Git", visible("windows"))

  ok(
    vim.fn.filereadable(DC.config_dir .. "/bin/esp") == 1 and vim.fs.normalize(DC.config_dir) == vim.fs.normalize(root),
    "o bin/esp que o DevCheck liga existe nesta config",
    DC.config_dir
  )
  -- o DevCheck (que roda sem módulos) e o placas.lua procuram o bash do Git do mesmo jeito
  local Esp = require("custom.codigo.placas")
  if O.is_win then
    ok(
      (gbash.check() ~= nil) == (Esp.bash() ~= nil),
      "Windows: DevCheck e <leader>E concordam se há bash do Git",
      tostring(gbash.check()) .. " / " .. tostring(Esp.bash())
    )
    ok(gbash.check() == nil or #gbash.check() <= 13, "Windows: o nome achado cabe na coluna da lista", gbash.check())
  else
    ok(gbash.check() == nil and Esp.bash() == nil, "fora do Windows não se procura o bash do Git")
  end
  -- tudo o que o script chama fora o bash básico está em algum grupo do DevCheck
  local listed = {}
  for _, g in ipairs(DC.groups) do
    for _, t in ipairs(g.tools) do
      for _, b in ipairs(type(t.bin) == "table" and t.bin or { t.bin }) do
        listed[b] = true
      end
    end
  end
  ok(
    listed.pio and listed.python3 and listed.git,
    "o que o script esp usa (pio, python, git) é conferido pelo DevCheck"
  )
end

section("DevCheck: bibliotecas dos templates gráficos (raylib, OpenGL, Vulkan)")
local graficos
for _, g in ipairs(DC.groups) do
  if g.name:find("Gráficos", 1, true) then
    graficos = g
  end
end
ok(graficos ~= nil, "grupo dos gráficos existe")
if graficos then
  local function plan_g(os_name, pm_name)
    local saved_os, saved_pm = DC.os, DC.manager
    DC.os = os_name
    DC.manager = function()
      return vim.tbl_filter(function(m)
        return m.name == pm_name
      end, DC.managers)[1]
    end
    local tools = vim.tbl_filter(function(t)
      return not t.only or vim.tbl_contains(t.only, os_name)
    end, graficos.tools)
    local script, manual = DC.install_script(tools)
    DC.os, DC.manager = saved_os, saved_pm
    return script, table.concat(manual, " | ")
  end
  -- o container de tests/graficos.sh compila e roda os quatro templates: tudo o
  -- que ele instala de biblioteca tem de ser instalado também pelo DevCheck
  local apt = plan_g("linux", "apt")
  local docker = io.open(root .. "/tests/graficos/Dockerfile"):read("*a")
  local faltam = {}
  for pkg in docker:gmatch("[%w.+-]+") do
    if
      (pkg:match("^lib.+%-dev$") or pkg == "glslc" or pkg == "vulkan-validationlayers")
      and not apt:find(" " .. pkg, 1, true)
    then
      faltam[#faltam + 1] = pkg
    end
  end
  ok(
    #faltam == 0,
    "apt: o DevCheck instala toda biblioteca usada em tests/graficos/Dockerfile",
    table.concat(faltam, " ")
  )
  -- cada distribuição tem pacote para janela (GLFW + X11), Vulkan e validação
  for pm, pkgs in pairs({
    dnf = {
      "glfw-devel",
      "libX11-devel",
      "libXrandr-devel",
      "vulkan-loader-devel",
      "vulkan-validation-layers",
      "glslc",
    },
    pacman = { "glfw", "libx11", "libxrandr", "vulkan-headers", "vulkan-validation-layers", "shaderc" },
    zypper = {
      "libglfw-devel",
      "libX11-devel",
      "libXrandr-devel",
      "vulkan-devel",
      "vulkan-validationlayers",
      "shaderc",
    },
  }) do
    local script, manual = plan_g("linux", pm)
    local sem = vim.tbl_filter(function(p)
      return not script:find(" " .. p, 1, true)
    end, pkgs)
    ok(
      #sem == 0 and manual == "",
      "Linux/" .. pm .. ": janela, Vulkan e validação pelo gerenciador",
      table.concat(sem, " ") .. manual
    )
  end
  local brew = plan_g("mac", "brew")
  ok(
    brew:find("vulkan-headers", 1, true)
      and brew:find("molten-vk", 1, true)
      and brew:find("vulkan-validationlayers", 1, true)
      and brew:find("shaderc", 1, true),
    "macOS: Vulkan (MoltenVK), validação e glslc pelo Homebrew",
    brew
  )
  local win, win_manual = plan_g("windows", "winget")
  ok(
    select(2, win:gsub("'KhronosGroup.VulkanSDK'", "")) == 1 and win_manual == "",
    "Windows: o Vulkan SDK (uma vez só) traz cabeçalhos, validação, glslc e vulkaninfo",
    win .. win_manual
  )
end

section("DevCheck: engenharia reversa (<leader>B) e ferramentas opcionais")
local reverso
for _, g in ipairs(DC.groups) do
  if g.name:find("Engenharia reversa", 1, true) then
    reverso = g
  end
end
ok(reverso ~= nil, "grupo da engenharia reversa existe")
if reverso then
  local function plan_r(os_name, pm_name, tools)
    local saved_os, saved_pm = DC.os, DC.manager
    DC.os = os_name
    DC.manager = function()
      return vim.tbl_filter(function(m)
        return m.name == pm_name
      end, DC.managers)[1]
    end
    local script, manual = DC.install_script(vim.tbl_filter(function(t)
      return not t.only or vim.tbl_contains(t.only, os_name)
    end, tools))
    DC.os, DC.manager = saved_os, saved_pm
    return script, table.concat(manual, " | ")
  end
  local base = vim.tbl_filter(function(t)
    return not t.optional
  end, reverso.tools)
  local extra = vim.tbl_filter(function(t)
    return t.optional
  end, reverso.tools)
  local function names(list)
    return table.concat(
      vim.tbl_map(function(t)
        return t.label or (type(t.bin) == "table" and t.bin[1] or t.bin)
      end, list),
      ","
    )
  end
  ok(names(extra) == "ghidra,jadx,wabt,frida", "opcionais: ghidra, jadx, wabt e frida", names(extra))
  for pm, xxd in pairs({ apt = "xxd", dnf = "vim-common", pacman = "tinyxxd", zypper = "xxd" }) do
    local script, manual = plan_r("linux", pm, base)
    local sem = vim.tbl_filter(function(p)
      return not script:find(" " .. p, 1, true)
    end, { "binutils", "strace", "ltrace", "radare2", "patchelf", xxd })
    ok(
      #sem == 0 and manual == "",
      "Linux/" .. pm .. ": binutils, strace, ltrace, radare2, patchelf e xxd pelo gerenciador",
      table.concat(sem, " ") .. manual
    )
    -- apt: o Debian 13 não tem o pacote radare2, vai pelo .deb oficial
    ok(
      (pm == "apt") == (script:find("radareorg/radare2/releases", 1, true) ~= nil),
      "Linux/" .. pm .. ": radare2 pelo .deb oficial só no apt",
      script
    )
    ok(
      script:find("cfr.jar", 1, true) and script:find("gef.py", 1, true),
      "Linux/" .. pm .. ": CFR e GEF pelo instalador sem sudo"
    )
    ok(
      not script:find("ghidra", 1, true) and not script:find("jadx", 1, true),
      "Linux/" .. pm .. ": o que é opcional não entra"
    )
  end
  local opt = plan_r("linux", "apt", extra)
  ok(
    opt:find("NationalSecurityAgency/ghidra", 1, true)
      and opt:find("skylot/jadx", 1, true)
      and opt:find(" wabt", 1, true)
      and opt:find("frida-tools", 1, true),
    "opcionais têm instalador (Ghidra, jadx, wabt, Frida)",
    opt
  )
  local brew = plan_r("mac", "brew", reverso.tools)
  ok(
    brew:find("radare2", 1, true) and brew:find("cfr-decompiler", 1, true) and brew:find("cask ghidra", 1, true),
    "macOS: radare2, CFR e Ghidra pelo Homebrew",
    brew
  )
  local win, win_manual = plan_r("windows", "winget", reverso.tools)
  ok(
    win:find("radareorg.radare2", 1, true)
      and win:find("'BrechtSanders.WinLibs.POSIX.UCRT'", 1, true)
      and win_manual == "",
    "Windows: radare2 pelo winget; binutils com o WinLibs; nada manual",
    win .. win_manual
  )
  for _, it in ipairs({
    { "cfr", "cfr.jar" },
    { "jadx", "skylot/jadx" },
    { "ghidra", "GHIDRA_INSTALL_DIR" },
    { "wabt", "WebAssembly/wabt" },
    { "frida", "frida-tools" },
    { "xxd", "New-GitShim 'xxd'" },
    { "file", "New-GitShim 'file'" },
  }) do
    ok(win:find(it[2], 1, true), "Windows: " .. it[1] .. " pelo instalador próprio", it[2])
  end
  -- opcional que falta não conta como "faltando" (não entra no instalar tudo)
  local saved_found = DC.found
  DC.found = function()
    return nil
  end
  local missing, optional = {}, {}
  for _, g in ipairs(DC.status()) do
    if g.name == reverso.name then
      missing, optional = g.missing, g.optional
    end
  end
  DC.found = saved_found
  ok(#optional >= 3 and #vim.tbl_filter(function(t)
    return t.optional
  end, missing) == 0, "nada instalado: os opcionais ficam numa lista à parte", #missing .. " / " .. #optional)
  -- o DevCheck e o painel procuram o Ghidra nos mesmos lugares
  local ghidra = vim.tbl_filter(function(t)
    return t.label == "ghidra"
  end, reverso.tools)[1]
  ok(
    (ghidra.check() ~= nil) == (require("custom.reverso.descompilar").ghidra() ~= nil),
    "DevCheck e <leader>B concordam se há Ghidra"
  )
end

section("DevCheck: todo sistema instala sozinho (sem passo manual)")
-- o que já vem no próprio sistema não precisa de instalador
local builtin = {
  linux = { ["GitHub SSH"] = true },
  mac = { ["GitHub SSH"] = true, unzip = true, gzip = true, clipboard = true },
  windows = { ["GitHub SSH"] = true, tar = true },
}
local pm_of = { linux = "apt", mac = "brew", windows = "winget" }
for os_name, pm_name in pairs(pm_of) do
  local saved_os = DC.os
  DC.os = os_name
  local pm = vim.tbl_filter(function(m)
    return m.name == pm_name
  end, DC.managers)[1]
  local sem = {}
  for _, g in ipairs(DC.groups) do
    for _, t in ipairs(g.tools) do
      local name = t.label or (type(t.bin) == "table" and t.bin[1] or t.bin)
      if DC.visible(t) and not builtin[os_name][name] and not DC.pkg_for(t, pm) and not DC.script_for(t) then
        sem[#sem + 1] = name
      end
    end
  end
  DC.os = saved_os
  ok(#sem == 0, os_name .. ": toda ferramenta tem pacote ou instalador próprio", table.concat(sem, ", "))
end

section("DevCheck: nomes que mudam entre sistemas e falhas isoladas")
ok(
  DC.first("openjdk-21-jdk|default-jdk libgl1-mesa-dev|libgl-dev x") == "openjdk-21-jdk libgl1-mesa-dev x",
  "primeira alternativa de cada pacote (para copiar)"
)
do
  local saved_os, saved_pm = DC.os, DC.manager
  DC.os = "linux"
  for _, name in ipairs({ "apt", "dnf", "pacman", "zypper", "apk", "xbps" }) do
    DC.manager = function()
      return vim.tbl_filter(function(m)
        return m.name == name
      end, DC.managers)[1]
    end
    local all = {}
    for _, g in ipairs(DC.groups) do
      vim.list_extend(
        all,
        vim.tbl_filter(function(t)
          return DC.visible(t)
        end, g.tools)
      )
    end
    local script = DC.install_script(all)
    local f = vim.fn.tempname() .. ".sh"
    vim.fn.writefile(vim.split(script, "\n"), f)
    local res = vim.fn.executable("bash") == 1 and vim.system({ "bash", "-n", f }, { text = true }):wait()
    ok(not res or res.code == 0, "Linux/" .. name .. ": o script gerado é bash válido", res and res.stderr)
    ok(
      script:find("want 'java' ", 1, true) and script:find('FALHAS="$FALHAS $p"', 1, true),
      "Linux/" .. name .. ": confere cada pacote e segue se um falhar"
    )
    if name == "apt" then
      ok(
        script:find("openjdk-21-jdk,openjdk-25-jdk", 1, true),
        "apt: Java com nomes alternativos (21, 25, 17, default)"
      )
      ok(
        script:find("libaio1t64,libaio1", 1, true) and script:find("instantclient", 1, true),
        "apt: sqlplus pelo Instant Client com a libaio (nome novo ou antigo)"
      )
    end
  end
  DC.os, DC.manager = saved_os, saved_pm
end
do
  -- programa instalado numa pasta fora do PATH: achado e avisado
  local dir = tmp .. "/fora-do-path"
  vim.fn.mkdir(dir, "p")
  local exe = dir .. "/ferramenta-de-teste" .. (O.is_win and ".cmd" or "")
  vim.fn.writefile({ O.is_win and "@echo off" or "#!/bin/sh" }, exe)
  if not O.is_win then
    vim.uv.fs_chmod(exe, 493)
  end
  local saved = DC.extra_dirs
  DC.extra_dirs = function()
    return { dir }
  end
  local found, off = DC.found({ bin = "ferramenta-de-teste", why = "" })
  DC.extra_dirs = saved
  ok(
    found == "ferramenta-de-teste" and off == dir,
    "achada fora do PATH (e diz a pasta)",
    tostring(found) .. " " .. tostring(off)
  )
end
local Os = require("custom.base.sistema_operacional")
ok(vim.deep_equal(Os.extra_bin_dirs(), DC.extra_dirs()), "DevCheck e o PATH do Neovim usam as mesmas pastas extras")
do
  local saved = vim.env.PATH
  local added = Os.extend_path()
  local again = Os.extend_path()
  ok(#again == 0, "extend_path não repete pastas", table.concat(added, " "))
  vim.env.PATH = saved
end

section("DevCheck: o que só existe no Linux vai para o laboratório (container)")
for _, os_name in ipairs({ "mac", "windows" }) do
  local saved_os = DC.os
  DC.os = os_name
  local labs = {}
  for _, g in ipairs(DC.status()) do
    for _, it in ipairs(g.items) do
      if it.tool.lab then
        labs[#labs + 1] = it.tool.label or it.tool.bin
      end
    end
  end
  local pm = vim.tbl_filter(function(m)
    return m.os == os_name
  end, DC.managers)[1]
  local val = vim.tbl_filter(function(t)
    return t.bin == "valgrind"
  end, DC.groups[2].tools)[1]
  ok(
    table.concat(labs, ",") == "valgrind,strace,ltrace,gef",
    os_name .. ": valgrind, strace, ltrace e GEF aparecem (pelo lab)",
    table.concat(labs, ",")
  )
  ok(
    DC.pkg_for(val, pm) == (os_name == "mac" and "cask:docker-desktop" or "Docker.DockerDesktop"),
    os_name .. ": para o lab, instala o Docker"
  )
  DC.os = saved_os
end

section("DevCheck: regressões vistas no CI do Windows")
do
  local found, off = DC.found({
    check = function()
      return ("chrome.exe"):gsub("%.exe$", "")
    end,
    why = "",
  })
  ok(found == "chrome" and off == nil, "checagem que termina em gsub não vira 'achado em 1'", tostring(off))
  -- depois de instalar, o PATH da sessão só GANHA pastas (nada some)
  local saved = vim.env.PATH
  local before = vim.env.PATH
  DC.refresh_path(O.is_win and "C:\\Windows\\System32;C:\\pasta-nova-do-registro" or nil)
  ok(vim.startswith(vim.env.PATH, before), "refresh_path soma ao PATH, não troca", vim.env.PATH)
  if O.is_win then
    ok(vim.env.PATH:find("pasta-nova-do-registro", 1, true) ~= nil, "Windows: entra a pasta nova do registro")
  end
  vim.env.PATH = saved
end

H.section("Instalar: não remove pacote nem apaga a versão antiga antes da hora")
if not H.O.is_win and vim.fn.executable("bash") == 1 then
  local src = table.concat(vim.fn.readfile(H.root .. "/lua/custom/manutencao/devcheck.lua"), "\n")
  local bare = {}
  for _, f in ipairs(vim.fn.glob(H.root .. "/lua/custom/**/*.lua", false, true)) do
    if not f:find("laboratorio_linux", 1, true) then -- container descartável
      for _, l in ipairs(vim.fn.readfile(f)) do
        if l:find("sudo[^\n]*apt%-get[^\n]*install %-y") and not l:find("--no-remove", 1, true) then
          bare[#bare + 1] = vim.fs.basename(f) .. ": " .. vim.trim(l)
        end
      end
    end
  end
  H.ok(#bare == 0, "todo apt-get install -y leva --no-remove", table.concat(bare, "\n"))
  H.ok(not src:find('rm %-rf "%$HOME/%.local'), "nenhum instalador apaga a versão antiga antes de ter a nova")
  local body = src:match("\n(trocar%(%) {.-\n})")
  local dir = H.tmp .. "/trocar"
  local function run(prep)
    vim.fn.delete(dir, "rf")
    vim.fn.mkdir(dir .. "/velho", "p")
    vim.fn.writefile({ "1" }, dir .. "/velho/v")
    local r = vim.system({ "bash", "-c", "set -e\n" .. body .. "\ncd " .. dir .. "\n" .. prep }, { text = true }):wait()
    local v = vim.fn.filereadable(dir .. "/velho/v") == 1 and vim.fn.readfile(dir .. "/velho/v")[1] or nil
    return r.code, v, vim.fn.glob(dir .. "/velho.*") == ""
  end
  local code, v, clean = run("mkdir novo; echo 2 > novo/v; trocar novo velho")
  H.ok(code == 0 and v == "2" and clean, "troca pela nova e limpa")
  code, v = run("trocar nao-existe velho")
  H.ok(code ~= 0 and v == "1", "a nova não veio: a antiga continua")
  code, v = run("mv velho velho.antigo; trocar nao-existe velho")
  H.ok(v == "1", "queda no meio da última vez: a antiga é recuperada")
end

H.section("DevCheck: download que falha não vira 'pronto' nem estraga o que já havia")
if not H.O.is_win and vim.fn.executable("bash") == 1 then
  local DC = require("custom.manutencao.devcheck")
  local base = H.tmp .. "/sem-rede"
  vim.fn.mkdir(base .. "/bin", "p")
  vim.fn.writefile({ "#!/bin/sh", "echo sem rede >&2", "exit 6" }, base .. "/bin/curl")
  vim.uv.fs_chmod(base .. "/bin/curl", 493)
  local saved_os = DC.os
  DC.os = "linux"
  local tools = {}
  for _, g in ipairs(DC.groups) do
    for _, t in ipairs(g.tools) do
      tools[t.label or (type(t.bin) == "table" and t.bin[1] or t.bin)] = t
    end
  end
  for _, name in ipairs({ "julia", "cargo", "oci", "tailscale", "chisel" }) do
    local home = base .. "/home-" .. name
    vim.fn.mkdir(home .. "/.local/bin", "p")
    vim.fn.writefile({ "antigo" }, home .. "/.local/bin/chisel")
    local script = DC.install_script({ tools[name] })
    local r = vim
      .system({ "bash", "-c", script }, { text = true, env = { HOME = home, PATH = base .. "/bin:" .. vim.env.PATH } })
      :wait()
    H.ok(
      r.stdout:find("mas falhou: " .. name, 1, true) and not r.stdout:find("==> pronto", 1, true),
      name .. " sem rede: diz que falhou",
      r.stdout .. r.stderr
    )
    local left = vim.fn.readdir(home .. "/.local/bin")
    H.ok(
      vim.deep_equal(left, { "chisel" }) and vim.fn.readfile(home .. "/.local/bin/chisel")[1] == "antigo",
      name .. " sem rede: sem link quebrado, e o programa antigo continua",
      table.concat(left, " ")
    )
  end
  local script, manual = DC.install_script({ tools["GitHub SSH"] })
  H.ok(script == "" and #manual == 1, "só um aviso: não há script para rodar", script)
  DC.os = saved_os
end

H.section("DevCheck: porta 22 bloqueada não trava a janela nem vira 'instalar'")
do
  local DC = require("custom.manutencao.devcheck")
  local saved = DC.groups
  local answer
  DC.groups = {
    {
      name = "Rede",
      tools = {
        {
          label = "GitHub SSH",
          why = "git push",
          notice = "use a 443",
          check = function()
            error("a janela não pode esperar por esta checagem")
          end,
          check_later = function(cb)
            answer = cb
          end,
        },
      },
    },
  }
  local buf = vim.api.nvim_create_buf(false, true)
  local function shown()
    return table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
  end
  local good, err = pcall(H.with, _G, {
    Snacks = {
      win = function(o)
        vim.api.nvim_buf_set_lines(buf, 0, -1, false, o.text)
        return { buf = buf, close = function() end }
      end,
    },
  }, DC.open)
  H.ok(good and shown():find("verificando", 1, true), "abre na hora, com 'verificando'", err or shown())
  if answer then
    answer(nil)
    H.wait(function()
      return not shown():find("verificando", 1, true)
    end)
  end
  H.ok(
    shown():find("✗ GitHub SSH", 1, true) and shown():find("use a 443", 1, true),
    "depois mostra o resultado",
    shown()
  )
  DC.groups[1].tools[1].check = function() end
  local st = DC.status()
  H.ok(#st[1].missing == 0 and #st[1].items == 1, "bloqueada: aparece como ✗, mas não entra no que instalar")
  DC.groups = saved
end
