-- Templates de IA, dados, simulação e das linguagens novas: cria pelo motor de
-- templates e roda o programa e os testes de cada um. Só dentro do container de
-- tests/linguagens.sh.
local H = dofile("/cfg/tests/helpers.lua")
local ok, section = H.ok, H.section
local T = require("custom.projetos.templates")
local uteis = require("custom.projetos.executar_e_compactar")

--- passos "make <alvo>" (o 1º make de cada projeto Python cria o .venv e instala as dependências)
local function make(...)
  return vim.tbl_map(function(target)
    return { "make " .. target, "make " .. target }
  end, { ... })
end

-- { categoria, template, { { o que confere, comando } ... }, { arquivos que o programa tem de gerar } }
local TEMPLATES = {
  { "asm", "hello-nasm", { { "make test: monta, liga e confere a saída", "make test" } } },
  { "asm", "asm-com-c", { { "make test: assembly chamado do C", "make test" }, { "make run", "make run" } } },
  {
    "rust",
    "projeto-cli",
    {
      { "cargo test", "cargo test -q" },
      { "cargo run conta o próprio Cargo.toml", "cargo run -q -- Cargo.toml | grep -q Cargo.toml" },
    },
  },
  { "zig", "projeto-zig", { { "zig build test", "zig build test" }, { "zig build run", "zig build run" } } },
  {
    "julia",
    "projeto-julia",
    {
      { "testes", "julia --project=. test/runtests.jl" },
      { "programa principal", "julia --project=. main.jl" },
    },
  },
  {
    "julia",
    "simulacao-edo",
    {
      { "testes", "julia --project=. test/runtests.jl" },
      { "simulação", "julia --project=. main.jl" },
    },
    { "saida/populacoes.csv" },
  },
  {
    "r",
    "analise-estatistica",
    {
      { "testes", "Rscript testes.R" },
      { "análise", "Rscript analise.R" },
    },
    { "saida/notas.png" },
  },
  {
    "ia",
    "classificador-sklearn",
    make("test", "run", "prever"),
    { "modelos/modelo.joblib", "modelos/metricas.json" },
  },
  { "ia", "rede-neural-pytorch", make("test", "run", "avaliar"), { "checkpoints/melhor.pt" } },
  { "ia", "reforco-gymnasium", make("test", "run", "avaliar"), { "modelos/q.npy", "saida/aprendizado.png" } },
  { "dados", "previsao-series", make("test", "run"), { "saida/previsao.csv", "saida/previsao.png" } },
  { "dados", "analise-estatistica", make("test", "run"), { "saida/analise.png" } },
  { "dados", "limpeza-dados", make("test", "run"), { "dados/limpo/pedidos.parquet", "dados/limpo/rejeitados.csv" } },
  { "dados", "teste-ab", make("test", "run", "planejar") },
  { "dados", "painel-streamlit", make("test") }, -- o teste abre a página sem navegador
  { "simulacao", "monte-carlo", make("test", "run"), { "saida/simulacao.png" } },
  { "simulacao", "eventos-discretos", make("test", "run"), { "saida/fila.png" } },
  -- make test constrói as cenas sem gravar; make run grava o vídeo
  { "simulacao", "manim-cenas", make("test", "run"), { "media/videos/cenas/480p15/GraficoComTangente.mp4" } },
  { "simulacao", "manim-simulacao", make("test", "run"), { "media/videos/cenas/480p15/PenduloComFase.mp4" } },
}

local function sh(cmd, cwd)
  local r = vim.system({ "bash", "-c", cmd }, { text = true, cwd = cwd }):wait(3600000)
  return r.code, (r.stdout or "") .. (r.stderr or "")
end

local function tail(s, n)
  local ls = vim.split(vim.trim(s), "\n")
  return table.concat(vim.list_slice(ls, math.max(1, #ls - (n or 25))), "\n      ")
end

-- os "!comando" e "?dependência" do .tree não rodam aqui (o teste roda os passos dele)
uteis.run_async = function() end
uteis.check_dependency = function() end
vim.fn.input = function()
  return "demo" -- nome do projeto ({{_ask:Projeto_}})
end

for _, t in ipairs(TEMPLATES) do
  local cat, name, steps, files = t[1], t[2], t[3], t[4] or {}
  if vim.env.SO_UM == nil or vim.env.SO_UM == "" or vim.env.SO_UM == name or vim.env.SO_UM == cat then
    section(cat .. "/" .. name)
    local path = ("/cfg/templates/%s/%s.tree"):format(cat, name)
    local f = io.open(path)
    if f then
      local base = ("%s/%s-%s"):format(H.tmp, cat, name)
      local created = T.process_structure(f:read("*a"), base)
      f:close()
      local dir = base .. "/demo"
      ok(created and #created > 0 and vim.uv.fs_stat(dir .. "/README.md"), "projeto criado pelo template")
      local all_ok = true
      for _, step in ipairs(steps) do
        if all_ok then
          local code, out = sh(step[2], dir)
          all_ok = code == 0
          ok(code == 0, step[1], "código " .. code .. "\n      " .. tail(out))
        end
      end
      if all_ok then
        for _, file in ipairs(files) do
          local st = vim.uv.fs_stat(dir .. "/" .. file)
          ok(st and st.size > 0, "gerou " .. file)
        end
      end
      vim.fn.delete(base, "rf") -- cada projeto Python tem o seu .venv: libera o disco
    else
      ok(false, "template existe", path)
    end
  end
end

io.stdout:write(("\n%d ok, %d falha(s)\n"):format(H.pass, H.fail))
os.exit(H.fail > 0 and 1 or 0)
