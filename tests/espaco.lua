-- :Espaco — tamanhos, tela e perguntas de remoção (nada é apagado de verdade aqui)
local H = ...
local ok, section, wait, tmp = H.ok, H.section, H.wait, H.tmp
local E = require("custom.manutencao.espaco_em_disco")

section("Espaço: tamanhos")
ok(
  E.human(0) == "0 B"
    and E.human(1536) == "2 KB"
    and E.human(382 * 1024 ^ 2) == "382 MB"
    and E.human(2.6 * 1024 ^ 3) == "2,6 GB"
    and E.human(120 * 1024 ^ 3) == "120 GB"
    and E.human(nil) == "?",
  "tamanho legível, com vírgula decimal",
  E.human(2.6 * 1024 ^ 3)
)
ok(
  E.parse_size("3.81GB") == 3810000000
    and E.parse_size("94.4MB") == 94400000
    and E.parse_size("2.405MB") == 2405000
    and E.parse_size("12kB") == 12000
    and E.parse_size("0B") == 0
    and E.parse_size("N/A") == nil,
  "lê os tamanhos como o Docker escreve"
)
do
  local dir = tmp .. "/espaco/cache grande"
  vim.fn.mkdir(dir, "p")
  local f = assert(io.open(dir .. "/a.bin", "w"))
  f:write(("x"):rep(300 * 1024))
  f:close()
  local got
  E.sizes({ dir, tmp .. "/espaco/nao-existe" }, function(sz)
    got = sz
  end)
  wait(function()
    return got ~= nil
  end, 20000)
  local n = got and got[vim.fs.normalize(dir)]
  ok(
    n and n >= 300 * 1024 and n < 2 * 1024 ^ 2,
    "mede uma pasta (com espaço no nome) e ignora a que não existe",
    vim.inspect(got)
  )
end

section("Espaço: tela")
local data = {
  free = 35 * 1024 ^ 3,
  docker = true,
  build_cache = 7 * 1000 ^ 3,
  mason = {
    { kind = "mason", name = "clangd", size = 225 * 1024 ^ 2, auto = true },
    { kind = "mason", name = "cpptools", size = 382 * 1024 ^ 2, auto = false },
  },
  caches = {
    {
      kind = "cache",
      name = "npm",
      size = 1.9 * 1024 ^ 3,
      path = "/home/eu/.npm",
      why = "pacotes já baixados pelo npm",
    },
  },
  images = {
    { kind = "image", id = "abc", name = "postgres:18", size = 650e6, used = true },
    { kind = "image", id = "def", name = "gvenzl/oracle-free:23-slim", size = 2.84e9, used = false },
    { kind = "image", id = "0123456789ab", name = "<none>:<none>", size = 1e6, used = false },
  },
  volumes = { { kind = "volume", name = ("f"):rep(64), size = 2.4e6, used = false } },
}
local lines, items = E.lines(data)
local text = table.concat(lines, "\n")
local function line_of(pat)
  for i, l in ipairs(lines) do
    if l:find(pat, 1, true) then
      return i, l
    end
  end
end
local i_cpp, i_clangd = line_of("cpptools"), line_of("clangd")
ok(i_cpp and i_clangd and i_cpp < i_clangd, "dentro de cada grupo, o maior vem primeiro")
ok(
  select(2, line_of("clangd")):find("↻", 1, true) and not select(2, line_of("cpptools")):find("↻", 1, true),
  "↻ marca o pacote que um extra reinstala"
)
ok(select(2, line_of("postgres:18")):find("●", 1, true), "● marca a imagem em uso")
ok(
  text:find("Livre no disco: 35,0 GB", 1, true) and text:find("Ferramentas do Neovim (Mason) · 607 MB", 1, true),
  "mostra o livre no disco e o total de cada grupo",
  lines[1]
)
ok(
  items[i_cpp].name == "cpptools" and items[line_of("oracle-free")].kind == "image" and items[line_of("Caches")] == nil,
  "cada linha de item leva ao item; título não é item"
)
local widest = 0
for _, l in ipairs(lines) do
  widest = math.max(widest, vim.fn.strdisplaywidth(l))
end
ok(widest <= 98, "nenhuma linha passa da janela (100 colunas), nem com volume de nome enorme", tostring(widest))
local sem = E.lines({ free = 1, docker = false, mason = {}, caches = {}, images = {}, volumes = {} })
ok(table.concat(sem, "\n"):find("Docker: não instalado", 1, true), "sem Docker: diz isso em vez de listar")

section("Espaço: o que cada remoção pergunta e roda")
local q, how = E.removal(data.mason[1].name == "clangd" and data.mason[1] or data.mason[2])
ok(how == "mason" and q:find("volta na próxima vez", 1, true), "Mason: avisa quando o pacote volta sozinho", q)
q, how = E.removal(data.caches[1])
ok(how == "delete" and q:find("/home/eu/.npm", 1, true), "cache: mostra a pasta que vai apagar", q)
local _, _, blocked = E.removal(items[line_of("postgres:18")])
local img_q, img_how = E.removal(items[line_of("oracle-free")])
ok(
  blocked
    and blocked:find("em uso", 1, true)
    and vim.deep_equal(img_how, { "docker", "rmi", "gvenzl/oracle-free:23-slim" }),
  "imagem em uso não é removida; a livre usa docker rmi sem forçar",
  img_q
)
local _, none_how = E.removal(items[line_of("<none>")])
ok(vim.deep_equal(none_how, { "docker", "rmi", "0123456789ab" }), "imagem sem nome é removida pelo id")
q, how = E.removal(data.volumes[1])
ok(
  q:find("Não tem como desfazer", 1, true) and how[2] == "volume",
  "volume: a pergunta avisa que são dados e não tem volta",
  q
)
local go = vim.tbl_filter(function(c)
  return c.name == "Go (módulos)"
end, E.caches)[1]
ok(go and go.clean[1] == "go", "módulos do Go são apagados pelo próprio go (arquivos somente leitura)")

H.section("Espaço: limpar cache não desinstala programa")
for _, c in ipairs(require("custom.manutencao.espaco_em_disco").caches) do
  local p = c.path:sub(#vim.fs.normalize("~") + 1)
  if p == "/.julia" or p == "/.platformio" or p == "/.cargo" or p == "/go" or p == "/.m2" or p == "/.gradle" then
    H.ok(false, c.name .. ": apagaria a ferramenta inteira", c.path)
  end
end
H.ok(true, "só pastas de cache na lista")

H.section("Espaço: o que você gerou não some junto com o cache do Neovim")
do
  local dir = tmp .. "/espaco/cache-nvim"
  for _, p in ipairs({ "luac/a", "reverso/core-1", "dap-chrome/logins" }) do
    vim.fn.mkdir(vim.fs.dirname(dir .. "/" .. p), "p")
    vim.fn.writefile({ "x" }, dir .. "/" .. p)
  end
  local real = vim.tbl_filter(function(c)
    return c.name == "Neovim (cache)"
  end, E.caches)[1]
  local gone = E.delete_cache({ path = dir, keep = real.keep })
  ok(gone and not vim.uv.fs_stat(dir .. "/luac"), "o cache de verdade é apagado")
  ok(
    vim.uv.fs_stat(dir .. "/reverso/core-1") and vim.uv.fs_stat(dir .. "/dap-chrome/logins"),
    "core dumps, cópias de memória e o perfil do Chrome ficam"
  )
  for _, name in ipairs(real.keep) do
    ok(
      vim.iter(E.caches):any(function(c)
        return vim.fs.basename(c.path) == name
      end),
      name .. ": tem linha própria na tela"
    )
  end
end
