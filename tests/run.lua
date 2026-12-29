-- Testes da config (sem plugins): nvim --headless -u NONE -l tests/run.lua
-- Rodam no CI em Linux, macOS e Windows (.github/workflows/portabilidade.yml)
-- usando o sistema de verdade de cada máquina (portas, shell, curl...).
--
-- Um arquivo por área, na mesma divisão de lua/custom/ (veja docs/ARQUITETURA.md).
-- Só uma área:  nvim --headless -u NONE -l tests/run.lua servidores
-- caminho absoluto: uma área que falha no meio (e deixa outro :cd) não derruba as seguintes
local dir = vim.fs.dirname(vim.fs.normalize(vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p")))
local cwd0 = vim.fn.getcwd()
local H = dofile(dir .. "/helpers.lua")

io.stdout:write(("Sistema: %s · Neovim %s\n"):format(H.O.name, tostring(vim.version())))

-- a ordem importa pouco, mas base vem primeiro (confere se tudo carrega)
local areas = {
  "base",
  "mapa",
  "plugins",
  "interface",
  "atalhos",
  "telas",
  "este_pc",
  "compartilhar",
  "projetos",
  "publicar",
  "codigo",
  "ferramentas",
  "esp",
  "servidores",
  "seguranca",
  "rede",
  "web",
  "remoto",
  "bancos",
  "preparar",
  "celular",
  "escola",
  "devcheck",
  "espaco",
  "reverso",
  "arsenal",
}
-- "mapa" é ferramenta de quem desenvolve a config e fica fora do git (.gitignore)
if not vim.uv.fs_stat(dir .. "/mapa.lua") then
  areas = vim.tbl_filter(function(area)
    return area ~= "mapa"
  end, areas)
end
local only = arg and arg[1]
for _, area in ipairs(areas) do
  if not only or only == area then
    local chunk, err = loadfile(dir .. "/" .. area .. ".lua")
    local good, run_err = pcall(chunk or error, chunk and H or err)
    H.ok(good, "tests/" .. area .. ".lua rodou até o fim", run_err)
    pcall(vim.cmd.cd, vim.fn.fnameescape(cwd0))
  end
end

vim.fn.delete(H.tmp, "rf")
-- no Actions o log só abre com login; a anotação aparece para todos
if vim.env.GITHUB_ACTIONS and H.fail > 0 then
  local text = table.concat(H.failures, "\n"):gsub("%%", "%%25"):gsub("\r", ""):gsub("\n", "%%0A")
  io.stdout:write("\n::error title=Testes que falharam::" .. text .. "\n")
end
io.stdout:write(("\n%d ok, %d falha(s) · %s\n"):format(H.pass, H.fail, H.O.name))
os.exit(H.fail > 0 and 1 or 0)
