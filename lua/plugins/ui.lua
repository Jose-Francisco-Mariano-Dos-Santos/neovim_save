-- Interface: which-key (painel de atalhos) em português, com ícones e
-- layout "modern" (painel largo embaixo, várias colunas do mesmo tamanho).
-- Os nomes dos grupos ficam TODOS aqui (inclusive os da config própria),
-- e os rótulos dos atalhos em lua/custom/interface/wk_labels.lua.

-- lhs -> { nome, ícone, cor } (cores: azure blue cyan green grey orange purple red yellow)
local groups = {
  -- grupos do LazyVim/extras
  ["<leader><tab>"] = { "Abas", "󰓩", "blue" },
  ["<leader>a"] = { "IA/Claude", "󰚩", "orange" },
  ["<leader>b"] = { "Buffers", "󰈔", "cyan" },
  ["<leader>c"] = { "Código", "󰅩", "cyan" },
  ["<leader>d"] = { "Depurar", "󰃤", "red" },
  ["<leader>dp"] = { "Profiler", "󰾆", "orange" },
  ["<leader>f"] = { "Arquivos", "󰈞", "green" },
  ["<leader>g"] = { "Git", "󰊢", "orange" },
  ["<leader>gh"] = { "Trechos (hunks)", "󰊢", "orange" },
  ["<leader>q"] = { "Sair/Sessão", "󰗼", "red" },
  ["<leader>R"] = { "HTTP (Rest)", "󰖟", "blue" },
  ["<leader>s"] = { "Pesquisar", "󰍉", "green" },
  ["<leader>sn"] = { "Noice", "󰈸", "orange" },
  ["<leader>t"] = { "Testes", "󰙨", "green" },
  ["<leader>u"] = { "Interface", "󰙵", "cyan" },
  ["<leader>w"] = { "Janelas", "󰖲", "blue" },
  ["<leader>x"] = { "Diagnósticos", "󱖫", "green" },
  ["["] = { "Anterior", "󰒮", "grey" },
  ["]"] = { "Próximo", "󰒭", "grey" },
  ["g"] = { "Ir para", "󰁔", "grey" },
  ["gs"] = { "Envolver", "󰅪", "grey" },
  ["z"] = { "Dobras", "󰘕", "grey" },
  -- grupos da config própria
  ["<leader>cx"] = { "Refatorar", "󰁨", "cyan" },
  ["<leader>D"] = { "Banco de Dados", "󰆼", "azure" },
  ["<leader>E"] = { "Placas (ESP32/Arduino)", "󰻠", "orange" },
  ["<leader>j"] = { "Java", "󰬷", "red" },
  ["<leader>k"] = { "Cloud/Servidores", "󰒍", "purple" },
  ["<leader>ki"] = { "Rede/Conexão livre", "󰛳", "cyan" },
  ["<leader>kk"] = { "Kubernetes", "󱃾", "blue" },
  ["<leader>kd"] = { "Docker", "󰡨", "blue" },
  ["<leader>m"] = { "CMake", "󱌢", "green", cond = vim.fn.executable("cmake") == 1 },
  ["<leader>T"] = { "Templates/Snippets", "󰈙", "purple" },
  ["<leader>U"] = { "Úteis", "󰖷", "yellow" },
  ["<leader>Uc"] = { "Compactar", "󰗄", "yellow" },
  ["<leader>W"] = { "Web", "󰖟", "azure" },
}

--- rótulos do which-key: padrões do which-key + tradução (custom/interface/wk_labels.lua)
local function desc_replacers()
  return {
    { "<Plug>%(?(.*)%)?", "%1" },
    { "^%+", "" },
    { "<[cC]md>", "" },
    { "<[cC][rR]>", "" },
    { "<[sS]ilent>", "" },
    { "^lua%s+", "" },
    { "^call%s+", "" },
    { "^:%s*", "" },
    function(desc)
      return require("custom.interface.wk_labels")(desc)
    end,
  }
end

