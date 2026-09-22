-- CMake sem plugin: lua/custom/cmake.lua (substitui o cmake-tools.nvim,
-- desativado em lua/plugins/disable.lua). O extra lang.cmake continua ativo
-- para o LSP (neocmakelsp) e o treesitter do CMakeLists.txt.
local function cmake(key, fn, desc)
  return {
    "<leader>m" .. key,
    function()
      require("custom.cmake")[fn]()
    end,
    desc = desc,
  }
end

local function runner(key, fn, desc)
  return {
    "<leader>m" .. key,
    function()
      require("custom.runner")[fn]()
    end,
    desc = desc,
  }
end

return {
  {
    "folke/which-key.nvim",
    opts = { spec = { { "<leader>m", group = "+CMake", cond = vim.fn.executable("cmake") == 1 } } },
  },
  {
    "folke/snacks.nvim",
    keys = {
      cmake("g", "configure", "Configurar (Generate)"),
      cmake("G", "reset", "Apagar build/ e Configurar do Zero"),
      cmake("b", "build", "Compilar Tudo"),
      cmake("r", "run", "Compilar e Executar Alvo"),
      cmake("d", "debug", "Depurar Alvo (codelldb)"),
      cmake("t", "test", "Testes (CTest)"),
      cmake("s", "select_target", "Escolher Alvo (executável)"),
      cmake("B", "select_build_type", "Tipo de Build (Debug/Release...)"),
      cmake("k", "select_kit", "Kit (compilador: g++, clang++...)"),
      cmake("p", "select_preset", "Preset (CMakePresets.json)"),
      cmake("a", "set_args", "Argumentos do Programa"),
      cmake("C", "clean", "Limpar (clean)"),
      cmake("i", "info", "Info do Projeto (tipo, alvo, núcleos)"),
      runner("R", "run_file", "Executar Só o Arquivo Atual"),
      runner("D", "debug_file", "Depurar Só o Arquivo Atual"),
    },
  },
}
