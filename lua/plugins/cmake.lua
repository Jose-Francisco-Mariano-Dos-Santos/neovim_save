-- CMake sem plugin: lua/custom/codigo/cmake.lua (substitui o cmake-tools.nvim,
-- desativado em lua/plugins/desativados.lua). O extra lang.cmake continua ativo
-- para o LSP (neocmakelsp) e o treesitter do CMakeLists.txt. Grupo no painel: custom/interface/atalhos/grupos.lua.
-- focus_code: apertado dentro do terminal/quickfix, age no arquivo de código
local function cmake(key, fn, desc)
  return {
    "<leader>m" .. key,
    function()
      require("custom.codigo.executar_projeto").focus_code()
      require("custom.codigo.cmake")[fn]()
    end,
    desc = desc,
  }
end

local function runner(key, fn, desc)
  return {
    "<leader>m" .. key,
    function()
      require("custom.codigo.executar_projeto").focus_code()
      require("custom.codigo.executar_projeto")[fn]()
    end,
    desc = desc,
  }
end

return {
  -- cmakelint (extra lang.cmake) lê os filtros de ./cmakelintrc: desliga
  -- wonkycase (acusa FetchContent_Declare, que é o nome oficial) e linelength
  {
    "mfussenegger/nvim-lint",
    optional = true,
    opts = {
      linters = {
        cmakelint = {
          prepend_args = { "--config=" .. vim.fn.stdpath("config") .. "/cmakelintrc" },
        },
      },
    },
  },
  -- o lint embutido do neocmakelsp acusa "[C0301] Line too long" e só deixa
  -- mudar o limite, não desligar; o cmakelint acima já cobre o resto
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        neocmake = {
          init_options = { lint = { enable = false } },
        },
      },
    },
  },
  {
    "folke/snacks.nvim",
    keys = {
      cmake("g", "configure", "Configurar (Generate)"),
      cmake("G", "reset", "Apagar build/ e Configurar do Zero"),
      cmake("b", "build", "Compilar Tudo"),
      cmake("r", "run", "Compilar (erros na quickfix) e Executar Alvo"),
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
