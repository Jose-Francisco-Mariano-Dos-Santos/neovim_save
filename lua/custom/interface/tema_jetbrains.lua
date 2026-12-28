------------------------------------------------------------------
-- TEMA JETBRAINS: as cores da interface escura das IDEs da JetBrains (a "New
-- UI") aplicadas sobre o tokyonight, que já é carregado: só troca a paleta,
-- sem plugin novo e sem custo na abertura.
--
--   M.opts()       opções do tokyonight (lua/plugins/aparencia.lua)
--   M.lualine()    cores da barra de status
--   M.bufferline() cores das abas
--   M.toggle_transparent()  <leader>uB: fundo sólido ↔ transparente (lembra a escolha)
--
-- No modo claro (<leader>ub) valem as cores originais do tokyonight.
------------------------------------------------------------------
local M = {}

M.palette = {
  editor = "#1e1f22", -- fundo do código
  panel = "#2b2d30", -- painéis, barras e janelas flutuantes
  raised = "#393b40", -- item em destaque sobre o painel
  line = "#26282e", -- linha do cursor
  border = "#43454a",
  separator = "#393b40",
  select = "#2e436e", -- item escolhido numa lista
  visual = "#214283", -- texto selecionado
  accent = "#3574f0",
  link = "#6b9bfa",
  text = "#bcbec4",
  bright = "#dfe1e5",
  dim = "#868a91",
  faint = "#6f737a",
  gutter = "#4b5059",
  comment = "#7a7e85",
  doc = "#5f826b",
  keyword = "#cf8e6d",
  string = "#6aab73",
  number = "#2aacb8",
  func = "#56a8f5",
  field = "#c77dbb",
  meta = "#b3ae60",
  type = "#16baac",
  error = "#f75464",
  warning = "#f2c55c",
  ok = "#5fad65",
  added = "#549159",
  changed = "#375fad",
}

-- arquivo vazio que marca "fundo transparente"; não existe = sólido (padrão)
local function flag()
  return vim.fn.stdpath("data") .. "/fundo_transparente"
end

function M.is_transparent()
  return vim.uv.fs_stat(flag()) ~= nil
end

local function on_colors(c)
  if vim.o.background == "light" then
    return
  end
  local p = M.palette
  c.bg, c.bg_dark, c.bg_dark1 = p.editor, p.panel, p.panel
  c.bg_float, c.bg_popup, c.bg_statusline = p.panel, p.panel, p.panel
  c.bg_sidebar = c.bg_sidebar == c.none and c.none or p.panel
  c.bg_highlight, c.bg_visual, c.bg_search = p.line, p.visual, "#114957"
  c.border, c.border_highlight = p.separator, p.border
  c.black, c.terminal_black = p.editor, p.gutter
  c.fg, c.fg_dark, c.fg_float, c.fg_sidebar, c.fg_gutter = p.text, "#a8adbd", p.bright, p.bright, p.gutter
  c.comment, c.dark3, c.dark5 = p.comment, p.faint, p.dim
  c.blue, c.blue0, c.blue1, c.blue2 = p.func, p.select, p.type, p.link
  c.blue5, c.blue6, c.blue7 = p.text, p.link, p.select
  c.cyan, c.teal = p.number, "#24a394"
  c.green, c.green1, c.green2 = p.string, p.field, p.added
  c.magenta, c.magenta2, c.purple = p.keyword, p.error, p.keyword
  c.orange, c.yellow, c.red, c.red1 = p.number, p.warning, p.error, p.error
  c.error, c.warning, c.info, c.hint, c.todo = p.error, p.warning, p.link, "#24a394", p.link
  c.git = { add = p.added, change = p.changed, delete = p.dim, ignore = p.faint }
  c.diff = { add = "#294436", delete = "#4b2f33", change = "#303c47", text = "#385570" }
  c.rainbow = { p.func, p.warning, p.string, p.number, p.field, p.keyword, p.type, p.error }
  local t = c.terminal
  t.black, t.black_bright, t.white, t.white_bright = p.editor, p.faint, p.text, p.bright
  t.red, t.green, t.yellow, t.blue = p.error, p.string, p.warning, p.func
  t.magenta, t.cyan = p.field, p.number
end

local function on_highlights(h, c)
  if vim.o.background == "light" then
    return
  end
  local p = M.palette
  local set = {
    -- código
    ["@variable"] = { fg = p.text },
    ["@variable.parameter"] = { fg = p.text },
    ["@variable.builtin"] = { fg = p.keyword },
    ["@variable.member"] = { fg = p.field },
    ["@property"] = { fg = p.field },
    ["@constructor"] = { fg = p.text },
    ["@constant"] = { fg = p.field },
    ["@constant.builtin"] = { fg = p.keyword },
    ["@module"] = { fg = p.text },
    ["@operator"] = { fg = p.text },
    ["@punctuation.delimiter"] = { fg = p.text },
    ["@punctuation.bracket"] = { fg = p.text },
    ["@punctuation.special"] = { fg = p.keyword },
    ["@function.builtin"] = { fg = p.func },
    ["@string.escape"] = { fg = p.keyword },
    ["@string.documentation"] = { fg = p.doc, italic = true },
    ["@comment.documentation"] = { fg = p.doc },
    ["@attribute"] = { fg = p.meta },
    ["@tag"] = { fg = "#d5b778" },
    ["@tag.attribute"] = { fg = p.text },
    ["@tag.delimiter"] = { fg = "#d5b778" },
    ["@lsp.type.parameter"] = { fg = p.text },
    Boolean = { fg = p.keyword },
    Constant = { fg = p.field },
    Operator = { fg = p.text },
    PreProc = { fg = p.meta },
    Statement = { fg = p.keyword },
    Keyword = { fg = p.keyword },
    Type = { fg = p.type },
    -- editor
    CursorLineNr = { fg = "#a1a3ab" },
    LineNr = { fg = p.gutter },
    LineNrAbove = { fg = p.gutter },
    LineNrBelow = { fg = p.gutter },
    WinBar = { fg = p.text, bg = p.panel },
    WinBarNC = { fg = p.dim, bg = p.panel },
    WinSeparator = { fg = p.separator },
    MatchParen = { bg = "#43454a", bold = true },
    Search = { bg = "#114957" },
    CurSearch = { bg = "#2d543f", fg = p.bright },
    IncSearch = { bg = "#2d543f", fg = p.bright },
    LspReferenceText = { bg = "#373b39" },
    LspReferenceRead = { bg = "#373b39" },
    LspReferenceWrite = { bg = "#402f33" },
    LspInlayHint = { fg = p.dim, bg = p.panel },
    Folded = { fg = p.dim, bg = p.panel },
    -- janelas flutuantes e menus
    FloatBorder = { fg = p.border, bg = p.panel },
    FloatTitle = { fg = p.bright, bg = p.panel, bold = true },
    FloatFooter = { fg = p.dim, bg = p.panel },
    Pmenu = { fg = p.text, bg = p.panel },
    PmenuSel = { bg = p.select },
    Title = { fg = p.bright, bold = true },
    Directory = { fg = p.bright },
    BlinkCmpMenu = { fg = p.text, bg = p.panel },
    BlinkCmpMenuBorder = { fg = p.border, bg = p.panel },
    BlinkCmpMenuSelection = { bg = p.select },
    BlinkCmpDocBorder = { fg = p.border, bg = p.panel },
    BlinkCmpLabelMatch = { fg = p.link, bold = true },
    -- buscas e explorador (snacks)
    SnacksPickerBorder = { fg = p.border, bg = c.bg_float },
    SnacksPickerTitle = { fg = p.bright, bg = c.bg_float, bold = true },
    SnacksPickerInputBorder = { fg = p.border, bg = c.bg_float },
    SnacksPickerInputTitle = { fg = p.bright, bg = c.bg_float, bold = true },
    SnacksPickerBoxTitle = { fg = p.bright, bg = c.bg_float, bold = true },
    SnacksPickerPrompt = { fg = p.accent },
    SnacksPickerListCursorLine = { bg = p.select },
    SnacksPickerMatch = { fg = p.link, bold = true },
    SnacksPickerDir = { fg = p.faint },
    SnacksPickerDirectory = { fg = p.bright },
    SnacksPickerTree = { fg = p.border },
    SnacksPickerTotals = { fg = p.faint },
    SnacksPickerPathHidden = { fg = p.dim },
    SnacksIndent = { fg = "#313438" },
    SnacksIndentScope = { fg = p.gutter },
    -- tela inicial
    SnacksDashboardHeader = { fg = p.accent },
    SnacksDashboardTitle = { fg = p.bright, bold = true },
    SnacksDashboardIcon = { fg = p.link },
    SnacksDashboardDesc = { fg = p.text },
    SnacksDashboardFile = { fg = p.bright },
    SnacksDashboardDir = { fg = p.faint },
    SnacksDashboardKey = { fg = p.link },
    SnacksDashboardFooter = { fg = p.dim },
    SnacksDashboardSpecial = { fg = p.link },
    -- telas próprias (base/janela_de_lista.lua e atalhos/)
    PainelSecao = { fg = p.bright, bold = true },
    PainelRegua = { fg = p.separator },
    PainelTexto = { fg = p.text },
    PainelNome = { fg = p.bright },
    ArsenalRed = { fg = p.error, bg = p.panel, bold = true }, -- título e aba do Red Team
    ArsenalBlue = { fg = p.link, bg = p.panel, bold = true }, -- e do Blue Team
    PainelDica = { fg = p.link, italic = true },
    PainelApagado = { fg = p.dim },
    PainelTecla = { fg = p.link, bg = p.panel, bold = true },
    PainelCursor = { bg = p.select },
    PainelOk = { fg = p.ok },
    PainelAviso = { fg = p.warning },
    PainelErro = { fg = p.error },
    AtalhosKey = { fg = p.link, bold = true },
    AtalhosSep = { fg = p.faint },
    AtalhosGroup = { fg = p.bright },
    AtalhosSecao = { fg = p.dim, bold = true },
  }
  for name, hl in pairs(set) do
    h[name] = hl
  end
end

--- opções do tokyonight
function M.opts()
  local transparent = M.is_transparent()
  return {
    transparent = transparent,
    styles = {
      comments = { italic = false },
      keywords = { italic = false },
      sidebars = transparent and "transparent" or "dark",
      floats = "dark", -- flutuante sempre sólido: o texto não se mistura com o código atrás
    },
    on_colors = on_colors,
    on_highlights = on_highlights,
  }
end

function M.toggle_transparent()
  local on = not M.is_transparent()
  if on then
    vim.fn.writefile({}, flag())
  else
    os.remove(flag())
  end
  require("tokyonight").setup(vim.tbl_deep_extend("force", require("tokyonight.config").options, M.opts()))
  vim.cmd.colorscheme("tokyonight")
  vim.notify("Fundo " .. (on and "transparente" or "sólido"), vim.log.levels.INFO, { title = "Aparência" })
end

--- barra de status plana, uma cor só, como a do JetBrains
function M.lualine()
  local p = M.palette
  local theme = {}
  local modes = { normal = p.link, insert = p.ok, visual = p.field, replace = p.error, command = p.warning }
  for mode, color in pairs(modes) do
    theme[mode] = {
      a = { fg = color, bg = p.panel, gui = "bold" },
      b = { fg = p.text, bg = p.panel },
      c = { fg = p.dim, bg = p.panel },
    }
  end
  theme.terminal = theme.insert
  theme.inactive = theme.normal
  return theme
end

--- abas planas; a ativa tem o traço azul embaixo
function M.bufferline()
  local p = M.palette
  local out = {}
  local function put(name, normal, visible, selected)
    out[name] = vim.tbl_extend("force", { fg = p.dim, bg = p.panel }, normal or {})
    out[name .. "_visible"] = vim.tbl_extend("force", { fg = p.text, bg = p.panel }, visible or {})
    out[name .. "_selected"] = vim.tbl_extend(
      "force",
      { fg = p.bright, bg = p.editor, bold = false, italic = false, sp = p.accent, underline = true },
      selected or {}
    )
  end
  put("buffer")
  out.background, out.buffer = out.buffer, nil
  put("close_button")
  put("numbers")
  put("duplicate", { italic = false }, { italic = false })
  put("modified", { fg = p.warning }, { fg = p.warning }, { fg = p.warning })
  put("diagnostic")
  for name, color in pairs({ error = p.error, warning = p.warning, info = p.text, hint = p.text }) do
    put(name, { fg = color }, { fg = color }, { fg = color })
    put(name .. "_diagnostic", { fg = color }, { fg = color }, { fg = color })
  end
  put("separator", { fg = p.panel }, { fg = p.panel }, { fg = p.panel })
  put("indicator", nil, nil, { fg = p.accent })
  out.indicator = nil
  out.fill = { bg = p.panel }
  out.offset_separator = { fg = p.separator, bg = p.panel }
  out.trunc_marker = { fg = p.dim, bg = p.panel }
  return out
end

return M
