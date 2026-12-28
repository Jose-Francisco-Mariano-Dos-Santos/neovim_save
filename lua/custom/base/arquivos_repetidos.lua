------------------------------------------------------------------
-- REPETIDOS: junta arquivos idênticos de pastas que trazem o mesmo conteúdo
-- (hardlink: o arquivo continua em cada pasta, mas ocupa o disco uma vez só).
--
-- Uso hoje: o Mason instala eslint-lsp, css-lsp, json-lsp e html-lsp cada um
-- com a sua cópia inteira do mesmo pacote npm (vscode-langservers-extracted,
-- ~95 MB cada). Depois que o Mason instala ou atualiza um deles, M.mason()
-- roda esta junção em segundo plano (outro processo: `nvim -l` este arquivo),
-- sem travar o editor. Funciona igual no Linux, macOS e Windows (NTFS).
--
-- Só junta arquivo com mesmo caminho relativo, mesmo tamanho, mesmas
-- permissões e mesmo conteúdo (comparado byte a byte). Links simbólicos ficam
-- como estão. A troca é atômica: cria o link com outro nome e renomeia por cima.
--
-- À mão:  nvim -l lua/custom/base/arquivos_repetidos.lua <pasta-referência> <pasta> [pasta...]
------------------------------------------------------------------
local M = {}
local uv = vim.uv

--- pacotes do Mason que carregam o mesmo conteúdo (o 1º que existir é a referência)
M.mason_groups = {
  { "eslint-lsp", "css-lsp", "json-lsp", "html-lsp" },
}

local CHUNK = 1024 * 1024

--- conteúdo igual? (lê aos pedaços: arquivo grande não vai inteiro para a memória)
function M.same_content(a, b)
  local fa, fb = uv.fs_open(a, "r", 0), uv.fs_open(b, "r", 0)
  local same = fa ~= nil and fb ~= nil
  local offset = 0
  while same do
    local ca, cb = uv.fs_read(fa, CHUNK, offset), uv.fs_read(fb, CHUNK, offset)
    if ca ~= cb then
      same = false
    elseif not ca or #ca == 0 then
      break
    end
    offset = offset + CHUNK
  end
  if fa then
    uv.fs_close(fa)
  end
  if fb then
    uv.fs_close(fb)
  end
  return same
end

--- Troca cada arquivo de `other` que é igual ao de mesmo caminho em `ref` por um
--- hardlink para ele. Devolve quantos arquivos e quantos bytes deixaram de ser cópia.
---@return integer files, integer bytes
function M.link_same(ref, other)
  local files, bytes = 0, 0
  for rel, kind in vim.fs.dir(other, { depth = math.huge }) do
    if kind == "file" then
      local a, b = ref .. "/" .. rel, other .. "/" .. rel
      local sa, sb = uv.fs_lstat(a), uv.fs_lstat(b)
      if
        sa
        and sb
        and sa.type == "file"
        and sa.dev == sb.dev -- hardlink só dentro do mesmo disco
        and sa.ino ~= sb.ino -- já é o mesmo arquivo
        and sa.size == sb.size
        and sa.mode == sb.mode
        and M.same_content(a, b)
      then
        local tmp = b .. ".repetido-tmp"
        uv.fs_unlink(tmp)
        if uv.fs_link(a, tmp) then
          if uv.fs_rename(tmp, b) then
            files, bytes = files + 1, bytes + sb.size
          else
            uv.fs_unlink(tmp)
          end
        end
      end
    end
  end
  return files, bytes
end

--- junta as pastas `dirs[2..]` com a `dirs[1]` (as que não existem são ignoradas)
---@return integer files, integer bytes
function M.run(dirs)
  local present = vim.tbl_filter(function(d)
    return uv.fs_stat(d) ~= nil
  end, dirs)
  local files, bytes = 0, 0
  for i = 2, #present do
    local f, b = M.link_same(present[1], present[i])
    files, bytes = files + f, bytes + b
  end
  return files, bytes
end

local pending = false

--- Chamado quando o Mason instala/atualiza `name`: se ele faz parte de um grupo,
--- junta o grupo em segundo plano (espera 3 s: atualizar todos dispara 4 eventos)
function M.mason(name)
  local group
  for _, g in ipairs(M.mason_groups) do
    if vim.tbl_contains(g, name) then
      group = g
    end
  end
  if not group or pending then
    return
  end
  pending = true
  vim.defer_fn(function()
    pending = false
    local root = vim.fn.stdpath("data") .. "/mason/packages/"
    local cmd = { vim.v.progpath, "-l", debug.getinfo(1, "S").source:sub(2) }
    for _, p in ipairs(group) do
      cmd[#cmd + 1] = root .. p
    end
    vim.system(cmd, { text = true }, function(res)
      local mb = tonumber((res.stdout or ""):match("bytes=(%d+)") or "0") / 1024 / 1024
      if res.code == 0 and mb >= 1 then
        vim.schedule(function()
          vim.notify(
            ("Mason: %.0f MB de arquivos repetidos juntados (%s)"):format(mb, table.concat(group, ", ")),
            vim.log.levels.INFO,
            { title = "Arquivos repetidos" }
          )
        end)
      end
    end)
  end, 3000)
end

-- executado via `nvim -l .../arquivos_repetidos.lua ref pasta...`
if _G.arg and _G.arg[0] and _G.arg[0]:match("arquivos_repetidos%.lua$") then
  local files, bytes = M.run(vim.list_slice(_G.arg, 1))
  io.stdout:write(("arquivos=%d bytes=%d\n"):format(files, bytes))
end

return M
