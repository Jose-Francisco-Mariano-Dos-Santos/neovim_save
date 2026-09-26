-- Templates de projeto
local H = ...
local ok, section, wait, tmp, root, O, uv = H.ok, H.section, H.wait, H.tmp, H.root, H.O, vim.uv
---------------------------------------------------------------
section("Templates e deploy (geração)")
local T = require("custom.projetos.templates")
vim.fn.input = function()
  return "demo"
end
require("custom.projetos.uteis").run_async = function() end
local f = io.open(root .. "/templates/cpp/projeto-cmake.tree")
local created = T.process_structure(f:read("*a"), tmp .. "/tpl")
f:close()
ok(
  created and #created >= 3 and uv.fs_stat(tmp .. "/tpl/demo/CMakeLists.txt"),
  "template de projeto (.tree)",
  created and #created
)
