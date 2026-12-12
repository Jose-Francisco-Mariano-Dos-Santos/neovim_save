-- Specs de plugin (lua/plugins/*.lua): o CI roda com -u NONE, então um erro de
-- sintaxe ou um require de topo quebrado num spec passava em TODOS os testes e só
-- aparecia ao abrir o Neovim. Aqui cada arquivo é carregado com dublês mínimos de
-- Snacks/LazyVim e tem de devolver uma tabela (a spec do lazy.nvim).
local H = ...
local ok, section = H.ok, H.section

section("Specs de plugin carregam e devolvem uma tabela")

-- alguns specs tocam Snacks/LazyVim no nível de módulo (keys/opts como função são
-- adiados, mas o topo do arquivo roda já). Dublês que não fazem nada.
local saved_snacks, saved_lazy = rawget(_G, "Snacks"), rawget(_G, "LazyVim")
_G.Snacks = setmetatable({}, {
  __index = function()
    return setmetatable({}, {
      __call = function()
        return nil
      end,
      __index = function()
        return function() end
      end,
    })
  end,
})
_G.LazyVim = setmetatable({ treesitter = {} }, {
  __index = function()
    return function() end
  end,
})

local dir = vim.fs.normalize(H.root .. "/lua/plugins")
local files = vim.fn.glob(dir .. "/*.lua", false, true)
ok(#files > 5, "arquivos em lua/plugins/", #files)
for _, f in ipairs(files) do
  local name = "plugins." .. vim.fn.fnamemodify(f, ":t:r")
  local chunk, lerr = loadfile(f)
  if not chunk then
    ok(false, name .. " carrega", lerr)
  else
    local good, spec = pcall(chunk)
    ok(good and type(spec) == "table", name .. " devolve uma tabela de specs", good and type(spec) or spec)
    if good and type(spec) == "table" then
      -- cada entrada é uma spec: string (nome do plugin) ou tabela com [1] string
      local shape = true
      for _, s in ipairs(spec) do
        if not (type(s) == "string" or (type(s) == "table" and (s[1] == nil or type(s[1]) == "string"))) then
          shape = false
        end
      end
      ok(shape, name .. ": cada spec é um nome de plugin ou tabela")
    end
  end
end

_G.Snacks, _G.LazyVim = saved_snacks, saved_lazy
