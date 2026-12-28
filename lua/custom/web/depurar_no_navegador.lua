------------------------------------------------------------------
-- Apoio ao debug no navegador (configurações do nvim-dap em plugins/web.lua)
------------------------------------------------------------------
local M = {}

local chromes =
  { "google-chrome-stable", "google-chrome", "chromium", "chromium-browser", "brave-browser", "microsoft-edge" }
local is_win = vim.fn.has("win32") == 1
local is_mac = not is_win and vim.fn.has("mac") == 1

--- no macOS/Windows os navegadores ficam fora do PATH: caminhos padrão
local function first_existing(paths)
  for _, p in ipairs(paths) do
    if p and vim.uv.fs_stat(p) then
      return p
    end
  end
end

local function program_files(rel)
  return {
    (vim.env.ProgramFiles or "C:/Program Files") .. rel,
    (vim.env["ProgramFiles(x86)"] or "C:/Program Files (x86)") .. rel,
    (vim.env.LOCALAPPDATA or "") .. rel,
  }
end

--- Caminho de um navegador baseado em Chromium, se houver
function M.chrome()
  for _, bin in ipairs(chromes) do
    if vim.fn.executable(bin) == 1 then
      return vim.fn.exepath(bin)
    end
  end
  if is_mac then
    return first_existing({
      "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
      "/Applications/Chromium.app/Contents/MacOS/Chromium",
      "/Applications/Brave Browser.app/Contents/MacOS/Brave Browser",
      "/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge",
    })
  elseif is_win then
    local list = program_files("/Google/Chrome/Application/chrome.exe")
    vim.list_extend(list, program_files("/Microsoft/Edge/Application/msedge.exe"))
    return first_existing(list)
  end
end

--- Caminho do Firefox, se houver
function M.firefox()
  if vim.fn.executable("firefox") == 1 then
    return vim.fn.exepath("firefox")
  end
  if is_mac then
    return first_existing({ "/Applications/Firefox.app/Contents/MacOS/firefox" })
  elseif is_win then
    return first_existing(program_files("/Mozilla Firefox/firefox.exe"))
  end
end

function M.web_root()
  return vim.fs.root(0, { "package.json", "index.html", ".git" }) or vim.fn.getcwd()
end

--- URL provável do servidor de desenvolvimento do projeto
function M.default_url()
  local ls = package.loaded["custom.web.live_server"]
  local file = vim.api.nvim_buf_get_name(0)
  if ls and ls.port and (file == "" or vim.bo.buftype ~= "" or vim.fs.relpath(ls.root, vim.fs.normalize(file))) then
    return ls.url() -- (ligado noutro projeto não serve para este)
  end
  local root = vim.fs.root(0, { "package.json" })
  if not root then
    -- HTML/CSS/JS puro: sobe o live server (sem abrir outra aba)
    require("custom.web.live_server").start(nil, true)
    return require("custom.web.live_server").url()
  end
  local function has(f)
    return vim.uv.fs_stat(root .. "/" .. f) ~= nil
  end
  local f = io.open(root .. "/package.json")
  local pkg = f and f:read("*a") or ""
  if f then
    f:close()
  end
  if has("angular.json") then
    return "http://localhost:4200"
  elseif pkg:find('"next"') or pkg:find('"react%-scripts"') then
    return "http://localhost:3000"
  elseif pkg:find('"astro"') then
    return "http://localhost:4321"
  end
  return "http://localhost:5173" -- Vite (React, Svelte, Vue...)
end

--- Pergunta a URL (valor padrão detectado); usado como função no dap.
--- Esc cancela a depuração; apagar tudo e dar Enter usa o padrão
function M.ask_url()
  local default = M.default_url()
  local url = vim.fn.input({ prompt = "URL para depurar: ", default = default, cancelreturn = vim.NIL })
  if url == vim.NIL then
    return require("dap").ABORT
  end
  return url ~= "" and url or default
end

return M
