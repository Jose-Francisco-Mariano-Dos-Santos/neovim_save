-- Código: C++ e CMake
local H = ...
local ok, section, wait, tmp, root, O, uv = H.ok, H.section, H.wait, H.tmp, H.root, H.O, vim.uv
---------------------------------------------------------------
section("C++ e CMake (funções puras)")
local CM = require("custom.codigo.cmake")
ok(
  vim.deep_equal(CM.split_args([[a "b c" 'd e' f\ g ""]]), { "a", "b c", "d e", "f g", "" }),
  "argumentos com aspas (debug = shell)",
  vim.inspect(CM.split_args([[a "b c" 'd e' f\ g ""]]))
)
local CPP = require("custom.codigo.cpp")
ok(
  CPP.param_shape({ "int a", "const std::string& nome = x" }) == CPP.param_shape({ "int", "const std::string &s" }),
  "mesma assinatura com nomes diferentes"
)
ok(CPP.param_shape({ "int a" }) ~= CPP.param_shape({ "double a" }), "sobrecarga int × double é diferente")

section("Cenários: executar arquivo (<leader>rf / <leader>rr)")
do
  local user = H.user
  local R = require("custom.codigo.runner")
  local ran
  _G.Snacks = _G.Snacks or {}
  local saved_term = Snacks.terminal
  Snacks.terminal = {
    open = function(cmd, o)
      ran = { cmd = cmd, cwd = o.cwd }
    end,
  }
  local dir = tmp .. "/runner"
  vim.fn.mkdir(dir, "p")
  -- buffer sem nome
  vim.cmd.enew()
  local r = user({}, function()
    R.run_file()
  end)
  ok(r.said("Salve o arquivo"), "arquivo sem nome: pede para salvar", r.all())
  -- linguagem sem executor
  vim.cmd.edit(vim.fn.fnameescape(dir .. "/notas.md"))
  r = user({}, function()
    R.run_file()
  end)
  ok(
    r.said("Não sei executar") and r.said("<leader>rc"),
    "linguagem sem executor: diz quais existem e o comando próprio",
    r.all()
  )
  -- programa não instalado
  vim.fn.writefile({ "print('oi')" }, dir .. "/a.py")
  vim.cmd.edit(vim.fn.fnameescape(dir .. "/a.py"))
  vim.bo.filetype = "python"
  local saved_python = O.python
  O.python = function()
    return "python-que-nao-existe"
  end
  r = user({}, function()
    R.run_file()
  end)
  O.python = saved_python
  ok(r.said("não está instalado") and r.said("DevCheck"), "interpretador ausente: diz qual e como instalar", r.all())
  -- caminho com espaço: o comando chega com aspas
  vim.fn.mkdir(dir .. "/com espaço", "p")
  vim.fn.writefile({ "int main(){return 0;}" }, dir .. "/com espaço/m.c")
  vim.cmd.edit(vim.fn.fnameescape(dir .. "/com espaço/m.c"))
  vim.bo.filetype = "c"
  ran = nil
  R.run_file()
  -- aspas simples (sh) ou duplas (Windows); o caminho pode vir "real" (/private/var no macOS)
  ok(
    ran and ran.cmd:find("(['\"])[^'\"]*com espaço[/\\]m%.c%1"),
    "caminho com espaço vai entre aspas",
    ran and ran.cmd
  )
  if ran and vim.fn.executable("gcc") == 1 and not O.is_win then
    local res = vim.system({ "sh", "-c", ran.cmd }, { cwd = ran.cwd, text = true }):wait()
    ok(res.code == 0, "o comando gerado compila e roda de verdade (gcc)", res.stderr)
  end
  Snacks.terminal = saved_term
  vim.cmd("silent! %bwipeout!")
end

section("Cenários: CMake de verdade (projeto do template)")
do
  local user = H.user
  local CMK = require("custom.codigo.cmake")
  local r = user({}, function()
    vim.cmd.enew()
    CMK.configure()
  end)
  ok(r.said("Nenhum CMakeLists.txt") and r.said("<leader>Tn"), "fora de projeto: explica e diz como criar um", r.all())
  if vim.fn.executable("cmake") == 1 and vim.fn.executable("g++") == 1 and not O.is_win then
    local T = require("custom.projetos.templates")
    vim.fn.input = function()
      return "calc"
    end
    local base = tmp .. "/cmake-e2e"
    T.process_structure(io.open(root .. "/templates/cpp/projeto-cmake.tree"):read("*a"), base)
    local main = vim.fn.glob(base .. "/calc/src/*.cpp", false, true)[1]
    vim.cmd.edit(vim.fn.fnameescape(main))
    local proj = CMK.root()
    local done
    r = user({}, function(rr)
      CMK.ensure(proj, true, function()
        done = true
      end)
      wait(function()
        return done or rr.said("erro")
      end, 120000)
    end)
    ok(
      done and vim.uv.fs_stat(CMK.build_dir(proj) .. "/compile_commands.json"),
      "configura o projeto (compile_commands.json para o clangd)",
      r.all()
    )
    local exes = done and CMK.executables(proj) or {}
    ok(#exes > 0, "lista os executáveis do projeto (add_executable)", vim.inspect(exes))
    vim.fn.input = function()
      return "demo"
    end
    vim.cmd("silent! %bwipeout!")
  end
end

section("Go: testar o pacote do arquivo atual numa pasta com espaço")
do
  local R = require("custom.codigo.runner")
  local root = H.tmp .. "/go proj"
  vim.fn.mkdir(root .. "/meu pacote", "p")
  vim.fn.writefile({ "module x" }, root .. "/go.mod")
  local cmd
  for _, p in ipairs(R.projects) do
    if p.name == "go" then
      cmd = p.test_file(root, root .. "/meu pacote/a_test.go")
    end
  end
  H.ok(cmd and cmd:find("['\"]%./meu pacote['\"]"), "go test do pacote vai entre aspas", cmd)
end
