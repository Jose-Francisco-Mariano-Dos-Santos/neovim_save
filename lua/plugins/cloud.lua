-- Cloud: Kubernetes e Docker. Os atalhos só existem se a ferramenta estiver instalada.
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
      require("custom.codigo.runner").exec(cmd .. " " .. vim.fn.shellescape(vim.fn.expand("%:p")))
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
  return keys
end

return {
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