--- LSPs ativos no buffer: "󰒋 clangd, emmet_language_server"
local function lsp_names()
  local names = {}
  for _, client in ipairs(vim.lsp.get_clients({ bufnr = 0 })) do
    names[#names + 1] = client.name
  end
  return #names > 0 and ("󰒋 " .. table.concat(names, ", ")) or ""
end

local cmake_fts = { c = true, cpp = true, cmake = true }
local has_cmake ---@type boolean?

return {
  -- Tema: tokyonight (variante moon do LazyVim) com fundo transparente — usa
  -- o fundo do terminal. Janelas flutuantes (which-key, pickers) continuam
  -- com fundo escuro para o texto não se misturar com o código atrás.
  -- Para voltar ao fundo sólido: transparent = false.
  {
    "folke/tokyonight.nvim",
    opts = {
      transparent = true,
      styles = { sidebars = "transparent", floats = "dark" },
    },
  },

  -- Tela inicial (lua/custom/interface/dashboard.lua): situação do projeto e da máquina, menu em português.
  -- Substitui o menu em inglês do LazyVim (mesmos itens + template, servidores e DevCheck).
  {
    "folke/snacks.nvim",
    opts = function(_, opts)
      -- avisos longos quebram linha em vez de sumir cortados em "…" (as mensagens
      -- de erro explicam o que fazer, e o fim delas é justamente a parte útil)
      opts.styles = opts.styles or {}
      opts.styles.notification = vim.tbl_deep_extend("force", opts.styles.notification or {}, { wo = { wrap = true } })
      local dash = require("custom.interface.dashboard")
      opts.dashboard = opts.dashboard or {}
      opts.dashboard.width = dash.WIDTH -- largura de cada painel
      -- painel 1: Projeto e Menu · painel 2: Recentes, Projetos e Máquina (o painel de
      -- cada seção é definido em dashboard.lua; em janela estreita o snacks empilha
      -- tudo nesta ordem)
      opts.dashboard.sections = { dash.project, dash.menu, dash.recent, dash.projects, dash.machine, dash.startup }
    end,
  },

  -- Barra de status: LSPs do buffer e alvo/tipo do CMake (lua/custom/codigo/cmake.lua)
  {
    "nvim-lualine/lualine.nvim",
    opts = function(_, opts)
      table.insert(opts.sections.lualine_x, 1, {
        lsp_names,
        cond = function()
          return vim.o.columns >= 100 -- em janela estreita some, para não empurrar o resto
        end,
        color = function()
          return { fg = Snacks.util.color("Special") }
        end,
      })
      table.insert(opts.sections.lualine_x, 1, {
        function()
          return require("custom.codigo.cmake").status()
        end,
        cond = function()
          if not cmake_fts[vim.bo.filetype] then
            return false
          end
          if has_cmake == nil then
            has_cmake = vim.fn.executable("cmake") == 1
          end
          return has_cmake
        end,
        color = function()
          return { fg = Snacks.util.color("Constant") }
        end,
      })
    end,
  },

  {
    "folke/which-key.nvim",
    opts = function(_, opts)
      opts.preset = "modern"
      opts.delay = function(ctx)
        return ctx.plugin and 0 or 150
      end
      opts.win = {
        width = { max = 0.9 }, -- ajusta ao conteúdo (margens iguais dos dois lados)
        height = { min = 4, max = 20 },
        col = 0.5,
        row = -1,
        border = "rounded",
        padding = { 1, 2 },
        title = true, -- título = caminho digitado (<leader> › c ›)
        title_pos = "center",
      }
      -- colunas de largura fixa: todas iguais, e os rótulos (≤ 29 colunas,
      -- ver wk_labels.lua) cabem sem cortar
      opts.layout = { width = { min = 40, max = 40 }, spacing = 3 }
      -- grupos primeiro, depois atalhos (os do buffer antes, letras antes de símbolos)
      opts.sort = {
        function(item)
          return item.group and 0 or 1
        end,
        -- em <leader>k os rótulos têm prefixo ("Servidor:", "Este PC:", "K8s:"...):
        -- ordenar pelo texto deixa cada assunto junto
        function(item)
          return (item.keys or ""):match("^<Space>k.") and (item.desc or "") or ""
        end,
        "local",
        "order",
        "alphanum",
        "mod",
      }
      opts.icons = vim.tbl_deep_extend("force", opts.icons or {}, { separator = "→", group = "+" })
      -- alguns ícones das regras do which-key vêm com espaço no fim e
      -- desalinham a coluna em 1 caractere
      for _, rule in ipairs(require("which-key.icons").rules) do
        if type(rule.icon) == "string" then
          rule.icon = vim.trim(rule.icon)
        end
      end
      opts.replace = opts.replace or {}
      opts.replace.desc = desc_replacers()

      -- renomeia os grupos já declarados (mantém expand/proxy do LazyVim)
      local found = {}
      local function walk(spec)
        for _, s in ipairs(spec) do
          if type(s) == "table" then
            local g = type(s[1]) == "string" and s.group and groups[s[1]]
            if g then
              s.group, s.icon, found[s[1]] = g[1], { icon = g[2], color = g[3] }, true
            end
            walk(s)
          end
        end
      end
      opts.spec = opts.spec or {}
      walk(opts.spec)
      -- os que vêm de atalhos (desc "+ai", "+test"...) ou da config própria
      for lhs, g in pairs(groups) do
        if not found[lhs] then
          table.insert(opts.spec, {
            lhs,
            group = g[1],
            icon = { icon = g[2], color = g[3] },
            mode = { "n", "x" },
            cond = g.cond,
          })
        end
      end
    end,
  },
}
