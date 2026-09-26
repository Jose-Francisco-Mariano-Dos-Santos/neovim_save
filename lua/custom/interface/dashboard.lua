------------------------------------------------------------------
-- Tela inicial (snacks.dashboard): apelido (Draedon) entre dois robôs, uma fileira
-- de plantinhas em vaso embaixo e o menu em português.
-- Todas as linhas do cabeçalho têm a mesma largura (centralizam juntas).
------------------------------------------------------------------
local M = {}

local name = {
  "██████╗ ██████╗  █████╗ ███████╗██████╗  ██████╗ ███╗   ██╗",
  "██╔══██╗██╔══██╗██╔══██╗██╔════╝██╔══██╗██╔═══██╗████╗  ██║",
  "██║  ██║██████╔╝███████║█████╗  ██║  ██║██║   ██║██╔██╗ ██║",
  "██║  ██║██╔══██╗██╔══██║██╔══╝  ██║  ██║██║   ██║██║╚██╗██║",
  "██████╔╝██║  ██║██║  ██║███████╗██████╔╝╚██████╔╝██║ ╚████║",
  "╚═════╝ ╚═╝  ╚═╝╚═╝  ╚═╝╚══════╝╚═════╝  ╚═════╝ ╚═╝  ╚═══╝",
}

local robot_left = {
  "    o    ",
  "  __|__  ",
  " | ^ ^ | ",
  " |  -  | ",
  " '-----' ",
  "  /   \\  ",
}

local robot_right = {
  "    *    ",
  "  __|__  ",
  " | o o | ",
  " |  ~  | ",
  " '-----' ",
  "  /   \\  ",
}

local GAP = "   "

local function pad(s, width)
  return s .. (" "):rep(width - vim.api.nvim_strwidth(s))
end

--- linhas do cabeçalho como itens do dashboard (texto colorido por parte)
function M.header()
  local wl, wn = vim.api.nvim_strwidth(robot_left[1]), 0
  for _, l in ipairs(name) do
    wn = math.max(wn, vim.api.nvim_strwidth(l))
  end
  local width = wl * 2 + #GAP * 2 + wn
  -- terminal estreito: sem os robôs, para o nome não ser cortado
  local robots = vim.o.columns >= width + 2
  if not robots then
    width = wn
  end
  local items = {}
  for i = 1, #name do
    local text = { { pad(name[i], wn), hl = "SnacksDashboardHeader" } }
    if robots then
      table.insert(text, 1, { pad(robot_left[i], wl), hl = "Special" })
      table.insert(text, 2, { GAP })
      vim.list_extend(text, { { GAP }, { pad(robot_right[i], wl), hl = "Special" } })
    end
    items[#items + 1] = { align = "center", text = text }
  end
  -- plantinhas: vasos alternando folhagem e flor, centralizados na largura
  local tops, pots = {}, {}
  local count = math.floor((width + 3) / 6)
  for i = 1, count do
    tops[i] = i % 2 == 1 and "\\|/" or "(@)"
    pots[i] = "[_]"
  end
  local function row(parts)
    local s = table.concat(parts, "   ")
    local left = math.floor((width - #s) / 2)
    return (" "):rep(left) .. s .. (" "):rep(width - #s - left)
  end
  items[#items + 1] = { align = "center", text = { { row(tops), hl = "String" } } }
  items[#items + 1] = { align = "center", text = { { row(pots), hl = "Comment" } }, padding = 1 }
  return items
end

--- rodapé: "⚡ Neovim carregou 4/52 plugins em 140ms" (versão em PT do section "startup")
function M.startup()
  local D = Snacks.dashboard
  D.lazy_stats = D.lazy_stats and D.lazy_stats.startuptime > 0 and D.lazy_stats or require("lazy.stats").stats()
  return {
    align = "center",
    text = {
      { "⚡ Neovim carregou ", hl = "footer" },
      { D.lazy_stats.loaded .. "/" .. D.lazy_stats.count, hl = "special" },
      { " plugins em ", hl = "footer" },
      { ("%.0fms"):format(D.lazy_stats.startuptime), hl = "special" },
    },
  }
end

function M.keys()
  local pick = function(src, opts)
    return function()
      Snacks.dashboard.pick(src, opts)
    end
  end
  return {
    { icon = "󰈞 ", key = "f", desc = "Buscar arquivo", action = pick("files") },
    { icon = "󰝒 ", key = "n", desc = "Novo arquivo", action = ":ene | startinsert" },
    {
      icon = "󰈙 ",
      key = "t",
      desc = "Novo de template",
      action = function()
        require("custom.projetos.templates").new()
      end,
    },
    { icon = "󱎸 ", key = "g", desc = "Buscar texto", action = pick("live_grep") },
    { icon = "󰋚 ", key = "r", desc = "Recentes", action = pick("oldfiles") },
    {
      icon = "󰉋 ",
      key = "p",
      desc = "Projetos",
      action = function()
        Snacks.picker.projects()
      end,
    },
    { icon = "󰒍 ", key = "s", desc = "Servidores e rede", action = ":Servers" },
    { icon = "󰗠 ", key = "d", desc = "DevCheck (dependências)", action = ":DevCheck" },
    { icon = "󰒓 ", key = "c", desc = "Configuração", action = pick("files", { cwd = vim.fn.stdpath("config") }) },
    { icon = "󰏗 ", key = "x", desc = "Extras do LazyVim", action = ":LazyExtras" },
    { icon = "󰒲 ", key = "l", desc = "Lazy (plugins)", action = ":Lazy" },
    { icon = "󰗼 ", key = "q", desc = "Sair", action = ":qa" },
  }
end

return M
