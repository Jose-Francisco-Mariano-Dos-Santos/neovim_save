-- Cloud: Kubernetes e Docker. Os atalhos só existem se a ferramenta estiver instalada.
local function term(cmd)
  return function()
    Snacks.terminal(cmd, { win = { position = "float", width = 0.9, height = 0.9 } })
  end
end

local has = function(bin)
  return vim.fn.executable(bin) == 1
end

--- roda o kubectl SEM travar o editor (cluster fora do ar demora a desistir) →
--- cb(linhas, ok). Com tempo limite: avisa em vez de congelar.
local function kubectl(args, cb)
  local ok = pcall(
    vim.system,
    vim.list_extend({ "kubectl" }, args),
    { text = true, timeout = 8000 },
    vim.schedule_wrap(function(res)
      if res.code ~= 0 then
        vim.notify(
          res.code == 124 and "O cluster não respondeu (8 s). Está ligado e o contexto certo?"
            or ("kubectl: " .. vim.trim((res.stderr or "") ~= "" and res.stderr or res.stdout or "falhou")),
          vim.log.levels.WARN,
          { title = "kubectl" }
        )
        return cb(nil, false)
      end
      cb(vim.split(vim.trim(res.stdout or ""), "\n", { trimempty = true }), true)
    end)
  )
  if not ok then
    cb(nil, false)
  end
end

--- Atalhos de cloud, incluídos só quando a ferramenta existe no PATH
local function cloud_keys()
  local keys = {}
  local function add(bin, spec)
    if has(bin) then
      keys[#keys + 1] = spec
    end
  end
  --- apply/delete do arquivo atual: confirma com o contexto. O arquivo e o contexto são os
  --- da confirmação, mesmo que você troque de aba (ou de contexto) enquanto o kubectl responde.
  local function on_file(action)
    return function()
      local Runner = require("custom.codigo.executar_projeto")
      local path = Runner.focus_code() and vim.api.nvim_buf_get_name(0) or ""
      if path == "" then
        return vim.notify("Abra (e salve) o arquivo .yaml primeiro", vim.log.levels.WARN, { title = "kubectl" })
      end
      kubectl({ "config", "current-context" }, function(lines, ok)
        local ctx = ok and lines[1]
        if not ctx then
          return
        end
        local msg = ("kubectl %s -f %s\nno contexto '%s'?"):format(action, vim.fn.fnamemodify(path, ":t"), ctx)
        if vim.fn.confirm(msg, "&Sim\n&Não", 2) == 1 then
          local q = vim.fn.shellescape
          Runner.exec(
            ("kubectl --context %s %s -f %s"):format(q(ctx), action, q(path)),
            vim.fs.dirname(path),
            { own = "kubectl" }
          )
        end
      end)
    end
  end
  add("k9s", { "<leader>kk9", term("k9s"), desc = "K8s: k9s (cluster)" })
  add("kubectl", { "<leader>kka", on_file("apply"), desc = "K8s: apply (arquivo)" })
  add("kubectl", {
    "<leader>kkd",
    on_file("delete"),
    desc = "K8s: delete (arquivo)",
  })
  add("kubectl", {
    "<leader>kkx",
    function()
      kubectl({ "config", "get-contexts", "-o", "name" }, function(ctxs, ok)
        if not ok then
          return
        end
        vim.ui.select(ctxs, { prompt = "Contexto Kubernetes" }, function(ctx)
          if ctx then
            kubectl({ "config", "use-context", ctx }, function(_, done)
              if done then
                vim.notify("Contexto: " .. ctx, vim.log.levels.INFO, { title = "kubectl" })
              end
            end)
          end
        end)
      end)
    end,
    desc = "K8s: Trocar Contexto",
  })
  add("kubectl", {
    "<leader>kkn",
    function()
      -- trocar namespace (distinto do contexto): o :Kubens existe mas sem atalho;
      -- aqui funciona mesmo sem o kubectl.nvim
      kubectl({ "get", "ns", "-o", "name" }, function(nss, ok)
        if not ok then
          return
        end
        local items = vim.tbl_map(function(n)
          return (n:gsub("^namespace/", ""))
        end, nss)
        vim.ui.select(items, { prompt = "Namespace Kubernetes" }, function(ns)
          if ns then
            kubectl({ "config", "set-context", "--current", "--namespace", ns }, function(_, done)
              if done then
                vim.notify("Namespace: " .. ns, vim.log.levels.INFO, { title = "kubectl" })
              end
            end)
          end
        end)
      end)
    end,
    desc = "K8s: Trocar Namespace",
  })
  -- Docker (<leader>kd*): gestão de containers deste PC, fora do Kubernetes.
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
