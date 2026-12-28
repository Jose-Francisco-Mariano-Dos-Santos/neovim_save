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

local cmake_fts = { c = true, cpp = true, cmake = true }
local has_cmake ---@type boolean?

return {
  -- Tema: tokyonight (variante moon do LazyVim) com fundo transparente — usa
  -- o fundo do terminal. Janelas flutuantes (painel de atalhos, pickers) continuam
  -- com fundo escuro para o texto não se misturar com o código atrás.
  -- Para voltar ao fundo sólido: transparent = false.
  {
    "folke/tokyonight.nvim",
    opts = {
      transparent = true,
      styles = { sidebars = "transparent", floats = "dark" },
    },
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
