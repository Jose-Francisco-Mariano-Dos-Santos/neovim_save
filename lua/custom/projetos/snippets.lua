------------------------------------------------------------------
-- SNIPPETS PERSONALIZADOS
--
-- Arquivos: ~/.config/nvim/snippets/<filetype>.json  (formato VS Code)
--           ~/.config/nvim/snippets/all.json          (vale em qualquer arquivo)
-- O blink.cmp já lê essa pasta: digite o prefixo e o snippet aparece no
-- autocomplete. Depois de salvar/remover, o blink é recarregado na hora.
--
--   :SnippetNew   cria (no modo visual, a seleção vira o corpo)
--   :Snippets     lista/insere; <C-e> edita, <C-x> remove
--
-- No editor do corpo: $1, ${2:padrão}, ${3|a,b,c|}, $0 (cursor final),
-- $TM_FILENAME, $CURRENT_YEAR... Salve com :w, cancele com q.
------------------------------------------------------------------
local M = {}
M.dir = vim.fn.stdpath("config") .. "/snippets"

local function path_for(ft)
  return ("%s/%s.json"):format(M.dir, ft)
end

---@return table<string, {prefix:string|string[], body:string|string[], description?:string}>
function M.load(ft)
  local f = io.open(path_for(ft), "r")
  if not f then
    return {}
  end
  local text = f:read("*a")
  f:close()
  local ok, data = pcall(vim.json.decode, text)
  return ok and type(data) == "table" and data or {}
end

--- JSON com uma chave por linha (legível e fácil de versionar)
local function encode(data)
  local names = vim.tbl_keys(data)
  table.sort(names)
  local out = { "{" }
  for i, name in ipairs(names) do
    local s = data[name]
    local entry = {
      "  " .. vim.json.encode(name) .. ": {",
      '    "prefix": ' .. vim.json.encode(s.prefix) .. ",",
      '    "description": ' .. vim.json.encode(s.description or "") .. ",",
      '    "body": ' .. vim.json.encode(type(s.body) == "table" and s.body or { s.body }),
      "  }" .. (i < #names and "," or ""),
    }
    vim.list_extend(out, entry)
  end
  out[#out + 1] = "}"
  return table.concat(out, "\n") .. "\n"
end

function M.save(ft, data)
  vim.fn.mkdir(M.dir, "p")
  local f = assert(io.open(path_for(ft), "w"))
  f:write(encode(data))
  f:close()
  M.reload_blink()
end

--- Recarrega o registro de snippets do blink.cmp (inclui arquivos novos)
function M.reload_blink()
  pcall(function()
    local provider = require("blink.cmp.sources.lib").get_provider_by_id("snippets")
    local source = provider.module
    local registry = require("blink.cmp.sources.snippets.default.registry")
    -- new() re-adiciona os caminhos do friendly-snippets: tira-os para não duplicar
    local config = vim.deepcopy(source.registry.config)
    config.search_paths = vim.tbl_filter(function(path)
      return not path:match("friendly.snippets")
    end, config.search_paths)
    source.registry = registry.new(config)
    source.cache = {}
  end)
end

--- Escapa texto literal para o corpo do snippet
local function escape_body(lines)
  return vim.tbl_map(function(l)
    return (l:gsub("\\", "\\\\"):gsub("%$", "\\$"))
  end, lines)
end

--- Remove a indentação comum (snippets são reindentados na inserção)
local function dedent(lines)
  local min
  for _, l in ipairs(lines) do
    if l:match("%S") then
      local ind = #l:match("^%s*")
      min = min and math.min(min, ind) or ind
    end
  end
  if not min or min == 0 then
    return lines
  end
  return vim.tbl_map(function(l)
    return l:sub(min + 1)
  end, lines)
end

---------------------------------------------------------------
-- Editor flutuante do corpo
---------------------------------------------------------------
---@param opts {ft:string, name:string, prefix:string, prefixes?:string|string[], description:string, body:string[], old_name?:string}
local function edit_body(opts)
  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_name(buf, ("snippet://%s/%s"):format(opts.ft, opts.name))
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, opts.body)
  vim.bo[buf].buftype = "acwrite"
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].filetype = opts.ft ~= "all" and opts.ft or ""

  local win = Snacks.win({
    buf = buf,
    enter = true,
    width = 0.6,
    height = 0.5,
    border = "rounded",
    title = (" Snippet [%s] %s → %s "):format(opts.ft, opts.name, opts.prefix),
    title_pos = "center",
    footer = " $1 ${2:padrão} $0 = cursor final · :w salva · q cancela ",
    footer_pos = "center",
    wo = { number = true, wrap = false },
    keys = { q = "close" },
  })

  vim.api.nvim_create_autocmd("BufWriteCmd", {
    buffer = buf,
    callback = function()
      local data = M.load(opts.ft)
      -- o nome (= descrição) é a chave no JSON: outro snippet com o mesmo
      -- nome seria sobrescrito sem aviso
      if data[opts.name] and opts.old_name ~= opts.name then
        local msg = ("Já existe o snippet '%s' em %s.json. Sobrescrever?"):format(opts.name, opts.ft)
        if vim.fn.confirm(msg, "&Sim\n&Não", 2) ~= 1 then
          vim.notify(
            "Não salvo: mude a descrição (crie de novo com outro nome)",
            vim.log.levels.WARN,
            { title = "Snippets" }
          )
          return
        end
      end
      if opts.old_name and opts.old_name ~= opts.name then
        data[opts.old_name] = nil
      end
      data[opts.name] = {
        -- ao editar, mantém todos os prefixos (a lista original), não só o 1º
        prefix = opts.prefixes or opts.prefix,
        description = opts.description,
        body = vim.api.nvim_buf_get_lines(buf, 0, -1, false),
      }
      M.save(opts.ft, data)
      vim.bo[buf].modified = false
      vim.notify(
        ("Snippet '%s' salvo (%s → %s)"):format(opts.name, opts.ft, opts.prefix),
        vim.log.levels.INFO,
        { title = "Snippets" }
      )
      win:close()
    end,
  })
