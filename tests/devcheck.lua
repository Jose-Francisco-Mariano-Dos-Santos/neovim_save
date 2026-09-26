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
