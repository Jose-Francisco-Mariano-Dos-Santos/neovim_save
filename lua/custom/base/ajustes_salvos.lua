------------------------------------------------------------------
-- BASE · AJUSTES SALVOS: escolhas por projeto guardadas num arquivo JSON do
-- stdpath("state") (projetos.json, cmake.json). Um erro no arquivo, um disco
-- desmontado ou outro Neovim aberto não podem apagar o que estava salvo:
--
--   local A = require("custom.base.ajustes_salvos").abrir(arquivo, { chave = fn })
--   A.pegar(raiz)   tabela do projeto (altere no lugar)
--   A.salvar()      grava só o que mudou aqui, por cima do que está no disco AGORA
--
-- Arquivo com erro: avisa uma vez, vale só nesta sessão e nunca é sobrescrito
-- (rodar o projeto continua funcionando).
------------------------------------------------------------------
local M = {}
local uv = vim.uv
local notify = require("custom.base.avisos_e_perguntas").notifier("Ajustes do projeto")

--- conteúdo do JSON → tabela | nil, motivo. Ausente ou vazio = {}
local function read_file(path)
  local f = io.open(path, "r")
  if not f then
    if uv.fs_stat(path) then
      return nil, "sem permissão de leitura"
    end
    return {}
  end
  local text = f:read("*a") or ""
  f:close()
  if vim.trim(text) == "" then
    return {}
  end
  local ok, data = pcall(vim.json.decode, text)
  if not ok or type(data) ~= "table" then
    return nil, ok and "não é uma lista de projetos" or tostring(data):gsub("^.-:%d+: ", "")
  end
  return data
end

--- cópia que não muda junto com a tabela (para saber o que mudou)
local function copy(v)
  return type(v) == "table" and vim.deepcopy(v) or nil
end

---@param path string
---@param opts? {chave?: fun(raiz:string):string}
function M.abrir(path, opts)
  local key_of = opts and opts.chave or function(k)
    return k
  end
  local A, data, before, warned = {}, nil, {}, false

  local function read_all()
    local raw, why = read_file(path)
    if not raw then
      if not warned then
        warned = true
        vim.schedule(function()
          notify(
            ("%s tem um erro (%s). Suas escolhas valem só nesta sessão até ele ser corrigido; nada foi apagado."):format(
              vim.fn.fnamemodify(path, ":~"),
              why
            ),
            vim.log.levels.WARN
          )
        end)
      end
      return nil
    end
    warned = false
    local out = {}
    for k, v in pairs(raw) do
      out[key_of(k)] = v
    end
    return out
  end

  local function load()
    if not data then
      data = read_all() or {}
      for k, v in pairs(data) do
        before[k] = copy(v)
      end
    end
  end

  --- ajustes de um projeto (nasce vazio)
  function A.pegar(key)
    load()
    key = key_of(key)
    if type(data[key]) ~= "table" then
      data[key] = {}
    end
    return data[key]
  end

  --- grava → true | false (arquivo com erro ou disco cheio: o do disco fica como está)
  function A.salvar()
    load()
    local disk = read_all()
    if not disk then
      return false
    end
    local tmp_dir = vim.fs.normalize(uv.fs_realpath(uv.os_tmpdir()) or uv.os_tmpdir())
    for k in pairs(disk) do
      -- pasta temporária que já sumiu não volta; o resto fica (pode ser um disco desmontado)
      if vim.startswith(k, tmp_dir .. "/") and not uv.fs_stat(k) then
        disk[k] = nil
      end
    end
    for k, v in pairs(data) do
      if not vim.deep_equal(v, before[k] or {}) then
        disk[k] = next(v) and v or nil
      end
    end
    local real = uv.fs_realpath(path) or path
    local tmp = ("%s.%d.tmp"):format(real, uv.os_getpid())
    vim.fn.mkdir(vim.fs.dirname(real), "p")
    local f = io.open(tmp, "w")
    local ok = f and f:write(next(disk) and vim.json.encode(disk) or "{}")
    ok = f and f:close() and ok
    if not (ok and uv.fs_rename(tmp, real)) then
      os.remove(tmp)
      notify("Não consegui gravar " .. vim.fn.fnamemodify(path, ":~"), vim.log.levels.WARN)
      return false
    end
    for k, v in pairs(data) do
      before[k] = copy(v)
    end
    return true
  end

  return A
end

return M