end

---------------------------------------------------------------
-- Criar
---------------------------------------------------------------
--- @param selection? string[] linhas selecionadas (modo visual)
function M.new(selection)
  local ui = require("custom.base.avisos_e_perguntas")
  local ft = vim.bo.filetype ~= "" and vim.bo.filetype or "all"
  local known = {}
  for _, x in ipairs(vim.fn.getcompletion("", "filetype")) do
    known[x] = true
  end
  -- filetype digitado errado ("pyhton") criaria um pyhton.json que nunca é usado
  local function check_ft(sft)
    if sft == "all" or known[sft] or vim.uv.fs_stat(M.dir .. "/" .. sft .. ".json") then
      return true
    end
    return false,
      ("Tipo de arquivo desconhecido: “%s” — ex: python, lua, cpp, javascript (all = todos)"):format(sft)
  end
  ui.input_valid("Filetype do snippet (all = todos): ", ft, check_ft, function(sft)
    ui.input_valid("Prefixo (o que você digita): ", "", function(prefix)
      if prefix == "" then
        return false, "Prefixo vazio: é o que você digita para o snippet aparecer (ex: fori)"
      elseif prefix:find("%s") then
        return false, "Prefixo sem espaços (ex: fori, cl-main)"
      end
      return true
    end, function(prefix)
      ui.input("Descrição: ", prefix, function(desc)
        local body = selection and escape_body(dedent(selection)) or { "$0" }
        edit_body({
          ft = sft,
          name = desc ~= "" and desc or prefix,
          prefix = prefix,
          description = desc,
          body = body,
        })
      end)
    end)
  end, { completion = "filetype" })
end

--- Usado no modo visual
function M.new_from_selection()
  local s, e = vim.fn.line("v"), vim.fn.line(".")
  if s > e then
    s, e = e, s
  end
  local lines = vim.api.nvim_buf_get_lines(0, s - 1, e, false)
  vim.api.nvim_feedkeys(vim.keycode("<Esc>"), "nx", false)
  M.new(lines)
end

---------------------------------------------------------------
-- Listar / inserir / editar / remover
---------------------------------------------------------------
function M.list()
  local ft = vim.bo.filetype
  local items = {}
  for _, sft in ipairs({ ft, "all" }) do
    if sft ~= "" then
      for name, s in pairs(M.load(sft)) do
        local body = type(s.body) == "table" and s.body or { s.body }
        local prefix = type(s.prefix) == "table" and s.prefix[1] or s.prefix
        items[#items + 1] = {
          text = prefix .. " " .. name,
          name = name,
          ft = sft,
          snippet = s,
          prefix = prefix,
          body = body,
          preview = { text = table.concat(body, "\n"), ft = sft ~= "all" and sft or nil },
        }
      end
    end
  end
  if #items == 0 then
    vim.notify(
      "Nenhum snippet personalizado para '" .. ft .. "' (crie com <leader>Ts)",
      vim.log.levels.INFO,
      { title = "Snippets" }
    )
    return
  end
  table.sort(items, function(a, b)
    return a.text < b.text
  end)

  local win = vim.api.nvim_get_current_win()
  Snacks.picker.pick({
    title = "Snippets (" .. ft .. ") · <CR> insere · <C-e> edita · <C-x> remove",
    items = items,
    format = function(item)
      return { { item.prefix, "Special" }, { "  " }, { item.name }, { "  [" .. item.ft .. "]", "Comment" } }
    end,
    preview = "preview",
    confirm = function(picker, item)
      picker:close()
      if item then
        vim.schedule(function()
          vim.api.nvim_set_current_win(win)
          vim.cmd("startinsert")
          vim.schedule(function()
            vim.snippet.expand(table.concat(item.body, "\n"))
          end)
        end)
      end
    end,
    actions = {
      snippet_edit = function(picker, item)
        picker:close()
        local s = item.snippet
        vim.schedule(function()
          edit_body({
            ft = item.ft,
            name = item.name,
            old_name = item.name,
            prefix = item.prefix,
            prefixes = s.prefix,
            description = s.description or "",
            body = item.body,
          })
        end)
      end,
      snippet_delete = function(picker, item)
        if vim.fn.confirm("Remover snippet '" .. item.name .. "'?", "&Sim\n&Não", 2) == 1 then
          local data = M.load(item.ft)
          data[item.name] = nil
          M.save(item.ft, data)
          picker:close()
          vim.notify("Snippet removido: " .. item.name, vim.log.levels.INFO, { title = "Snippets" })
        end
      end,
    },
    win = {
      input = {
        keys = {
          ["<C-e>"] = { "snippet_edit", mode = { "n", "i" } },
          ["<C-x>"] = { "snippet_delete", mode = { "n", "i" } },
        },
      },
    },
  })
end

return M
