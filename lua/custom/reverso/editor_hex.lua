------------------------------------------------------------------
-- REVERSO · HEX: ver e alterar os bytes de um arquivo (xxd), e os campos
-- do ELF que o patchelf troca (interpretador e rpath).
--
-- Regra da config: nada é sobrescrito sem perguntar. Gravar (:w no buffer
-- hex) pergunta antes e guarda o original em <arquivo>.bak. Gravações seguidas
-- mantêm esse .bak. Se o programa foi recompilado depois da cópia, o .bak é de
-- outra versão: ele fica como está e a nova cópia vai para .bak2, .bak3…
--
--   Hex.open(caminho)      arquivo grande: pergunta o trecho (offset e tamanho)
--   Hex.patch(caminho)     patchelf: ver/trocar interpretador e rpath
------------------------------------------------------------------
local M = {}
local api, uv = vim.api, vim.uv
local Alvo = require("custom.reverso.arquivo_analisado")
local ui = require("custom.base.avisos_e_perguntas")
local notify = ui.notifier("Hex")

--- acima disto abre só um trecho (cada byte vira ~4,5 caracteres na tela)
M.max = 4 * 1024 * 1024

-- por arquivo: a cópia em uso e como o arquivo ficou na nossa última gravação
local copies = require("custom.base.ajustes_salvos").abrir(vim.fn.stdpath("state") .. "/hex-copias.json")

local function mark(path)
  local st = uv.fs_stat(path)
  return st and ("%d:%d:%d"):format(st.size, st.mtime.sec, st.mtime.nsec) or nil
end

local function same_content(a, b)
  local sa, sb = uv.fs_stat(a), uv.fs_stat(b)
  if not (sa and sb) or sa.size ~= sb.size then
    return false
  end
  local fa, fb = io.open(a, "rb"), io.open(b, "rb")
  local same = fa ~= nil and fb ~= nil
  while same do
    local x, y = fa:read(65536), fb:read(65536)
    same = x == y
    if not x then
      break
    end
  end
  if fa then
    fa:close()
  end
  if fb then
    fb:close()
  end
  return same
end

--- onde fica o original desta versão do arquivo → caminho, já existe?
function M.backup_path(path)
  local saved = copies.pegar(path)
  if saved.bak and uv.fs_stat(saved.bak) and saved.mark == mark(path) then
    return saved.bak, true -- o arquivo está como a última gravação o deixou
  end
  local n = 1
  while true do
    local bak = path .. ".bak" .. (n > 1 and n or "")
    if not uv.fs_stat(bak) then
      return bak, false
    elseif same_content(bak, path) then
      return bak, true
    end
    n = n + 1
  end
end

--- depois de gravar: lembra a cópia e como o arquivo ficou
function M.remember(path, bak)
  local saved = copies.pegar(path)
  saved.bak, saved.mark = bak, mark(path)
  copies.salvar()
end

--- cópia do original, uma por versão → caminho da cópia, se foi criada agora
function M.backup(path)
  local bak, there = M.backup_path(path)
  if there then
    return bak, false
  end
  local ok, err = uv.fs_copyfile(path, bak)
  if not ok then
    return nil, err
  end
  return bak, true
end

--- decimal ("4096") ou hexadecimal com 0x ("0x1000") → número, ou nil
function M.number(text)
  text = vim.trim(text or "")
  local n = text:match("^0[xX]%x+$") and tonumber(text:sub(3), 16) or (text:match("^%d+$") and tonumber(text))
  return n or nil
end

--- Grava os bytes do buffer hex em `path` (xxd -r escreve cada linha no offset
--- dela, sem cortar o arquivo). Só a coluna hexadecimal conta; o texto à direita não.
---@return boolean gravou
function M.write(buf, path)
  if vim.fn.confirm(
    ("Gravar os bytes alterados em %s?\nO original fica em %s"):format(
      vim.fn.fnamemodify(path, ":~"),
      vim.fs.basename((M.backup_path(path)))
    ),
    "&Sim\n&Não",
    2
  ) ~= 1 then
    notify("Nada gravado")
    return false
  end
  local bak, created = M.backup(path)
  if not bak then
    notify("Não consegui criar a cópia " .. path .. ".bak: " .. tostring(created) .. ". Nada gravado", vim.log.levels.ERROR)
    return false
  end
  local text = table.concat(api.nvim_buf_get_lines(buf, 0, -1, false), "\n") .. "\n"
  local res = vim.system({ "xxd", "-r", "-", path }, { stdin = text, text = true }):wait(30000)
  if res.code ~= 0 then
    notify("xxd -r falhou: " .. vim.trim(res.stderr or ""), vim.log.levels.ERROR)
    return false
  end
  vim.bo[buf].modified = false
  M.remember(path, bak)
  notify(
    ("Gravado em %s · original em %s%s"):format(
      vim.fs.basename(path),
      vim.fs.basename(bak),
      created and "" or " (cópia que já existia, mantida)"
    )
  )
  return true
