-- Funções comuns dos testes. Cada tests/<área>.lua recebe esta tabela (local H = ...).
local root = vim.fs.dirname(vim.fs.dirname(vim.fs.normalize(debug.getinfo(1, "S").source:sub(2))))
vim.opt.rtp:prepend(root)

local H = { root = root, pass = 0, fail = 0 }
H.O = require("custom.base.os")

function H.ok(cond, name, detail)
  if cond then
    H.pass = H.pass + 1
    io.stdout:write("  ok    " .. name .. "\n")
  else
    H.fail = H.fail + 1
    io.stdout:write("  FALHA " .. name .. (detail and (" — " .. tostring(detail)) or "") .. "\n")
  end
end

function H.section(name)
  io.stdout:write("\n== " .. name .. "\n")
end

function H.wait(fn, ms)
  return vim.wait(ms or 15000, fn, 20)
end

--- troca funções (ex.: vim.ui.input) enquanto `fn` roda e depois devolve as originais
---@param tbl table
---@param fakes table<string, any>
function H.with(tbl, fakes, fn)
  local saved = {}
  for k, v in pairs(fakes) do
    saved[k] = tbl[k]
    tbl[k] = v
  end
  local res = { pcall(fn) }
  for k, v in pairs(saved) do
    tbl[k] = v
  end
  if not res[1] then
    error(res[2], 0)
  end
  return unpack(res, 2)
end

H.tmp = vim.fs.normalize(vim.fn.tempname())
vim.fn.mkdir(H.tmp, "p")

return H
