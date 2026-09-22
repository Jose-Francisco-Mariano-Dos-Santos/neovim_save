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
  add("k9s", { "<leader>kk", term("k9s"), desc = "k9s (cluster)" })
  add("kubectl", { "<leader>ka", runner("kubectl apply -f"), desc = "kubectl apply (arquivo)" })
  add("kubectl", { "<leader>kd", runner("kubectl delete -f"), desc = "kubectl delete (arquivo)" })
  add("kubectl", {
    "<leader>kc",
    function()
      local ctxs = vim.fn.systemlist({ "kubectl", "config", "get-contexts", "-o", "name" })
      vim.ui.select(ctxs, { prompt = "Contexto Kubernetes" }, function(ctx)
        if ctx then
          vim.notify(vim.fn.system({ "kubectl", "config", "use-context", ctx }), vim.log.levels.INFO, { title = "kubectl" })
        end
      end)
    end,
    desc = "Trocar Contexto",
  })
  add("lazydocker", { "<leader>kD", term("lazydocker"), desc = "lazydocker" })
  return keys
end

return {
  {
    "folke/which-key.nvim",
    opts = {
      spec = {
        { "<leader>r", group = "+Run/Build" },
        { "<leader>k", group = "+Cloud/K8s", cond = has("kubectl") or has("docker") },
      },
    },
  },

  -- Runner (lua/custom/runner.lua)
  {
    "folke/snacks.nvim",
    keys = {
      { "<leader>rr", run("action", "run"), desc = "Executar (projeto ou arquivo)" },
      { "<leader>rb", run("action", "build"), desc = "Compilar (Build)" },
      { "<leader>rt", run("action", "test"), desc = "Testar (projeto)" },
      { "<leader>rT", run("test_file"), desc = "Testar Arquivo/Classe Atual" },
      { "<leader>rf", run("run_file"), desc = "Executar Só Este Arquivo" },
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

  -- C++: clangd com mais informação útil (o extra lang.clangd já configura o resto)
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        clangd = {
          cmd = {
            "clangd",
            "--background-index",
            "--clang-tidy",
            "--header-insertion=iwyu",
            "--completion-style=detailed",
            "--function-arg-placeholders",
            "--fallback-style=llvm",
            "-j=4",
            "--pch-storage=memory",
          },
        },
      },
    },
  },

  -- Kubernetes: schemas no yamlls (o extra lang.yaml já traz o SchemaStore)
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        yamlls = {
          settings = { yaml = { schemas = { kubernetes = { "k8s/**/*.yaml", "kube/**/*.yaml", "manifests/**/*.yaml", "deploy/**/*.yaml" } } } },
        },
      },
    },
  },
}
