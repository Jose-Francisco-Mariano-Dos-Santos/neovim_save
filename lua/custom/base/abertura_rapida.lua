------------------------------------------------------------------
-- ABERTURA RÁPIDA: mostra o arquivo primeiro e liga o resto em seguida.
--
-- O LSP, os linters (que puxam o Mason) e os sinais do git não mudam o texto que aparece, mas
-- seguravam a tela no primeiro arquivo. Eles agora esperam o evento
-- `User ArquivoNaTela`, que sai logo depois de o arquivo ser desenhado. Quem usa:
-- lua/plugins/abertura.lua.
--
--   M.setup()            dispara o evento uma vez, no primeiro arquivo aberto
--   M.defer_heavy_colors() C++, TypeScript...: texto primeiro, cor completa em seguida
--   M.reuse_mason_list() o Mason lê o catálogo (0,5 MB de JSON) uma vez só
------------------------------------------------------------------
local M = {}

M.event = "ArquivoNaTela"

--- roda `fn` depois de a tela ser desenhada
local function after_draw(fn)
  local function go()
    vim.schedule(function()
      vim.cmd("redraw")
      fn()
    end)
  end
  if vim.v.vim_did_enter == 1 then
    return go()
  end
  -- VimEnter e não UIEnter: sem interface (--headless) o UIEnter não acontece
  vim.api.nvim_create_autocmd("VimEnter", { once = true, callback = go })
end

-- Linguagens em que compilar as regras do tree-sitter leva de 200 a 600 ms, uma vez
-- por sessão. É C do próprio Neovim: não dá para acelerar, só para não esperar.
M.heavy = { cpp = true, typescript = true, tsx = true, javascript = true, php = true, blade = true, sql = true }

--- Na primeira vez que uma linguagem pesada aparece, o texto é mostrado com a cor
--- simples (syntax) e a do tree-sitter entra logo depois. Das outras vezes, direto.
function M.defer_heavy_colors()
  local start = vim.treesitter.start
  local waiting, ready = {}, {} -- linguagem -> buffers esperando / já compilada
  local function lang_of(buf, lang)
    local ft = vim.bo[buf].filetype
    return lang or vim.treesitter.language.get_lang(ft) or ft
  end

  vim.treesitter.start = function(buf, lang)
    buf = (buf == nil or buf == 0) and vim.api.nvim_get_current_buf() or buf
    local l = lang_of(buf, lang)
    if not M.heavy[l] or ready[l] then
      return start(buf, lang)
    end
    if waiting[l] then
      waiting[l][buf] = lang or false
      return
    end
    waiting[l] = { [buf] = lang or false }
    after_draw(function()
      ready[l] = true
      for b, given in pairs(waiting[l]) do
        if vim.api.nvim_buf_is_valid(b) and lang_of(b, given or nil) == l then
          pcall(start, b, given or nil)
          for _, win in ipairs(vim.fn.win_findbuf(b)) do
            vim.wo[win].foldexpr = vim.wo[win].foldexpr -- calcula as dobras agora
          end
        end
      end
      waiting[l] = nil
    end)
  end

  -- as dobras também compilam regras, e são pedidas ao desenhar a tela
  local ts = rawget(_G, "LazyVim") and LazyVim.treesitter
  if type(ts) == "table" and ts.foldexpr then
    local foldexpr = ts.foldexpr
    ts.foldexpr = function()
      local l = next(waiting) and lang_of(vim.api.nvim_get_current_buf())
      return l and waiting[l] and "0" or foldexpr()
    end
  end
end

local function fire()
  after_draw(function()
    vim.api.nvim_exec_autocmds("User", { pattern = M.event, modeline = false })
    -- o nvim-lint confere no BufReadPost, que já passou para os arquivos abertos
    for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
      local buf = vim.api.nvim_win_get_buf(win)
      if vim.bo[buf].buftype == "" then
        vim.api.nvim_buf_call(buf, function()
          pcall(vim.api.nvim_exec_autocmds, "BufReadPost", { group = "nvim-lint", buffer = buf, modeline = false })
        end)
      end
    end
  end)
end

function M.setup()
  vim.api.nvim_create_autocmd({ "BufReadPost", "BufNewFile" }, {
    group = vim.api.nvim_create_augroup("custom_abertura_rapida", { clear = true }),
    once = true,
    callback = fire,
  })
end

--- Guarda a lista de pacotes já lida enquanto o arquivo do catálogo não mudar.
--- O Mason e o mason-lspconfig leem o mesmo JSON cada um por si.
function M.reuse_mason_list()
  local ok, source = pcall(require, "mason-registry.sources.github")
  if not ok or type(source.get_all_package_specs) ~= "function" or source.custom_reuse then
    return -- o Mason mudou por dentro: fica o comportamento original
  end
  source.custom_reuse = true
  local tools = require("custom.codigo.ferramentas_de_linguagem")
  tools.read_java()
  local read = source.get_all_package_specs
  local cache = {} -- arquivo -> { marca, lista }
  source.get_all_package_specs = function(self)
    local st = self.data_file and vim.uv.fs_stat(self.data_file)
    if not st then
      return read(self)
    end
    local mark = ("%d.%d.%d"):format(st.mtime.sec, st.mtime.nsec, st.size)
    local hit = cache[self.data_file]
    if not hit or hit[1] ~= mark then
      hit = { mark, tools.adjust_catalog(read(self)) }
      cache[self.data_file] = hit
    end
    return vim.list_slice(hit[2]) -- lista nova: quem ordenar não mexe na guardada
  end
end

return M
