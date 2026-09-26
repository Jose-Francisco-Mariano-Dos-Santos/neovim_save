-- Executar/compilar/testar (C++, Java e demais), testes GoogleTest e cloud (Kubernetes/Docker).
local function run(fn, ...)
  local args = { ... }
  return function()
    require("custom.runner")[fn](unpack(args))
  end
end

local function term(cmd)
  return function()
    Snacks.terminal(cmd, { win = { position = "float", width = 0.9, height = 0.9 } })
  end
end

local has = function(bin)
  return vim.fn.executable(bin) == 1
end

--- Atalhos de cloud, incluídos só quando a ferramenta existe no PATH
local function cloud_keys()
  local keys = {}
  local function add(bin, spec)
    if has(bin) then
      keys[#keys + 1] = spec
    end
  end
  local runner = function(cmd)
    return function()
      require("custom.runner").exec(cmd .. " " .. vim.fn.shellescape(vim.fn.expand("%:p")))
    end
  end
  add("k9s", { "<leader>kk", term("k9s"), desc = "K8s: k9s (cluster)" })
  add("kubectl", { "<leader>ka", runner("kubectl apply -f"), desc = "K8s: apply (arquivo)" })
  add("kubectl", {
    "<leader>kd",
    function()
      -- apaga recursos do cluster: confirma antes, mostrando o contexto atual
      local file = vim.fn.expand("%:t")
      local ctx = vim.trim(vim.fn.system({ "kubectl", "config", "current-context" }))
      if vim.fn.confirm(("kubectl delete -f %s\nno contexto '%s'?"):format(file, ctx), "&Sim\n&Não", 2) == 1 then
        runner("kubectl delete -f")()
      end
    end,
    desc = "K8s: delete (arquivo)",
  })
  add("kubectl", {
    "<leader>kc",
    function()
      local ctxs = vim.fn.systemlist({ "kubectl", "config", "get-contexts", "-o", "name" })
      vim.ui.select(ctxs, { prompt = "Contexto Kubernetes" }, function(ctx)
        if ctx then
          vim.notify(
            vim.fn.system({ "kubectl", "config", "use-context", ctx }),
            vim.log.levels.INFO,
            { title = "kubectl" }
          )
        end
      end)
    end,
    desc = "K8s: Trocar Contexto",
  })
  add("lazydocker", { "<leader>kD", term("lazydocker"), desc = "Docker: lazydocker (este PC)" })
  -- servidores e rede (lua/custom/servers.lua) — só ferramentas padrão do Linux
  local function servers(section, desc, key)
    keys[#keys + 1] = {
      key,
      function()
        require("custom.servers").open(section)
      end,
      desc = desc,
    }
  end
  keys[#keys + 1] = {
    "<leader>ks",
    function()
      require("custom.painel").open()
    end,
    desc = "Painel: servidores e apps",
  }
  servers("portas", "Este PC: Portas abertas", "<leader>kp")
  servers("rede", "Este PC: IPs, DNS, IP público", "<leader>kn")
  servers("remoto", "Servidor: Lista e SSH", "<leader>kr")
  servers("checks", "Monitor: Checagens", "<leader>km")
  servers("tuneis", "Servidor: Túneis SSH", "<leader>kt")
  servers("servicos", "Este PC: Serviços systemd", "<leader>kS")
  servers("firewall", "Este PC: Firewall (ufw)", "<leader>kf")
  -- preparar servidor, stack de containers, deploy e Oracle (lua/custom/deploy.lua)
  local function deploy(fn, desc, key)
    keys[#keys + 1] = {
      key,
      function()
        require("custom.deploy")[fn]()
      end,
      desc = desc,
    }
  end
  deploy("prepare", "Servidor: Preparar novo", "<leader>kb")
  deploy("project", "Publicar: projeto atual", "<leader>kw")
  deploy("stack_menu", "Servidor: Containers", "<leader>kx")
  deploy("oci_create", "Servidor: Criar VPS Oracle", "<leader>kv")
  keys[#keys + 1] = {
    "<leader>ko",
    function()
      require("custom.servers").pick_server(require("custom.servers").run_command)
    end,
    desc = "Servidor: Executar comando",
  }
  keys[#keys + 1] = {
    "<leader>ke",
    function()
      require("custom.compartilhar").open()
    end,
    desc = "Compartilhar: pasta/app",
  }
  keys[#keys + 1] = {
    "<leader>kz",
    function()
      require("custom.seguranca").open()
    end,
    desc = "Segurança: o que está exposto",
  }
  keys[#keys + 1] = {
    "<leader>kh",
    function()
      require("custom.seguranca").local_ssh()
    end,
    desc = "Este PC: acesso SSH",
  }
  keys[#keys + 1] = {
    "<leader>kA",
    function()
      require("custom.chaves").open()
    end,
    desc = "Este PC: Chaves autorizadas",
  }
  return keys
end

return {
  -- Runner (lua/custom/runner.lua)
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

  -- Cloud: atalhos só existem se a ferramenta estiver instalada
  {
    "folke/snacks.nvim",
    keys = cloud_keys(),
  },

  -- Kubernetes dentro do Neovim (pods, logs, describe, edit...). Baixa um
  -- binário pré-compilado da release 2.x (blink.download); só com kubectl no PATH.
  {
    "ramilito/kubectl.nvim",
    cond = has("kubectl"),
    version = "2.*",
    dependencies = { "saghen/blink.download" },
    cmd = { "Kubectl", "Kubectx", "Kubens" },
    keys = {
      {
        "<leader>kK",
        function()
          require("kubectl").toggle({ tab = true })
        end,
        desc = "K8s: Painel no Editor",
      },
    },
    opts = {},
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
          require("custom.cpp").implement()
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

  -- Kubernetes: schemas no yamlls (o extra lang.yaml já traz o SchemaStore)
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        yamlls = {
          settings = {
            yaml = {
              schemas = {
                kubernetes = { "k8s/**/*.yaml", "kube/**/*.yaml", "manifests/**/*.yaml", "deploy/**/*.yaml" },
              },
            },
          },
        },
      },
    },
  },
}
