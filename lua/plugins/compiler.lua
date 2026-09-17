-- Usamos o sistema de notificações assíncronas do Neovim
local function notify(msg, level)
  vim.notify(msg, level or vim.log.levels.INFO, { title = "CMake Compiler" })
end

-- Função moderna para rodar comandos em background e exibir no Neovim
local function run_modern_cmd(cmd_args, success_msg, on_success)
  local project_root = vim.uv.cwd()

  notify("Executando: " .. table.concat(cmd_args, " "))

  vim.system(cmd_args, {
    text = true,
    cwd = project_root,
  }, function(obj)
    vim.schedule(function()
      if obj.code == 0 then
        notify(success_msg, vim.log.levels.INFO)
        if on_success then
          on_success()
        end
      else
        vim.notify(obj.stderr, vim.log.levels.ERROR, { title = "Erro no Build" })
      end
    end)
  end)
end
-- função para compilar codigo c++ solto sem estar em um projeto com cmake
local function cpp_run()
  vim.cmd("write")
  local file_ext = vim.fn.expand("%:e")
  local file_name = vim.fn.expand("%:r")
  local compiler = ""
  if file_ext == "cpp" or file_ext == "cc" then
    compiler = "g++ -std=c++17"
  elseif file_ext == "c" then
    compiler = "gcc"
  else
    print("Apenas arquivos C ou C++ são suportados!")
    return
  end
  local cmd = string.format("%s %% -o %s && ./%s", compiler, file_name, file_name)
  vim.cmd("split | terminal " .. cmd)
  vim.cmd("startinsert")
end

-- 1. Build Moderno
local function cmake_build()
  local project_root = vim.uv.cwd()

  local configure_args = { "cmake", "-B", project_root .. "/build", "-S", project_root }
  -- "--parallel" sem número deixa o CMake decidir, mas passar explicitamente
  -- o número de núcleos garante uso máximo da CPU em qualquer generator
  -- (Make, Ninja, etc.), acelerando builds grandes de forma sensível.
  local nproc = tonumber(vim.fn.system("nproc"):match("%d+")) or 4
  local build_args = { "cmake", "--build", project_root .. "/build", "--parallel", tostring(nproc) }

  run_modern_cmd(configure_args, "Configuração do CMake concluída!", function()
    run_modern_cmd(build_args, "Build concluído com sucesso!")
  end)
end

-- 2. Executar o Binário (Corrigido para aceitar pastas com espaços no nome)
local function cmake_run()
  local project_root = vim.uv.cwd()
  local build_dir = project_root .. "/build"

  local find_args = {
    "find",
    build_dir,
    "-maxdepth",
    "3",
    "-not",
    "-path",
    "*/CMakeFiles/*",
    "-type",
    "f",
    "-executable",
  }

  vim.system(find_args, { text = true }, function(obj)
    vim.schedule(function()
      local lines = vim.split(obj.stdout or "", "\n", { trimempty = true })
      local executable = ""

      for _, line in ipairs(lines) do
        if line ~= "" then
          executable = line
          break
        end
      end

      if executable == "" then
        notify("Nenhum executável encontrado em build/ ou build/bin/", vim.log.levels.WARN)
        return
      end

      -- CORREÇÃO: Escapa os espaços do caminho para o Neovim não se perder
      local escaped_executable = vim.fn.fnameescape(executable)

      -- Abre o terminal do Neovim rodando o executável com o caminho protegido
      vim.cmd("botright split | terminal " .. escaped_executable)
      vim.cmd("startinsert")
    end)
  end)
end

-- 3. Limpar a Build
local function cmake_clean()
  local project_root = vim.uv.cwd()
  run_modern_cmd({ "rm", "-rf", project_root .. "/build" }, "Diretório 'build/' removido com sucesso!")
end

-- =============================================================================
-- RETORNO DA TABELA PARA O LAZY.NVIM
-- =============================================================================
return {
  {
    "folke/which-key.nvim",
    -- Usamos apenas o 'opts' sem recriar funções desnecessárias para sumir o aviso de unused local
    opts = function()
      local wk = require("which-key")

      wk.add({
        { "<leader>cc", group = "CMake/Compiler" },
      })

      vim.keymap.set("n", "<leader>ccb", cmake_build, { desc = "Build do Projeto" })
      vim.keymap.set("n", "<leader>ccr", cmake_run, { desc = "Executar Binário" })
      vim.keymap.set("n", "<leader>ccc", cmake_clean, { desc = "Limpar Pasta Build" })
      vim.keymap.set("n", "<leader>ccs", cpp_run, { desc = "Executa c++ solto" })
      -- (removido <leader>cca: era idêntico a <leader>ccb, mapeamento morto)
    end,
  },
}
