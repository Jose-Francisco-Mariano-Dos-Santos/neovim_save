-- Java e Spring (o extra lang.java só é importado quando existe `java` no PATH).
local has = function(bin)
  return vim.fn.executable(bin) == 1
end

return {
  -- Java (o extra lang.java só é importado quando existe `java` no PATH):
  -- Spring Boot tools + atalhos <leader>j. Tudo "optional"/condicional, então
  -- sem JDK nada disso é instalado nem carregado.
  {
    "JavaHello/spring-boot.nvim",
    cond = has("java"),
    ft = "java", -- sobe junto com o jdtls; depois atende application.yml/.properties
    dependencies = { "mfussenegger/nvim-jdtls" },
    opts = {},
  },
  {
    "mason-org/mason.nvim",
    opts = function(_, opts)
      if has("java") then
        opts.ensure_installed = opts.ensure_installed or {}
        table.insert(opts.ensure_installed, "vscode-spring-boot-tools")
      end
    end,
  },
  {
    "mfussenegger/nvim-jdtls",
    optional = true,
    opts = function(_, opts)
      -- acrescenta os jars do Spring Boot aos bundles (debug/test) do LazyVim
      local prev = opts.jdtls
      opts.jdtls = function(config)
        if type(prev) == "function" then
          config = prev(config) or config
        elseif type(prev) == "table" then
          config = vim.tbl_deep_extend("force", config, prev)
        end
        local ok, spring = pcall(require, "spring_boot")
        if ok then
          config.init_options = config.init_options or {}
          config.init_options.bundles =
            vim.list_extend(vim.deepcopy(config.init_options.bundles or {}), spring.java_extensions())
        end
        return config
      end
    end,
    keys = {
      { "<leader>j", "", ft = "java", desc = "+java" },
      {
        "<leader>jo",
        function()
          require("jdtls").organize_imports()
        end,
        ft = "java",
        desc = "Organizar Imports",
      },
      {
        "<leader>jv",
        function()
          require("jdtls").extract_variable_all()
        end,
        ft = "java",
        desc = "Extrair Variável",
      },
      {
        "<leader>jv",
        function()
          require("jdtls").extract_variable_all(true)
        end,
        mode = "x",
        ft = "java",
        desc = "Extrair Variável",
      },
      {
        "<leader>jc",
        function()
          require("jdtls").extract_constant()
        end,
        ft = "java",
        desc = "Extrair Constante",
      },
      {
        "<leader>jc",
        function()
          require("jdtls").extract_constant(true)
        end,
        mode = "x",
        ft = "java",
        desc = "Extrair Constante",
      },
      {
        "<leader>jm",
        function()
          require("jdtls").extract_method(true)
        end,
        mode = "x",
        ft = "java",
        desc = "Extrair Método",
      },
      {
        "<leader>jg",
        function()
          vim.lsp.buf.code_action({ context = { only = { "source" }, diagnostics = {} } })
        end,
        ft = "java",
        desc = "Gerar (getters/setters, construtor, toString...)",
      },
      {
        "<leader>jt",
        function()
          require("jdtls").test_class()
        end,
        ft = "java",
        desc = "Testar Classe",
      },
      {
        "<leader>jn",
        function()
          require("jdtls").test_nearest_method()
        end,
        ft = "java",
        desc = "Testar Método Atual",
      },
      {
        "<leader>jp",
        function()
          require("jdtls.tests").goto_subjects()
        end,
        ft = "java",
        desc = "Alternar Classe/Teste",
      },
      { "<leader>jb", "<cmd>JdtCompile full<cr>", ft = "java", desc = "Compilar Workspace" },
      { "<leader>ju", "<cmd>JdtUpdateConfig<cr>", ft = "java", desc = "Atualizar Projeto (pom/gradle)" },
      { "<leader>jr", "<cmd>JdtRestart<cr>", ft = "java", desc = "Reiniciar jdtls" },
      { "<leader>jW", "<cmd>JdtWipeDataAndRestart<cr>", ft = "java", desc = "Limpar Cache do jdtls" },
      {
        "<leader>jB",
        function()
          Snacks.picker.lsp_workspace_symbols({ search = "@+" })
        end,
        ft = "java",
        desc = "Spring: Beans",
      },
      {
        "<leader>je",
        function()
          Snacks.picker.lsp_workspace_symbols({ search = "@/" })
        end,
        ft = "java",
        desc = "Spring: Endpoints (rotas)",
      },
    },
  },
}
