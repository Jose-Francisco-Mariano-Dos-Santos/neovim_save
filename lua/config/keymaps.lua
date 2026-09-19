-- Agrupamento do Menu CMake para o WhichKey
local wk_status, wk = pcall(require, "which-key")
if wk_status then
  wk.add({
    { "<leader>m", group = "+CMake Tools" },
  })
end

-- Função auxiliar para mapear com descrição estruturada
local function cmake_map(key, command, description)
  vim.keymap.set("n", "<leader>m" .. key, "<cmd>" .. command .. "<cr>", { desc = description, silent = true })
end

-- =============================================================================
-- 1. FLUXO ESSENCIAL (Gera, Compila, Roda, Debuga)
-- =============================================================================
cmake_map("g", "CMakeGenerate", "Gerar/Configurar Projeto (Generate)")
cmake_map("G", "CMakeGenerate!", "Limpar e Forçar Nova Geração")
cmake_map("b", "CMakeBuild", "Compilar Projeto (Build)")
cmake_map("B", "CMakeBuild!", "Limpar tudo e Recompilar")
cmake_map("f", "CMakeBuildCurrentFile", "Compilar Apenas o Arquivo Atual")
cmake_map("r", "CMakeRun", "Executar Alvo Atual (Run)")
cmake_map("R", "CMakeRunCurrentFile", "Executar Arquivo Atual")
cmake_map("d", "CMakeDebug", "Depurar via DAP (Debug Target)")
cmake_map("D", "CMakeDebugCurrentFile", "Depurar Arquivo Atual")
cmake_map("t", "CMakeRunTest", "Executar Testes via CTest")

-- =============================================================================
-- 2. SELEÇÕES E CONFIGURAÇÕES DO AMBIENTE
-- =============================================================================
cmake_map("sk", "CMakeSelectKit", "Selecionar Compilador (Kit)")
cmake_map("sb", "CMakeSelectBuildType", "Mudar Tipo de Build (Debug/Release)")
cmake_map("st", "CMakeSelectBuildTarget", "Selecionar Target de Compilação")
cmake_map("sl", "CMakeSelectLaunchTarget", "Selecionar Target Executável")
cmake_map("sa", "CMakeLaunchArgs", "Definir Argumentos de Inicialização")
cmake_map("sc", "CMakeSelectCwd", "Mudar Diretório de Trabalho (CWD)")
cmake_map("sd", "CMakeSelectBuildDir", "Mudar Diretório da Pasta Build")

-- Presets do CMake (arquivos CMakePresets.json)
cmake_map("pc", "CMakeSelectConfigurePreset", "Selecionar Preset de Configuração")
cmake_map("pb", "CMakeSelectBuildPreset", "Selecionar Preset de Compilação")
cmake_map("pt", "CMakeSelectTestPreset", "Selecionar Preset de Teste")

-- =============================================================================
-- 3. INTERFACE VISUAL, UTILITÁRIOS E CONTROLE
-- =============================================================================
cmake_map("o", "CMakeOpen", "Abrir Janela do Executor/Runner")
cmake_map("c", "CMakeClose", "Fechar Janela do Executor/Runner")
cmake_map("x", "CMakeStop", "Parar Processo Travado (Kill)")
cmake_map("i", "CMakeInstall", "Instalar Targets do CMake")
cmake_map("C", "CMakeClean", "Limpar Arquivos Temporários (Clean)")
cmake_map("h", "CMakeOpenCache", "Abrir Arquivo CMakeCache.txt")
cmake_map("q", "CMakeQuickBuild", "Compilação Rápida de Target Específico")
