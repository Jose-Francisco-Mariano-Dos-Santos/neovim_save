------------------------------------------------------------------
-- MAPA: gera docs/mapa/ a partir do próprio código, para pessoa ou IA achar
-- o módulo certo sem abrir tudo. Nada em docs/mapa/ é escrito à mão.
--
--   nvim --headless -u NONE -l scripts/mapa.lua              gera
--   nvim --headless -u NONE -l scripts/mapa.lua --conferir   só confere (sai com 1 se estiver velho)
--
-- De cada arquivo de lua/custom/: resumo (primeiro parágrafo do cabeçalho),
-- funções públicas (M.*), dependências, quem usa e testes que citam.
-- Sem data nem número de linha: o mapa só muda quando a estrutura muda.
------------------------------------------------------------------
local M = {}

local AVISO = "<!-- Gerado por scripts/mapa.lua. Não edite: mude o código e gere de novo. -->"
local GERAR = "nvim --headless -u NONE -l scripts/mapa.lua"

local function read(path)
  local f = assert(io.open(path, "rb"))
  local s = f:read("*a"):gsub("\r\n", "\n")
  f:close()
  return s
end

--- Caminhos relativos à raiz, em ordem fixa (a do glob muda entre sistemas).
local function list(root, pattern)
  local out = {}
  for _, f in ipairs(vim.fn.glob(root .. "/" .. pattern, false, true)) do
    out[#out + 1] = vim.fs.normalize(f):sub(#root + 2)
  end
  table.sort(out)
  return out
end

--- Tira o comentário de uma linha; "--" dentro de aspas não é comentário.
local function code(line)
  local quote
  local i = 1
  while i <= #line do
    local c = line:sub(i, i)
    if quote then
      if c == "\\" then
        i = i + 1
      elseif c == quote then
        quote = nil
      end
    elseif c == '"' or c == "'" then
      quote = c
    elseif line:sub(i, i + 1) == "--" then
      return line:sub(1, i - 1)
    end
    i = i + 1
  end
  return line
end

local function short(s, max)
  s = vim.trim(s:gsub("%s+", " "))
  return vim.fn.strchars(s) > max and vim.trim(vim.fn.strcharpart(s, 0, max - 1)) .. "…" or s
end

--- `<leader>` fora de crase some no markdown (parece HTML): escapa o "<".
local function md(s)
  local out = {}
  for i, part in ipairs(vim.split(s, "`", { plain = true })) do
    out[i] = i % 2 == 0 and part or (part:gsub("<", "\\<"))
  end
  return table.concat(out, "`")
end

--- Primeiro parágrafo do cabeçalho; se ele for só um título, junta o seguinte.
function M.summary(src)
  local pars, cur = {}, {}
  local function close()
    if #cur > 0 then
      pars[#pars + 1] = table.concat(cur, " ")
    end
    cur = {}
  end
  for line in (src .. "\n"):gmatch("(.-)\n") do
    local text = line:match("^%-%-+(.*)$")
    if not text then
      break
    end
    if vim.trim(text) == "" then
      close()
    else
      cur[#cur + 1] = vim.trim(text)
    end
  end
  close()
  local s = pars[1] or ""
  if pars[2] and vim.fn.strchars(s) < 30 then
    s = s .. ": " .. pars[2]
  end
  return short(s, 300)
end

--- Funções públicas, com a primeira linha do comentário logo acima.
function M.functions(src)
  local out, first = {}, nil
  for line in (src .. "\n"):gmatch("(.-)\n") do
    local name, args = line:match("^function M[.:]([%w_.]+)(%b())")
    if not name then
      name, args = line:match("^M%.([%w_.]+) = function(%b())")
    end
    if name then
      out[#out + 1] = { name = name, args = args, doc = first and short(first, 140) or nil }
    end
    local text = line:match("^%-%-+%s*(.*)$")
    if not text then
      first = nil
    elseif text ~= "" and not text:match("^@") then
      first = first or text
    end
  end
  return out
end

--- Lê o repositório e devolve os módulos, por nome (custom.rede.tor).
function M.scan(root)
  local mods = {}
  for _, path in ipairs(list(root, "lua/custom/**/*.lua")) do
    local name = path:gsub("^lua/", ""):gsub("%.lua$", ""):gsub("/init$", ""):gsub("/", ".")
    local src = read(root .. "/" .. path)
    mods[name] = {
      name = name,
      path = path,
      area = path:match("^lua/custom/([^/]+)/"),
      summary = M.summary(src),
      functions = M.functions(src),
      deps = {},
      users = {},
      tests = {},
    }
  end
  local by_path = {}
  for _, m in pairs(mods) do
    by_path[m.path] = m
  end
  local function refs(path, add)
    local seen = {}
    for line in (read(root .. "/" .. path) .. "\n"):gmatch("(.-)\n") do
      for name in code(line):gmatch("[\"'](custom%.[%w_.]+)[\"']") do
        local m = mods[name]
        if m and m.path ~= path and not seen[name] then
          seen[name] = true
          add(m)
        end
      end
    end
  end
  for _, path in ipairs(list(root, "lua/**/*.lua")) do
    refs(path, function(m)
      table.insert(m.users, path)
      if by_path[path] then
        table.insert(by_path[path].deps, m.path)
      end
    end)
  end
  for _, path in ipairs(list(root, "tests/*.lua")) do
    refs(path, function(m)
      table.insert(m.tests, path)
    end)
  end
  for _, m in pairs(mods) do
    table.sort(m.deps)
  end
  return mods
end

local function paths(items, empty)
  if #items == 0 then
    return empty
  end
  return "`" .. table.concat(items, "`, `") .. "`"
end

--- Conteúdo de cada arquivo do mapa: { ["docs/mapa/rede.md"] = "..." }
function M.render(root)
  local areas, names = {}, {}
  for _, m in pairs(M.scan(root)) do
    if not areas[m.area] then
      areas[m.area] = {}
      names[#names + 1] = m.area
    end
    table.insert(areas[m.area], m)
  end
  table.sort(names)

  local files = {}
  local index = {
    "# Mapa do código",
    "",
    AVISO,
    "",
    "Um arquivo por área de `lua/custom/`. Abra só o da área em que vai mexer.",
    "Decisões e convenções ficam em [ARQUITETURA.md](../ARQUITETURA.md). Para gerar de novo: `" .. GERAR .. "`.",
    "",
    "“Quem usa” conta o nome do módulo escrito inteiro entre aspas; nome montado em pedaços não aparece.",
  }
  for _, area in ipairs(names) do
    local list_ = areas[area]
    table.sort(list_, function(a, b)
      return a.path < b.path
    end)
    vim.list_extend(index, { "", ("## [%s](%s.md)"):format(area, area), "" })
    local page = { "# Mapa: " .. area, "", AVISO, "", "[Índice](00-indice.md)" }
    for _, m in ipairs(list_) do
      index[#index + 1] = ("- `%s`: %s"):format(m.path, md(short(m.summary, 110)))
      vim.list_extend(page, {
        "",
        ("## `%s`"):format(m.path),
        "",
        md(m.summary),
        "",
        "- **Quem usa:** " .. paths(m.users, "ninguém pelo nome inteiro"),
        "- **Depende de:** " .. paths(m.deps, "nenhum módulo da config"),
        "- **Testes que citam:** " .. paths(m.tests, "nenhum pelo nome"),
      })
      if #m.functions > 0 then
        page[#page + 1] = "- **Funções públicas:**"
        for _, f in ipairs(m.functions) do
          page[#page + 1] = ("  - `%s%s`%s"):format(f.name, f.args, f.doc and ": " .. md(f.doc) or "")
        end
      end
    end
    files["docs/mapa/" .. area .. ".md"] = table.concat(page, "\n") .. "\n"
  end
  files["docs/mapa/00-indice.md"] = table.concat(index, "\n") .. "\n"
  return files
end

--- Arquivos do mapa que não batem com o código (velhos, faltando ou sobrando).
function M.outdated(root)
  local files, out = M.render(root), {}
  for path, text in pairs(files) do
    if not vim.uv.fs_stat(root .. "/" .. path) or read(root .. "/" .. path) ~= text then
      out[#out + 1] = path
    end
  end
  for _, path in ipairs(list(root, "docs/mapa/*.md")) do
    if not files[path] then
      out[#out + 1] = path
    end
  end
  table.sort(out)
  return out, files
end

--- Grava só o que mudou; apaga página de área que não existe mais.
function M.write(root)
  local out, files = M.outdated(root)
  vim.fn.mkdir(root .. "/docs/mapa", "p")
  for _, path in ipairs(out) do
    if files[path] then
      local f = assert(io.open(root .. "/" .. path, "wb"))
      f:write(files[path])
      f:close()
    else
      assert(os.remove(root .. "/" .. path))
    end
  end
  return out
end

-- chamado direto (nvim -l), e não por dofile() nos testes
if arg and (arg[0] or ""):match("mapa%.lua$") and (arg[0] or ""):match("scripts") then
  local root = vim.fs.dirname(vim.fs.dirname(vim.fs.normalize(vim.fn.fnamemodify(arg[0], ":p"))))
  if arg[1] == "--conferir" then
    local out = M.outdated(root)
    if #out > 0 then
      io.stdout:write("Mapa velho: " .. table.concat(out, ", ") .. "\nGere de novo: " .. GERAR .. "\n")
      os.exit(1)
    end
    io.stdout:write("Mapa em dia.\n")
  else
    local out = M.write(root)
    io.stdout:write(#out == 0 and "Mapa já estava em dia.\n" or "Atualizado: " .. table.concat(out, ", ") .. "\n")
  end
end

return M
