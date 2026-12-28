-- Front-end / back-end web: live server próprio, emmet, autotag e Laravel (Blade).
-- React/TS, Angular, Svelte, Tailwind, ESLint e Prettier vêm dos extras em lazyvim.json.
local has_php = vim.fn.executable("php") == 1

local function live(fn)
  return function()
    require("custom.web.live_server")[fn]()
  end
end

return {
  -- Live Server (lua/custom/web/live_server.lua) — carregado só ao usar
  {
    "folke/snacks.nvim",
    keys = {
      { "<leader>Ws", live("toggle"), desc = "Live Server (liga/desliga)" },
      { "<leader>Wo", live("open"), desc = "Abrir no Navegador" },
      { "<leader>Wl", live("lan_toggle"), desc = "Live Server na rede local (celular)" },
      {
        "<leader>Wn",
        function()
          require("custom.codigo.executar_projeto").tasks()
        end,
        desc = "Scripts npm / tarefas",
      },
      {
        "<leader>Wi",
        function()
          local root = vim.fs.root(0, "package.json")
          if not root then
            -- sem isso o npm install rodaria na pasta atual e criaria package-lock.json/node_modules nela
            return vim.notify("Nenhum package.json acima deste arquivo", vim.log.levels.WARN, { title = "npm" })
          end
          require("custom.codigo.executar_projeto").exec("npm install", root)
        end,
        desc = "npm install",
      },
    },
  },
  {
    "nvim-lualine/lualine.nvim",
    opts = function(_, opts)
      table.insert(opts.sections.lualine_x, 1, {
        function()
          return require("custom.web.live_server").status()
        end,
        cond = function()
          return package.loaded["custom.web.live_server"] ~= nil and require("custom.web.live_server").port ~= nil
        end,
        color = function()
          return { fg = Snacks.util.color("String") }
        end,
      })
      -- monitor de servidores (lua/custom/servidores/monitor.lua): "󰒍 2 fora" quando algo cai
      table.insert(opts.sections.lualine_x, 1, {
        function()
          return require("custom.servidores.monitor").status()
        end,
        cond = function()
          return package.loaded["custom.servidores.monitor"] ~= nil
            and require("custom.servidores.monitor").status() ~= ""
        end,
        color = function()
          return { fg = Snacks.util.color("DiagnosticError") }
        end,
      })
      -- saída da rede (lua/custom/rede/conexao_atual.lua): "󰖂 wg0" / "󰖟 proxy" quando a
      -- saída NÃO é direta (VPN/proxy/Tor ativos). A detecção é barata (lê as
      -- interfaces e as variáveis de ambiente), então pode avaliar no redraw.
      table.insert(opts.sections.lualine_x, 1, {
        function()
          return require("custom.rede.conexao_atual").status()
        end,
        cond = function()
          return require("custom.rede.conexao_atual").status() ~= ""
        end,
        color = function()
          return { fg = Snacks.util.color("DiagnosticWarn") }
        end,
      })
    end,
  },

  -- Emmet (div.card>ul>li*3 + <C-y>/completar) em HTML, CSS, JSX/TSX, Svelte, Angular, Blade, PHP
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        -- Só sobe dentro de projeto Angular (angular.json/nx.json); sem isso ele
        -- subia em qualquer .ts/.tsx e disputava CPU com o vtsls
        angularls = { workspace_required = true },
        html = {},
        cssls = {},
        emmet_language_server = {
          filetypes = {
            "html",
            "css",
            "scss",
            "sass",
            "less",
            "javascriptreact",
            "typescriptreact",
            "svelte",
            "vue",
            "htmlangular",
            "php",
            "blade",
          },
        },
      },
    },
  },

  -- Fecha/renomeia tags HTML/JSX automaticamente (reativado para React/Angular/Svelte).
  -- `event` vazio: o LazyVim carrega no LazyFile (todo arquivo) e o lazy.nvim
  -- SOMA event + ft; assim ele só carrega nestes filetypes.
  {
    "windwp/nvim-ts-autotag",
    event = function()
      return {}
    end,
    ft = { "html", "javascriptreact", "typescriptreact", "svelte", "vue", "htmlangular", "php", "blade", "xml" },
  },

  -- Coleção de requisições HTTP (lua/custom/web/requisicoes_http.lua) sobre o kulala
  {
    "folke/snacks.nvim",
    keys = {
      {
        "<leader>Ro",
        function()
          require("custom.web.requisicoes_http").open()
        end,
        desc = "Coleção de Requisições (.http)",
      },
      {
        "<leader>Ra",
        function()
          require("custom.web.requisicoes_http").generate()
        end,
        desc = "Gerar Requisições das Rotas",
      },
    },
  },

  -- Debug no navegador: F5 / <leader>dc num arquivo JS/TS/HTML/Svelte/Vue
  -- abre o site no Chrome/Chromium (se instalado) ou no Firefox e para nos
  -- breakpoints. O adaptador do Chrome já vem do extra lang.typescript.
  {
    "mason-org/mason.nvim",
    opts = function(_, opts)
      if require("custom.web.depurar_no_navegador").firefox() then
        opts.ensure_installed = opts.ensure_installed or {}
        table.insert(opts.ensure_installed, "firefox-debug-adapter")
      end
    end,
  },
  -- estes já estão na lista do Mason: pedidos também aqui, na 1ª abertura de uma máquina
  -- nova os dois instalavam ao mesmo tempo e o nvim-dap parava com erro
  {
    "jay-babu/mason-nvim-dap.nvim",
    optional = true,
    opts = function(_, opts)
      local auto = type(opts.automatic_installation) == "table" and opts.automatic_installation or {}
      auto.exclude =
        vim.list_extend(auto.exclude or {}, { "firefox", "codelldb", "delve", "js", "javadbg", "javatest" })
      opts.automatic_installation = auto
    end,
  },
  -- eslint/css/json/html-lsp trazem cada um a mesma cópia do pacote npm (~95 MB):
  -- depois que o Mason instala ou atualiza um deles, os arquivos iguais viram
  -- hardlink (lua/custom/base/arquivos_repetidos.lua). `init` não mescla entre specs; por
  -- isso o registro vai no `opts` (roda quando o Mason carrega) e espera o setup.
  {
    "mason-org/mason.nvim",
    opts = function()
      vim.schedule(function()
        local ok, registry = pcall(require, "mason-registry")
        if ok then
          registry:on("package:install:success", function(pkg)
            require("custom.base.arquivos_repetidos").mason(pkg.name)
          end)
        end
      end)
    end,
  },
  {
    "mfussenegger/nvim-dap",
    optional = true,
    opts = function()
      local dap = require("dap")
      local browser = require("custom.web.depurar_no_navegador")

      if not dap.adapters.firefox then
        dap.adapters.firefox = { type = "executable", command = "firefox-debug-adapter" }
      end

      local configs = {}
      local chrome = browser.chrome()
      if chrome then
        vim.list_extend(configs, {
          {
            type = "pwa-chrome",
            request = "launch",
            name = "Chrome: abrir o site e depurar",
            url = browser.ask_url,
            webRoot = browser.web_root,
            runtimeExecutable = chrome,
            sourceMaps = true,
            userDataDir = vim.fn.stdpath("cache") .. "/dap-chrome",
          },
          {
            type = "pwa-chrome",
            request = "attach",
            name = "Chrome: anexar (porta 9222)",
            port = 9222,
            webRoot = browser.web_root,
            sourceMaps = true,
          },
        })
      end
      local firefox = browser.firefox()
      if firefox then
        table.insert(configs, {
          type = "firefox",
          request = "launch",
          name = "Firefox: abrir o site e depurar",
          url = browser.ask_url,
          webRoot = browser.web_root,
          firefoxExecutable = firefox,
          reAttach = true,
          pathMappings = { { url = "webpack:///", path = "${workspaceFolder}/" } },
        })
      end

      for _, ft in ipairs({
        "javascript",
        "typescript",
        "javascriptreact",
        "typescriptreact",
        "html",
        "svelte",
        "vue",
        "htmlangular",
      }) do
        dap.configurations[ft] = dap.configurations[ft] or {}
        vim.list_extend(dap.configurations[ft], configs)
      end
    end,
  },

  -- Cores: #hex, #abc e classes do Tailwind vêm do extra util.mini-hipatterns;
  -- aqui somamos rgb()/rgba()/hsl()/hsla()
  {
    "nvim-mini/mini.hipatterns",
    optional = true,
    opts = function(_, opts)
      -- classes do Tailwind (bg-red-500...) também em Angular, Blade/PHP e markdown
      if type(opts.tailwind) == "table" then
        vim.list_extend(opts.tailwind.ft, { "htmlangular", "blade", "php", "markdown", "templ" })
      end
      local function group(hex)
        return require("mini.hipatterns").compute_hex_color_group(hex, "bg")
      end
      local function clamp(n)
        return math.max(0, math.min(255, math.floor(n + 0.5)))
      end
      local function hsl_to_hex(h, s, l)
        h, s, l = (h % 360) / 360, s / 100, l / 100
        local function f(p, q, t)
          t = t % 1
          if t < 1 / 6 then
            return p + (q - p) * 6 * t
          elseif t < 1 / 2 then
            return q
          elseif t < 2 / 3 then
            return p + (q - p) * (2 / 3 - t) * 6
          end
          return p
        end
        local q = l < 0.5 and l * (1 + s) or l + s - l * s
        local p = 2 * l - q
        return ("#%02x%02x%02x"):format(
          clamp(f(p, q, h + 1 / 3) * 255),
          clamp(f(p, q, h) * 255),
          clamp(f(p, q, h - 1 / 3) * 255)
        )
      end
      opts.highlighters = opts.highlighters or {}
      opts.highlighters.rgb_color = {
        pattern = "rgba?%(%s*%d+%s*[, ]%s*%d+%s*[, ]%s*%d+[^)]*%)",
        group = function(_, match)
          local r, g, b = match:match("(%d+)%s*[, ]%s*(%d+)%s*[, ]%s*(%d+)")
          return group(("#%02x%02x%02x"):format(clamp(tonumber(r)), clamp(tonumber(g)), clamp(tonumber(b))))
        end,
      }
      opts.highlighters.hsl_color = {
        pattern = "hsla?%(%s*[%d.]+%a*%s*[, ]%s*[%d.]+%%%s*[, ]%s*[%d.]+%%[^)]*%)",
        group = function(_, match)
          local h, sat, l = match:match("([%d.]+)%a*%s*[, ]%s*([%d.]+)%%%s*[, ]%s*([%d.]+)%%")
          return group(hsl_to_hex(tonumber(h), tonumber(sat), tonumber(l)))
        end,
      }
    end,
  },

  -- Laravel: parser Blade, só com PHP instalado (filetype em custom/base/inicializacao.lua).
  -- Artisan fica em <leader>rs (tarefas).
  {
    "nvim-treesitter/nvim-treesitter",
    opts = function(_, opts)
      if has_php then
        opts.ensure_installed = opts.ensure_installed or {}
        vim.list_extend(opts.ensure_installed, { "blade", "php_only" })
      end
    end,
  },
}
