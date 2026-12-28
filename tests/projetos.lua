-- Templates de projeto
local H = ...
local ok, section, wait, tmp, root, O, uv = H.ok, H.section, H.wait, H.tmp, H.root, H.O, vim.uv
---------------------------------------------------------------
section("Templates e deploy (geração)")
local T = require("custom.projetos.templates")
vim.fn.input = function()
  return "demo"
end
require("custom.projetos.executar_e_compactar").run_async = function() end
local f = io.open(root .. "/templates/cpp/projeto-cmake.tree")
local created = T.process_structure(f:read("*a"), tmp .. "/tpl")
f:close()
ok(
  created and #created >= 3 and uv.fs_stat(tmp .. "/tpl/demo/CMakeLists.txt"),
  "template de projeto (.tree)",
  created and #created
)

---------------------------------------------------------------
section("Templates: escolha (# @escolha), #@se e #@incluir")
do
  local saved_dir, saved_confirm = T.dir, vim.fn.confirm
  T.dir = tmp .. "/tpl-dir"
  vim.fn.mkdir(T.dir .. "/servidor/_pedacos", "p")
  vim.fn.writefile(
    { "#@parte um", "linha um", "#@parte dois", "linha dois", "segunda de dois" },
    T.dir .. "/servidor/_pedacos/b.frag"
  )
  vim.fn.writefile({ "x" }, T.dir .. "/servidor/visivel.tree")
  local tree = table.concat({
    '# @escolha banco "Banco de dados": a=Banco A | b=Banco B | c=Banco C',
    "# @no-header",
    "{{_ask:Projeto_}}(",
    "  leia.txt: <<<EOF",
    "banco={{_banco_}} nome={{_banco_nome_}}",
    "#@se banco=a,b",
    "a ou b",
    "#@se banco=b",
    "so b",
    "#@fim",
    "depois do de dentro",
    "#@fim",
    "#@se banco!=a",
    "nao a",
    "#@fim",
    "#@incluir servidor/_pedacos/b.frag dois",
    "fim",
    "EOF,",
    "#@se banco=c",
    "  so-c.txt: <<<EOF",
    "c",
    "EOF",
    "#@fim",
    ")",
  }, "\n")
  local asked, title
  local function gerar(n, pasta)
    asked = 0
    vim.fn.confirm = function(msg)
      asked, title = asked + 1, msg
      return n
    end
    local made = T.process_structure(tree, tmp .. "/" .. pasta)
    local f = io.open(tmp .. "/" .. pasta .. "/demo/leia.txt")
    local text = f and f:read("*a") or ""
    if f then
      f:close()
    end
    return made, text
  end
  local made, b = gerar(2, "esc-b")
  ok(
    made and asked == 1 and title == "Banco de dados:" and b:find("banco=b nome=Banco B", 1, true),
    "pergunta uma vez e troca {{_banco_}} e {{_banco_nome_}}",
    b
  )
  ok(
    b == "banco=b nome=Banco B\na ou b\nso b\ndepois do de dentro\nnao a\nlinha dois\nsegunda de dois\nfim\n",
    "#@se (inclusive um dentro do outro), != e #@incluir de uma parte",
    b
  )
  local _, a = gerar(1, "esc-a")
  ok(
    a == "banco=a nome=Banco A\na ou b\ndepois do de dentro\nlinha dois\nsegunda de dois\nfim\n",
    "outra opção: outras linhas",
    a
  )
  local made_c, c = gerar(3, "esc-c")
  ok(
    c == "banco=c nome=Banco C\nnao a\nlinha dois\nsegunda de dois\nfim\n"
      and uv.fs_stat(tmp .. "/esc-c/demo/so-c.txt")
      and not uv.fs_stat(tmp .. "/esc-b/demo/so-c.txt")
      and #made_c == 2,
    "#@se em volta de um arquivo inteiro: o arquivo só existe naquela opção",
    c
  )
  local r = H.user({}, function()
    ok(gerar(0, "esc-esc") == nil and not uv.fs_stat(tmp .. "/esc-esc"), "Esc na escolha: cancela sem criar nada")
  end)
  ok(r.said("cancelada"), "Esc na escolha: avisa", r.all())
  local r2 = H.user({}, function()
    local bad = tree:gsub("b%.frag dois", "b.frag tres")
    vim.fn.confirm = function()
      return 1
    end
    ok(T.process_structure(bad, tmp .. "/esc-falta") == nil, "#@incluir de parte que não existe: não cria nada")
  end)
  ok(r2.said("não achei servidor/_pedacos/b.frag (parte tres)"), "…e diz qual arquivo e parte faltam", r2.all())
  local names = vim.tbl_map(function(it)
    return it.category .. "/" .. it.name
  end, T.list())
  ok(
    vim.tbl_contains(names, "servidor/visivel.tree") and #names == 1,
    "pastas que começam com _ não aparecem no seletor",
    table.concat(names, " ")
  )
  T.dir, vim.fn.confirm = saved_dir, saved_confirm
  local todos = true
  for name, t in vim.fs.dir(root .. "/templates/servidor/_bancos") do
    local text = t == "file" and io.open(root .. "/templates/servidor/_bancos/" .. name):read("*a") or ""
    for _, parte in ipairs({ "servico", "env", "env_spring", "dotenv", "cliente" }) do
      todos = todos and text:find("#@parte " .. parte .. "\n", 1, true) ~= nil
    end
  end
  ok(todos, "cada banco de templates/servidor/_bancos tem as cinco partes que os templates incluem")
