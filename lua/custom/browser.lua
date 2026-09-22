------------------------------------------------------------------
-- Apoio ao debug no navegador (configurações do nvim-dap em plugins/web.lua)
------------------------------------------------------------------
local M = {}

local chromes = { "google-chrome-stable", "google-chrome", "chromium", "chromium-browser", "brave-browser", "microsoft-edge" }

--- Caminho de um navegador baseado em Chromium, se houver
function M.chrome()
  for _, bin in ipairs(chromes) do
    if vim.fn.executable(bin) == 1 then
      return vim.fn.exepath(bin)
    end
  end
end

function M.web_root()
  return vim.fs.root(0, { "package.json", "index.html", ".git" }) or vim.fn.getcwd()
end

--- URL provável do servidor de desenvolvimento do projeto
function M.default_url()
  local ls = package.loaded["custom.liveserver"]
  if ls and ls.port then
    return ls.url()
  end
  local root = vim.fs.root(0, { "package.json" })
  if not root then
    -- HTML/CSS/JS puro: sobe o live server (sem abrir outra aba)
    require("custom.liveserver").start(nil, true)
    return require("custom.liveserver").url()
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

--- Pergunta a URL (valor padrão detectado); usado como função no dap
function M.ask_url()
  local url = vim.fn.input("URL para depurar: ", M.default_url())
  return url ~= "" and url or M.default_url()
end

return M
