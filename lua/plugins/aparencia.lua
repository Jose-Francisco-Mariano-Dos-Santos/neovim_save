-- Interface: tema, tela inicial e barra de status.
-- O painel de atalhos (o que abre ao apertar <leader>) é próprio e fica em
-- lua/custom/interface/atalhos/: grupos, ícones e cores em grupos.lua, rótulos em
-- lua/custom/interface/atalhos/rotulos.lua. O which-key é desligado em plugins/atalhos.lua.

--- LSPs ativos no buffer: "󰒋 clangd, emmet_language_server"
local function lsp_names()
  local names = {}
  for _, client in ipairs(vim.lsp.get_clients({ bufnr = 0 })) do
    names[#names + 1] = client.name
  end
  return #names > 0 and ("󰒋 " .. table.concat(names, ", ")) or ""
end

local function wide()
  return vim.o.columns >= 120
end

--- "nvim › lua › custom › tor.lua ●": caminho a partir da raiz do projeto.
--- Em janela estreita ficam só as últimas partes.
local function breadcrumbs()
  local name = vim.api.nvim_buf_get_name(0)
  if name == "" or vim.bo.buftype ~= "" then
    return ""
  end
  local root = LazyVim.root()
  name = vim.fs.normalize(name)
  local inside = name:sub(1, #root + 1) == root .. "/"
  local parts = vim.split(inside and name:sub(#root + 2) or vim.fn.fnamemodify(name, ":~"), "/", { trimempty = true })
  if inside then
    table.insert(parts, 1, vim.fs.basename(root))
  end
  local max = wide() and 6 or 2
  if #parts > max then
    parts = vim.list_extend({ "…" }, vim.list_slice(parts, #parts - max + 1))
  end
  -- "%" tem significado na barra de status
  return (table.concat(parts, " › "):gsub("%%", "%%%%")) .. (vim.bo.modified and " ●" or "")
end

--- "LF  UTF-8  2 espaços"
local function file_info()
  local ends = { unix = "LF", dos = "CRLF", mac = "CR" }
  local sw = vim.bo.shiftwidth > 0 and vim.bo.shiftwidth or vim.bo.tabstop
  local enc = vim.bo.fileencoding ~= "" and vim.bo.fileencoding or vim.o.encoding
  return ("%s  %s  %s"):format(
    ends[vim.bo.fileformat] or "",
    enc:upper(),
    vim.bo.expandtab and sw .. " espaços" or "Tab " .. vim.bo.tabstop
  )
end

local cmake_fts = { c = true, cpp = true, cmake = true }
local has_cmake ---@type boolean?

return {
  -- Tema: cores da interface escura do JetBrains sobre o tokyonight
  -- (lua/custom/interface/tema_jetbrains.lua). <leader>uB alterna entre fundo
  -- sólido e transparente e lembra a escolha.
  {
    "folke/tokyonight.nvim",
    opts = function(_, opts)
      return vim.tbl_deep_extend("force", opts or {}, require("custom.interface.tema_jetbrains").opts())
    end,
  },

  -- Painéis nas posições e teclas do JetBrains: Alt+1, Alt+6, Alt+F12... e <leader>i*
  -- (lua/custom/interface/paineis_ide.lua)
  {
    "folke/snacks.nvim",
    keys = function(_, keys)
      keys = vim.list_extend(keys or {}, require("custom.interface.paineis_ide").keys())
      keys[#keys + 1] = {
        "<leader>uB",
        function()
          require("custom.interface.tema_jetbrains").toggle_transparent()
        end,
        desc = "Fundo Transparente (liga/desliga)",
      }
      return keys
    end,
  },

  -- Explorador: sem a caixa de busca parada em cima (aparece ao apertar /)
  {
    "folke/snacks.nvim",
    opts = {
      picker = {
        sources = {
          explorer = {
            title = "Projeto",
            layout = {
              preset = "sidebar",
              preview = false,
              auto_hide = { "input" },
              layout = { width = 38, min_width = 30 },
            },
          },
        },
      },
    },
  },

  -- Abas: planas, com um traço azul na ativa
  {
    "akinsho/bufferline.nvim",
    opts = function(_, opts)
      opts.options = vim.tbl_deep_extend("force", opts.options or {}, {
        always_show_bufferline = true,
        indicator = { style = "none" },
        separator_style = { "", "" },
        show_buffer_close_icons = true,
        show_close_icon = false,
        tab_size = 14,
        max_name_length = 32,
        truncate_names = false,
      })
      -- cabeçalho do painel da esquerda, no lugar das abas
      for _, o in ipairs(opts.options.offsets or {}) do
        if o.filetype == "snacks_layout_box" then
          o.highlight, o.text_align = "PainelSecao", "left"
          -- a Estrutura (Alt+7) usa o mesmo tipo de janela, à direita
          o.text = function()
            return Snacks.picker.get({ source = "explorer" })[1] and " Projeto" or " Painel"
          end
        end
      end
      if vim.o.background ~= "light" then
        opts.highlights = require("custom.interface.tema_jetbrains").bufferline()
      end
    end,
  },

  -- Tela inicial (lua/custom/interface/tela_inicial.lua): situação do projeto e da máquina, menu em português.
  -- Substitui o menu em inglês do LazyVim (mesmos itens + template, servidores e DevCheck).
  {
    "folke/snacks.nvim",
    opts = function(_, opts)
      -- avisos longos quebram linha em vez de sumir cortados em "…" (as mensagens
      -- de erro explicam o que fazer, e o fim delas é justamente a parte útil)
      opts.styles = opts.styles or {}
      opts.styles.notification = vim.tbl_deep_extend("force", opts.styles.notification or {}, { wo = { wrap = true } })
      local dash = require("custom.interface.tela_inicial")
      opts.dashboard = opts.dashboard or {}
      opts.dashboard.width = dash.WIDTH -- largura de cada painel
      -- painel 1: Projeto e Menu · painel 2: Recentes, Projetos e Máquina (o painel de
      -- cada seção é definido em tela_inicial.lua; em janela estreita o snacks empilha
      -- tudo nesta ordem)
      opts.dashboard.sections = { dash.project, dash.menu, dash.recent, dash.projects, dash.machine, dash.startup }
    end,
  },

  -- Barra de status: LSPs do buffer e alvo/tipo do CMake (lua/custom/codigo/cmake.lua)
  {
    "nvim-lualine/lualine.nvim",
    opts = function(_, opts)
      if vim.o.background ~= "light" then
        opts.options.theme = require("custom.interface.tema_jetbrains").lualine()
      end
      opts.options.section_separators = ""
      opts.options.component_separators = ""
      -- esquerda: barra de navegação do JetBrains (projeto › pasta › arquivo › função)
      local navic, diagnostics
      for _, comp in ipairs(opts.sections.lualine_c) do
        if type(comp) == "table" and comp[1] == "navic" then
          navic = comp
        elseif type(comp) == "table" and comp[1] == "diagnostics" then
          diagnostics = comp
        end
      end
      opts.sections.lualine_c = { { breadcrumbs, padding = { left = 1, right = 0 } }, navic }
      -- direita: linha:coluna, fim de linha, codificação e recuo
      opts.sections.lualine_y = { { "location", padding = { left = 1, right = 1 } }, { file_info, cond = wide } }
      if diagnostics then
        table.insert(opts.sections.lualine_x, 1, diagnostics)
      end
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
}