end

---------------------------------------------------------------
section("Cenários: templates (erros simples)")
do
  local user = H.user
  local tree = io.open(root .. "/templates/cpp/projeto-cmake.tree"):read("*a")
  local function answers(list)
    local i = 0
    vim.fn.input = function(o)
      i = i + 1
      local a = list[i]
      if a == "ESC" then
        return type(o) == "table" and o.cancelreturn or ""
      end
      return a or "demo"
    end
    return function()
      return i
    end
  end
  -- Esc na pergunta do nome: nada é criado
  answers({ "ESC" })
  local r = user({}, function()
    ok(T.process_structure(tree, tmp .. "/tpl-esc") == nil, "Esc na pergunta: cancela")
  end)
  ok(not uv.fs_stat(tmp .. "/tpl-esc") and r.said("cancelada"), "cancelado: nenhuma pasta criada e avisa", r.all())
  -- vazio e com espaço: pergunta de novo
  local asked = answers({ "", "meu projeto", "meu-projeto" })
  T.process_structure(tree, tmp .. "/tpl-ok")
  ok(
    asked() == 3 and uv.fs_stat(tmp .. "/tpl-ok/meu-projeto/CMakeLists.txt"),
    "nome vazio ou com espaço: pergunta de novo",
    asked()
  )
  -- projeto com o mesmo nome já existe: pergunta antes de sobrescrever
  vim.fn.writefile({ "# MEU CMAKE" }, tmp .. "/tpl-ok/meu-projeto/CMakeLists.txt")
  answers({ "meu-projeto" })
  local done
  r = user({ "Manter" }, function()
    T.create_tree(tree, tmp .. "/tpl-ok", function(c)
      done = c
    end)
  end)
  ok(
    done
      and vim.fn.readfile(tmp .. "/tpl-ok/meu-projeto/CMakeLists.txt")[1] == "# MEU CMAKE"
      and r.prompts[1]:find("já existem"),
    "arquivos que já existem: pergunta e mantém os seus",
    vim.inspect(r.prompts)
  )
  answers({ "meu-projeto" })
  r = user({ "Cancelar" }, function()
    T.create_tree(tree, tmp .. "/tpl-ok", function()
      error("não devia criar")
    end)
  end)
  ok(vim.fn.readfile(tmp .. "/tpl-ok/meu-projeto/CMakeLists.txt")[1] == "# MEU CMAKE", "cancelar: nada muda")
  vim.fn.input = function()
    return "demo"
  end
end

