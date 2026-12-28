-- Código: painel de Projeto (<leader>r; lógica em lua/custom/codigo/executar_projeto.lua), GoogleTest e clangd (C/C++).
return {
  -- Runner (lua/custom/codigo/executar_projeto.lua)
  {
    "folke/snacks.nvim",
    -- <leader>r abre direto o painel de Projeto (lua/custom/codigo/painel_do_projeto.lua). As letras
    -- do painel são as mesmas de antes: <leader>r r = executar, b = compilar, t = testar,
    -- T = testar arquivo, f/i/x/X/d = arquivo avulso, s = tarefas, c = comando, l = repetir.
    keys = {
      {
        "<leader>r",
        function()
          require("custom.codigo.painel_do_projeto").open()
        end,
        desc = "Projeto: Executar/Compilar (painel)",
      },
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
          require("custom.codigo.cpp_gerar_funcao").implement()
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
  -- -j = núcleos detectados (custom/base/nucleos_cpu.lua); avisa quantos na 1ª vez que o clangd sobe.
  {
    "neovim/nvim-lspconfig",
    opts = function(_, opts)
      local cores = require("custom.base.nucleos_cpu")
      opts.servers = opts.servers or {}
      opts.servers.clangd = opts.servers.clangd or {}
      opts.servers.clangd.cmd = {
        "clangd",
        "--background-index",
        "--clang-tidy",
        "--header-insertion=iwyu",
        "--completion-style=detailed",
        "--function-arg-placeholders",
        "--fallback-style=llvm",
        "-j=" .. cores.jobs(),
        "--pch-storage=memory",
        -- ESP32/PlatformIO: deixa o clangd perguntar ao xtensa/riscv-gcc onde estão os headers (lua/custom/codigo/placas.lua)
        "--query-driver=**/.platformio/packages/toolchain-*/bin/*",
      }
      -- arquivo C/C++ avulso: o clangd usa as mesmas flags do <leader>rf (C++20)
      vim.api.nvim_create_autocmd("LspAttach", {
        group = vim.api.nvim_create_augroup("custom_clangd_single", { clear = true }),
        callback = function(ev)
          local client = vim.lsp.get_client_by_id(ev.data.client_id)
          if client and client.name == "clangd" then
            require("custom.codigo.executar_projeto").clangd_single(client, ev.buf)
          end
        end,
      })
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
