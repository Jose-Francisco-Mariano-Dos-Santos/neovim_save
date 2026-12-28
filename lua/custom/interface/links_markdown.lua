------------------------------------------------------------------
-- Seguir links markdown com o cursor em cima:
--   [texto](#secao)               título deste arquivo
--   [texto](outra.md#secao)       outro arquivo (caminho relativo a este)
--   [texto](main.cpp#L42)         linha 42 (também main.cpp:42)
--   [texto](exercicios/01-x/)     pasta
--   [texto](https://...)          navegador
-- Âncoras no padrão do GitHub: "## Por que isso existe?" → #por-que-isso-existe
-- (minúsculas, sem pontuação, espaço vira hífen; títulos repetidos ganham -1, -2...).
--
-- Atalhos: <CR> e gf nos .md; gx em qualquer arquivo (inclusive link em
-- comentário de código; fora de um link, o gx faz o de sempre).
-- Volta com <C-o> (o salto entra na jumplist).
------------------------------------------------------------------
local M = {}
local api = vim.api
local notify = require("custom.base.avisos_e_perguntas").notifier("Links", { id = "custom_links" })

--- Destino do link markdown que contém a coluna `col` (1-based), ou nil
function M.at(line, col)
  local init = 1
  while true do
    local s, e, target = line:find("%[[^%]]*%]%(%s*<?([^%s%)>]+)>?[^%)]*%)", init)
    if not s then
      break
    end
    if col >= s and col <= e then
      return target
    end
    init = e + 1
  end
  -- <https://...> ou URL solta
  for s, url, e in line:gmatch("()(%a[%w+.-]*://[^%s%)>\"'`]+)()") do
    if col >= s and col < e then
      return url
    end
  end
end

--- Âncora de um título, como o GitHub gera
function M.slug(text)
  text = text:gsub("%s+#+%s*$", ""):gsub("%[([^%]]*)%]%b()", "%1") -- "## x ##", [link](url)
  text = vim.fn.tolower(vim.trim(text))
  text = text:gsub("[%p]", function(c)
    return (c == "-" or c == "_") and c or ""
  end)
  -- pontuação fora do ASCII também sai ("13. IA — `<leader>a`" → "13-ia--leadera")
  for _, c in ipairs({ "—", "–", "“", "”", "‘", "’", "«", "»", "…", "·", "¿", "¡", "→", "←", "•" }) do
    text = text:gsub(vim.pesc(c), "")
  end
  return (text:gsub(" ", "-"))
end

local function decode(s)
  return (s:gsub("%%(%x%x)", function(h)
    return string.char(tonumber(h, 16))
  end))
end

--- Linha (1-based) do título com essa âncora em `lines`, ou nil
function M.heading(lines, anchor)
  anchor = vim.fn.tolower(decode(anchor))
  local seen, fence = {}, nil
  for i, l in ipairs(lines) do
    local f = l:match("^%s*(```+)") or l:match("^%s*(~~~+)")
    if f then
      if not fence then
        fence = f
      elseif f:sub(1, #fence) == fence then
        fence = nil
      end
    elseif not fence then
      local h = l:match("^%s*#+%s+(.-)%s*$")
      if h then
        local s = M.slug(h)
        local n = seen[s]
        seen[s] = (n or -1) + 1
        if (n and s .. "-" .. seen[s] or s) == anchor then
          return i
        end
      end
      -- âncoras explícitas: <a id="x"> / <a name="x"> / {#x}
      if
        l:find('id="' .. anchor .. '"', 1, true)
        or l:find('name="' .. anchor .. '"', 1, true)
        or l:find("{#" .. anchor .. "}", 1, true)
      then
        return i
      end
    end
  end
end

--- Divide o destino em { url } ou { path, line, anchor }
function M.parse(target, base_dir)
  if target:match("^%a[%w+.-]*://") or target:match("^mailto:") then
    return { url = target }
  end
  local path, anchor = target:match("^([^#]*)#?(.*)$")
  path = decode(path)
  local res = { anchor = anchor ~= "" and anchor or nil }
  if anchor:match("^L%d+") then
    res.line, res.anchor = tonumber(anchor:match("^L(%d+)")), nil
  end
  if path ~= "" then
    if path:match("^[~$]") then
      path = vim.fn.expand(path)
    end
    if not path:match("^/") and not path:match("^%a:[/\\]") then
      path = base_dir .. "/" .. path
    end
    path = vim.fs.normalize(path)
    local p, n = path:match("^(.-):(%d+)$")
    if p and not vim.uv.fs_stat(path) then
      path, res.line = p, tonumber(n)
    end
    res.path = path
  end
  return res
end

--- Segue `target` a partir do buffer atual. Devolve false se não deu.
function M.follow(target)
  local here = api.nvim_buf_get_name(0)
  local r = M.parse(target, here ~= "" and vim.fs.dirname(here) or vim.fn.getcwd())
  if r.url then
    vim.ui.open(r.url)
    return true
  end
  if r.path and not vim.uv.fs_stat(r.path) then
    notify("Não existe: " .. vim.fn.fnamemodify(r.path, ":~:."), vim.log.levels.WARN)
    return false
  end
  vim.cmd("normal! m'")
  if r.path and vim.fs.normalize(r.path) ~= vim.fs.normalize(here) then
    vim.cmd.edit(vim.fn.fnameescape(r.path))
  end
  local line = r.line
  if r.anchor then
    line = M.heading(api.nvim_buf_get_lines(0, 0, -1, false), r.anchor)
    if not line then
      notify("Título não encontrado: #" .. r.anchor, vim.log.levels.WARN)
      return false
    end
  end
  if line then
    api.nvim_win_set_cursor(0, { math.min(line, api.nvim_buf_line_count(0)), 0 })
    vim.cmd("normal! zz")
  end
  return true
end

--- Link sob o cursor; se houver, segue e devolve true
function M.under_cursor()
  local col = api.nvim_win_get_cursor(0)[2] + 1
  local target = M.at(api.nvim_get_current_line(), col)
  if target then
    M.follow(target)
    return true
  end
  return false
end

function M.setup()
  -- gx: link markdown primeiro, senão o gx original do Neovim
  local orig = vim.fn.maparg("gx", "n", false, true)
  vim.keymap.set("n", "gx", function()
    if M.under_cursor() then
      return
    end
    if orig.callback then
      orig.callback()
    else
      vim.ui.open(vim.fn.expand("<cfile>"))
    end
  end, { desc = "Abrir link sob o cursor" })

  api.nvim_create_autocmd("FileType", {
    group = api.nvim_create_augroup("custom_links", { clear = true }),
    pattern = { "markdown" },
    callback = function(ev)
      vim.keymap.set("n", "<CR>", function()
        if not M.under_cursor() then
          vim.cmd("normal! " .. vim.v.count1 .. "+")
        end
      end, { buffer = ev.buf, desc = "Seguir link" })
      vim.keymap.set("n", "gf", function()
        if not M.under_cursor() then
          vim.cmd("normal! gf")
        end
      end, { buffer = ev.buf, desc = "Seguir link / arquivo" })
    end,
  })
end

return M
