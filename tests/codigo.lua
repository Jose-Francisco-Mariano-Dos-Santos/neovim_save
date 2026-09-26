-- Código: C++ e CMake
local H = ...
local ok, section, wait, tmp, root, O, uv = H.ok, H.section, H.wait, H.tmp, H.root, H.O, vim.uv
---------------------------------------------------------------
section("C++ e CMake (funções puras)")
local CM = require("custom.codigo.cmake")
ok(
  vim.deep_equal(CM.split_args([[a "b c" 'd e' f\ g ""]]), { "a", "b c", "d e", "f g", "" }),
  "argumentos com aspas (debug = shell)",
  vim.inspect(CM.split_args([[a "b c" 'd e' f\ g ""]]))
)
local CPP = require("custom.codigo.cpp")
ok(
  CPP.param_shape({ "int a", "const std::string& nome = x" }) == CPP.param_shape({ "int", "const std::string &s" }),
  "mesma assinatura com nomes diferentes"
)
ok(CPP.param_shape({ "int a" }) ~= CPP.param_shape({ "double a" }), "sobrecarga int × double é diferente")