end

local function show(path, range)
  local cmd = { "xxd" }
  if range then
    vim.list_extend(cmd, { "-s", tostring(range[1]), "-l", tostring(range[2]) })
  end
  cmd[#cmd + 1] = path
  Alvo.capture(cmd, function(out, res)
    if res.code ~= 0 then
      return notify("xxd falhou: " .. vim.trim(res.stderr or ""), vim.log.levels.ERROR)
    end
    local buf = api.nvim_create_buf(false, false)
    api.nvim_buf_set_lines(buf, 0, -1, false, vim.split((out:gsub("\n$", "")), "\n"))
    if not pcall(api.nvim_buf_set_name, buf, "hex://" .. path .. (range and ("@" .. range[1]) or "")) then
      pcall(api.nvim_buf_set_name, buf, ("hex://%s (%d)"):format(path, buf))
    end
    vim.bo[buf].buftype = "acwrite"
    vim.bo[buf].bufhidden = "wipe"
    vim.bo[buf].swapfile = false
    vim.bo[buf].filetype = "xxd"
    vim.bo[buf].modified = false
    api.nvim_create_autocmd("BufWriteCmd", {
      buffer = buf,
      callback = function()
        M.write(buf, path)
      end,
    })
    vim.cmd("botright vsplit")
    api.nvim_win_set_buf(0, buf)
    vim.wo.wrap = false
    notify("Edite os bytes e salve com :w (pergunta antes; original em .bak)")
  end)
end

function M.open(path)
  local size = (uv.fs_stat(path) or {}).size or 0
  if size <= M.max then
    return show(path)
  end
  local function check(v)
    if M.number(v) then
      return true
    end
    return false, "Número inválido: “" .. v .. "” — use decimal (4096) ou hexadecimal (0x1000)"
  end
  ui.input_valid(
    ("%s tem %s: abrir a partir de qual offset?"):format(vim.fs.basename(path), Alvo.size_text(size)),
    "0x0",
    check,
    function(off)
      ui.input_valid("Quantos bytes?", "0x10000", check, function(len)
        show(path, { M.number(off), M.number(len) })
      end)
    end
  )
end

---------------------------------------------------------------
-- patchelf
---------------------------------------------------------------
function M.patch(path)
  if Alvo.kind(path) ~= "elf" then
    return notify("patchelf: só para arquivos ELF (Linux)", vim.log.levels.WARN)
  elseif not Alvo.bin("patchelf") then
    return Alvo.missing("patchelf")
  end
  local function current(flag, cb)
    Alvo.capture({ "patchelf", flag, path }, function(out)
      cb(vim.trim(out))
    end)
  end
  local function set(flag, what, value)
    local bak, created = M.backup(path)
    if not bak then
      return notify("Não consegui criar a cópia .bak: " .. tostring(created) .. ". Nada alterado", vim.log.levels.ERROR)
    end
    Alvo.capture({ "patchelf", flag, value, path }, function(_, res)
      if res.code ~= 0 then
        return notify("patchelf falhou: " .. vim.trim(res.stderr or ""), vim.log.levels.ERROR)
      end
      M.remember(path, bak)
      notify(("%s agora é “%s” · original em %s"):format(what, value, vim.fs.basename(bak)))
    end)
  end
  vim.ui.select({ "Ver interpretador e rpath", "Trocar o interpretador (ld.so)…", "Trocar o rpath (onde procurar bibliotecas)…" }, {
    prompt = "patchelf · " .. vim.fs.basename(path),
  }, function(_, idx)
    if idx == 1 then
      current("--print-interpreter", function(interp)
        current("--print-rpath", function(rpath)
          notify(("Interpretador: %s\nrpath: %s"):format(interp ~= "" and interp or "(nenhum)", rpath ~= "" and rpath or "(nenhum)"))
        end)
      end)
    elseif idx == 2 then
      current("--print-interpreter", function(interp)
        ui.input_valid("Interpretador (caminho do ld.so)", interp, function(v)
          if v ~= "" and uv.fs_stat(v) then
            return true
          end
          return false, "Arquivo não existe: " .. v
        end, function(v)
          set("--set-interpreter", "Interpretador", v)
        end, { completion = "file" })
      end)
    elseif idx == 3 then
      current("--print-rpath", function(rpath)
        ui.input("rpath (pastas separadas por “:”; $ORIGIN = pasta do programa)", rpath, function(v)
          if v ~= "" then
            set("--set-rpath", "rpath", v)
          end
        end)
      end)
    end
  end)
end

return M
