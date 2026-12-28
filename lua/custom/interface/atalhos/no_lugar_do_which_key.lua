-- Substituto mínimo do which-key (desligado em lua/plugins/atalhos.lua) para os extras do
-- LazyVim que chamam `require("which-key").add` sem conferir se ele existe, como o de Java:
-- sem isto, o erro interrompia o resto da preparação (debug e testes). Só registra os atalhos.
local M = {}

--- aceita o mesmo formato: { "tecla", ação, desc=, mode=, buffer= }, com listas aninhadas
---@param spec table
---@param parent? table opções herdadas da lista de fora
function M.add(spec, parent)
  local opts = {}
  for _, k in ipairs({ "mode", "buffer", "desc", "expr", "nowait", "remap", "silent" }) do
    opts[k] = spec[k]
    if opts[k] == nil and parent then
      opts[k] = parent[k]
    end
  end
  if type(spec[1]) == "string" then
    if spec[2] ~= nil then -- sem ação é só o nome de um grupo
      local mode = opts.mode or "n"
      opts.mode = nil
      vim.keymap.set(mode, spec[1], spec[2], opts)
    end
    return
  end
  for _, item in ipairs(spec) do
    if type(item) == "table" then
      M.add(item, opts)
    end
  end
end

--- entra só quando o which-key de verdade não está ligado
function M.setup()
  if not (rawget(_G, "LazyVim") and LazyVim.has("which-key.nvim")) then
    package.preload["which-key"] = package.preload["which-key"] or function()
      return M
    end
  end
end

return M
