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
  add("k9s", { "<leader>kk9", term("k9s"), desc = "K8s: k9s (cluster)" })
  add("kubectl", { "<leader>kka", runner("kubectl apply -f"), desc = "K8s: apply (arquivo)" })
  add("kubectl", {
    "<leader>kkd",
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
    "<leader>kkx",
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
  -- Docker (<leader>kd*): gestão de containers deste PC, fora do Kubernetes.
  add("kubectl", {
    "<leader>kkn",
    function()
      -- trocar namespace (distinto do contexto): o :Kubens existe mas sem atalho;
      -- aqui funciona mesmo sem o kubectl.nvim
      local nss = vim.fn.systemlist({ "kubectl", "get", "ns", "-o", "name" })
      local items = vim.tbl_map(function(n)
        return (n:gsub("^namespace/", ""))
      end, nss)
      vim.ui.select(items, { prompt = "Namespace Kubernetes" }, function(ns)
        if ns then
          vim.notify(
            vim.fn.system({ "kubectl", "config", "set-context", "--current", "--namespace", ns }),
            vim.log.levels.INFO,
            { title = "kubectl" }
          )
        end
      end)
    end,
    desc = "K8s: Trocar Namespace",
  })
  add("lazydocker", { "<leader>kdl", term("lazydocker"), desc = "Docker: lazydocker (painel completo)" })
  add("docker", {
    "<leader>kdd",
    function()
      -- painel de containers (logs, start/stop/restart/remover) — já existe
      require("custom.servidores.servicos").docker(nil)
    end,
    desc = "Docker: Containers (este PC)",
  })
  add("docker", {
    "<leader>kdc",
    function()
      require("custom.codigo.docker").compose()
    end,
    desc = "Docker: Compose (up/down/logs)",
  })
  add("docker", {
    "<leader>kdb",
    function()
      require("custom.codigo.docker").build()
    end,
    desc = "Docker: Build (Dockerfile)",
  })
  add("docker", {
    "<leader>kdi",
    function()
      require("custom.codigo.docker").images()
    end,
    desc = "Docker: Imagens (listar/remover)",
  })
  add("docker", {
    "<leader>kdx",
    function()
      require("custom.codigo.docker").prune()
    end,
    desc = "Docker: Limpar (prune)",
  })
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
        "<leader>kkp",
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
