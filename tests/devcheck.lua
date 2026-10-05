-- DevCheck
local H = ...
local ok, section, wait, tmp, root, O, uv = H.ok, H.section, H.wait, H.tmp, H.root, H.O, vim.uv
---------------------------------------------------------------
section("DevCheck")
local DC = require("custom.devcheck")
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
      script:find('python3 -m venv "$HOME/.local/platformio"', 1, true) and script:find("install -q -U platformio", 1, true) and manual == "",
      "Linux/" .. pm .. ": platformio num ambiente próprio em ~/.local",
      script .. manual
    )
    ok(script:find('ln -sf "' .. DC.config_dir .. '/bin/esp" "$B/esp"', 1, true), "Linux/" .. pm .. ": link do esp para o bin/esp desta config", script)
  end
  local script, manual = plan("linux", "apt", { serial })
  ok(script:find("usermod -aG", 1, true) and script:find("dialout", 1, true) and script:find("uucp", 1, true), "Linux: grupo da porta serial (dialout, ou uucp no Arch)", script)
  script, manual = plan("mac", "brew", { pio, link })
  ok(script:find("brew install platformio", 1, true), "macOS: platformio pelo Homebrew", script)
  ok(manual:find("ln -sf", 1, true) and manual:find("/bin/esp", 1, true), "macOS: o link do esp aparece como passo manual", manual)
  script, manual = plan("windows", "winget", { pio, gbash })
  ok(script:find("--id Git.Git", 1, true), "Windows: bash do Git pelo winget", script)
  ok(manual:find("pip install --user platformio", 1, true), "Windows: platformio com a instrução do pip", manual)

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
  ok(visible("linux") == "platformio,grupo dialout,esp", "Linux vê: platformio, grupo da serial, esp", visible("linux"))
  ok(visible("mac") == "platformio,esp", "macOS vê: platformio, esp", visible("mac"))
  ok(visible("windows") == "platformio,bash (Git)", "Windows vê: platformio, bash do Git", visible("windows"))

  ok(vim.fn.filereadable(DC.config_dir .. "/bin/esp") == 1 and vim.fs.normalize(DC.config_dir) == vim.fs.normalize(root), "o bin/esp que o DevCheck liga existe nesta config", DC.config_dir)
  -- o DevCheck (que roda sem módulos) e o esp.lua procuram o bash do Git do mesmo jeito
  local Esp = require("custom.codigo.esp")
  if O.is_win then
    ok((gbash.check() ~= nil) == (Esp.bash() ~= nil), "Windows: DevCheck e <leader>E concordam se há bash do Git", tostring(gbash.check()) .. " / " .. tostring(Esp.bash()))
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
  ok(listed.pio and listed.python3 and listed.git, "o que o script esp usa (pio, python, git) é conferido pelo DevCheck")
end