section("Cenários: úteis (compactar, descompactar, dependência)")
do
  local user = H.user
  local U = require("custom.projetos.executar_e_compactar")
  local dir = tmp .. "/uteis"
  vim.fn.mkdir(dir, "p")
  vim.fn.writefile({ "conteudo" }, dir .. "/a.txt")
  vim.cmd.edit(vim.fn.fnameescape(dir .. "/a.txt"))
  local function wait_msg(rr, text)
    return wait(function()
      return rr.said(text)
    end, 10000)
  end
  local r = user({ "a.tar.gz" }, function(rr)
    U.compress_targz()
    wait_msg(rr, "Compactar")
  end)
  ok(uv.fs_stat(dir .. "/a.tar.gz") and r.said("✔"), "compactar .tar.gz", r.all())
  local before = uv.fs_stat(dir .. "/a.tar.gz").mtime.sec
  r = user({ "a.tar.gz", "Não" }, function()
    U.compress_targz()
  end)
  ok(
    r.prompts[2] and r.prompts[2]:find("já existe"),
    "arquivo de saída já existe: pergunta antes",
    vim.inspect(r.prompts)
  )
  ok(uv.fs_stat(dir .. "/a.tar.gz").mtime.sec == before, "respondeu Não: o arquivo antigo fica")
  vim.fn.writefile({ "NÃO PODE SUMIR" }, dir .. "/a.txt")
  r = user({ dir .. "/a.tar.gz" }, function(rr)
    U.decompress()
    wait_msg(rr, "Descompactar")
  end)
  ok(
    vim.fn.readfile(dir .. "/a/a.txt")[1] == "conteudo" and vim.fn.readfile(dir .. "/a.txt")[1] == "NÃO PODE SUMIR",
    "descompactar vai para a pasta a/ e não sobrescreve o a.txt ao lado",
    r.all()
  )
  r = user({ dir .. "/nao-existe.zip" }, function()
    U.decompress()
  end)
  ok(r.said("não encontrado"), "descompactar arquivo que não existe: diz isso", r.all())
  vim.cmd("bwipeout!")
  vim.cmd.enew()
  r = user({}, function()
    vim.api.nvim_buf_set_name(0, dir .. "/novo-nao-salvo.txt")
    U.compress_zip()
  end)
  ok(r.said("ainda não foi salvo"), "buffer novo sem salvar: explica em vez de erro do zip", r.all())
  vim.cmd("bwipeout!")
  local res
  U.check_dependency("nvim", function(good, msg)
    res = { good, msg }
  end)
  ok(
    res and res[1] and res[2]:find("binário 'nvim'"),
    "dependência sem tipo (só o nome) = programa no PATH",
    res and res[2]
  )
end

---------------------------------------------------------------
section("Snippets: todos expandem no motor do Neovim (o do blink.cmp)")
do
  local bad = {}
  local total = 0
  for _, f in ipairs(vim.fn.globpath(root .. "/snippets", "*.json", false, true)) do
    local okj, data = pcall(vim.json.decode, table.concat(vim.fn.readfile(f), "\n"))
    if not okj then
      bad[#bad + 1] = vim.fs.basename(f) .. ": JSON inválido"
    else
      for name, s in pairs(data) do
        total = total + 1
        local body = type(s.body) == "table" and table.concat(s.body, "\n") or s.body
        local buf = vim.api.nvim_create_buf(false, true)
        vim.api.nvim_set_current_buf(buf)
        local okx, err = pcall(vim.snippet.expand, body)
        local text = table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
        pcall(vim.snippet.stop)
        vim.api.nvim_buf_delete(buf, { force = true })
        -- (um "${" que sobra no texto é literal escapado de propósito, ex: `${url}` do JS)
        if not okx or text == "" then
          bad[#bad + 1] = ("%s · %s: %s"):format(vim.fs.basename(f), name, okx and "expandiu vazio" or tostring(err))
        end
      end
    end
  end
  ok(#bad == 0 and total > 40, ("%d snippets expandem sem erro"):format(total), table.concat(bad, "\n      "))
end
