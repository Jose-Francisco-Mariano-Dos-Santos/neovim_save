-- Código: executar/compilar/testar (lua/custom/codigo/runner.lua), GoogleTest e clangd (C/C++).
local function run(fn, ...)
  local args = { ... }
  return function()
    require("custom.codigo.runner")[fn](unpack(args))
  end
end

return {
  -- Runner (lua/custom/codigo/runner.lua)
  {
    "folke/snacks.nvim",
    keys = {
      { "<leader>rr", run("action", "run"), desc = "Executar (projeto ou arquivo)" },
      { "<leader>rb", run("action", "build"), desc = "Compilar (Build)" },
      { "<leader>rt", run("action", "test"), desc = "Testar (projeto)" },
      { "<leader>rT", run("test_file"), desc = "Testar Arquivo/Classe Atual" },
      { "<leader>rf", run("run_file"), desc = "Executar Só Este Arquivo" },
      { "<leader>ri", run("run_file_input"), desc = "Executar com Entrada (input.txt)" },
      { "<leader>rx", run("run_file_sanitize"), desc = "Executar com Sanitizers (ASan/UBSan/STL debug)" },
      { "<leader>rX", run("run_file_sanitize", true), desc = "Executar com ThreadSanitizer (threads)" },
      { "<leader>rd", run("debug_file"), desc = "Debug Deste Arquivo (C/C++)" },
      { "<leader>rs", run("tasks"), desc = "Tarefas (npm/maven/gradle/artisan/make/go)" },
      { "<leader>rc", run("custom"), desc = "Comando Personalizado" },
      { "<leader>rl", run("rerun"), desc = "Repetir Último" },
    },
  },

  -- C++: testes GoogleTest no neotest (<leader>t*)
  {
    "nvim-neotest/neotest",
    optional = true,
    dependencies = { "alfaix/neotest-gtest" },
    opts = function(_, opts)
      opts.adapters = opts.adapters or {}
      table.insert(opts.adapters, require("neotest-gtest").setup({}))
    end,
  },

  -- C++: atalhos extras do clangd (só em arquivos C/C++)
  {
    "p00f/clangd_extensions.nvim",
    optional = true,
    keys = {
      {
        "<leader>ci",
        function()
          require("custom.codigo.cpp").implement()
        end,
        ft = { "c", "cpp" },
        desc = "Implementar no .cpp (declaração sob o cursor)",
      },
      {
        "<leader>cH",
        "<cmd>vsplit | LspClangdSwitchSourceHeader<cr>",
        ft = { "c", "cpp" },
        desc = "Header/Source em Split",
      },
      { "<leader>cT", "<cmd>ClangdTypeHierarchy<cr>", ft = { "c", "cpp" }, desc = "Hierarquia de Tipos" },
      { "<leader>cI", "<cmd>ClangdSymbolInfo<cr>", ft = { "c", "cpp" }, desc = "Info do Símbolo" },
      { "<leader>cX", "<cmd>ClangdAST<cr>", ft = { "c", "cpp" }, desc = "Árvore Sintática (AST)" },
      { "<leader>cM", "<cmd>ClangdMemoryUsage<cr>", ft = { "c", "cpp" }, desc = "Uso de Memória do clangd" },
    },
  },

  -- C++: clangd com mais informação útil (o extra lang.clangd já configura o resto).
  -- -j = núcleos detectados (custom/base/cores.lua); avisa quantos na 1ª vez que o clangd sobe.
  {
    "neovim/nvim-lspconfig",
    opts = function(_, opts)
      local cores = require("custom.base.cores")
      opts.servers = opts.servers or {}
      opts.servers.clangd = opts.servers.clangd or {}
      opts.servers.clangd.cmd = {
        -- ESP32/PlatformIO: deixa o clangd perguntar ao xtensa/riscv-gcc onde estão os headers (lua/custom/codigo/esp.lua)
        "--query-driver=**/.platformio/packages/toolchain-*/bin/*",
        "clangd",
        "--background-index",
        "--clang-tidy",
        "--header-insertion=iwyu",
        "--completion-style=detailed",
        "--function-arg-placeholders",
        "--fallback-style=llvm",
        "-j=" .. cores.jobs(),
        "--pch-storage=memory",
      }
      vim.api.nvim_create_autocmd("LspAttach", {
        group = vim.api.nvim_create_augroup("custom_clangd_cores", { clear = true }),
        callback = function(ev)
          local client = vim.lsp.get_client_by_id(ev.data.client_id)
          if client and client.name == "clangd" then
            vim.notify(
              "clangd indexando com " .. cores.describe() .. " (-j=" .. cores.jobs() .. ")",
              vim.log.levels.INFO,
              { title = "C++" }
            )
            vim.api.nvim_del_augroup_by_name("custom_clangd_cores")
          end
        end,
      })
    end,
  },
}
