-- Atalhos do cmake-tools declarados no próprio spec: o plugin só é carregado
-- quando um desses atalhos/comandos é usado (ou, pelo extra do LazyVim,
-- quando o cwd tem CMakeLists.txt). Antes, fora de um projeto CMake, os
-- atalhos davam "Not an editor command" porque o plugin não estava carregado.
local function cmake(key, command, description)
  return { "<leader>m" .. key, "<cmd>" .. command .. "<cr>", desc = description, silent = true }
end

return {
  {
    "folke/which-key.nvim",
    opts = { spec = { { "<leader>m", group = "+CMake Tools" } } },
  },
  {
    "Civitasv/cmake-tools.nvim",
    cmd = {
      "CMakeGenerate", "CMakeBuild", "CMakeBuildCurrentFile", "CMakeRun", "CMakeRunCurrentFile",
      "CMakeDebug", "CMakeDebugCurrentFile", "CMakeRunTest", "CMakeSelectKit", "CMakeSelectBuildType",
      "CMakeSelectBuildTarget", "CMakeSelectLaunchTarget", "CMakeLaunchArgs", "CMakeSelectCwd",
      "CMakeSelectBuildDir", "CMakeSelectConfigurePreset", "CMakeSelectBuildPreset",
      "CMakeSelectTestPreset", "CMakeOpen", "CMakeClose", "CMakeStop", "CMakeInstall", "CMakeClean",
      "CMakeOpenCache", "CMakeQuickBuild",
    },
    keys = {
      -- =======================================================================
      -- 1. FLUXO ESSENCIAL (Gera, Compila, Roda, Debuga)
      -- =======================================================================
      cmake("g", "CMakeGenerate", "Gerar/Configurar Projeto (Generate)"),
      cmake("G", "CMakeGenerate!", "Limpar e Forçar Nova Geração"),
      cmake("b", "CMakeBuild", "Compilar Projeto (Build)"),
      cmake("B", "CMakeBuild!", "Limpar tudo e Recompilar"),
      cmake("f", "CMakeBuildCurrentFile", "Compilar Apenas o Arquivo Atual"),
      cmake("r", "CMakeRun", "Executar Alvo Atual (Run)"),
      cmake("R", "CMakeRunCurrentFile", "Executar Arquivo Atual"),
      cmake("d", "CMakeDebug", "Depurar via DAP (Debug Target)"),
      cmake("D", "CMakeDebugCurrentFile", "Depurar Arquivo Atual"),
      cmake("t", "CMakeRunTest", "Executar Testes via CTest"),

      -- =======================================================================
      -- 2. SELEÇÕES E CONFIGURAÇÕES DO AMBIENTE
      -- =======================================================================
      cmake("sk", "CMakeSelectKit", "Selecionar Compilador (Kit)"),
      cmake("sb", "CMakeSelectBuildType", "Mudar Tipo de Build (Debug/Release)"),
      cmake("st", "CMakeSelectBuildTarget", "Selecionar Target de Compilação"),
      cmake("sl", "CMakeSelectLaunchTarget", "Selecionar Target Executável"),
      cmake("sa", "CMakeLaunchArgs", "Definir Argumentos de Inicialização"),
      cmake("sc", "CMakeSelectCwd", "Mudar Diretório de Trabalho (CWD)"),
      cmake("sd", "CMakeSelectBuildDir", "Mudar Diretório da Pasta Build"),

      -- Presets do CMake (arquivos CMakePresets.json)
      cmake("pc", "CMakeSelectConfigurePreset", "Selecionar Preset de Configuração"),
      cmake("pb", "CMakeSelectBuildPreset", "Selecionar Preset de Compilação"),
      cmake("pt", "CMakeSelectTestPreset", "Selecionar Preset de Teste"),

      -- =======================================================================
      -- 3. INTERFACE VISUAL, UTILITÁRIOS E CONTROLE
      -- =======================================================================
      cmake("o", "CMakeOpen", "Abrir Janela do Executor/Runner"),
      cmake("c", "CMakeClose", "Fechar Janela do Executor/Runner"),
      cmake("x", "CMakeStop", "Parar Processo Travado (Kill)"),
      cmake("i", "CMakeInstall", "Instalar Targets do CMake"),
      cmake("C", "CMakeClean", "Limpar Arquivos Temporários (Clean)"),
      cmake("h", "CMakeOpenCache", "Abrir Arquivo CMakeCache.txt"),
      cmake("q", "CMakeQuickBuild", "Compilação Rápida de Target Específico"),
    },
  },
}
