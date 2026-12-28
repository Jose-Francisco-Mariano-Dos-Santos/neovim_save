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
local CPP = require("custom.codigo.cpp_gerar_funcao")
ok(
  CPP.param_shape({ "int a", "const std::string& nome = x" }) == CPP.param_shape({ "int", "const std::string &s" }),
  "mesma assinatura com nomes diferentes"
)
ok(CPP.param_shape({ "int a" }) ~= CPP.param_shape({ "double a" }), "sobrecarga int × double é diferente")

section("C++: implementar no .cpp (<leader>ci)")
do
  -- o tree-sitter de C++ não vem no Neovim: usa o da config, se já estiver instalado
  local rtp = vim.o.runtimepath
  vim.opt.runtimepath:append(vim.fn.stdpath("data") .. "/site")
  local have = pcall(function()
    assert(vim.treesitter.language.add("cpp"))
  end)
  if not have then
    io.stdout:write("  (pulado: sem o parser de C++)\n")
  end
  if vim.env.NVIM_TESTE_CPP == "1" then -- CI: pular aqui esconderia o problema
    ok(have, "CI: o leitor de C++ foi instalado (tests/parser-cpp.sh)")
    ok(vim.fn.executable("g++") == 1, "CI: há g++ para compilar o que foi gerado")
  end
  local dir = tmp .. "/gerar funcao"
  vim.fn.mkdir(dir, "p")
  --- <leader>ci na linha do header que contém cada texto → linhas do .cpp e avisos
  local function generate(name, header, source, targets)
    vim.fn.writefile(vim.split(header, "\n"), dir .. "/" .. name .. ".hpp")
    vim.fn.delete(dir .. "/" .. name .. ".cpp")
    if source then
      vim.fn.writefile(vim.split(source, "\n"), dir .. "/" .. name .. ".cpp")
    end
    local said = {}
    for _, target in ipairs(targets) do
      vim.cmd.edit(vim.fn.fnameescape(dir .. "/" .. name .. ".hpp"))
      vim.bo.filetype = "cpp"
      vim.api.nvim_win_set_cursor(0, { 1, 0 })
      assert(vim.fn.search("\\V" .. target, "cW") > 0, target)
      local r = H.user({}, CPP.implement)
      said[#said + 1] = r.all()
      vim.cmd("stopinsert")
      if vim.api.nvim_buf_get_name(0):find("%.cpp$") then
        vim.cmd("silent write")
      end
    end
    local out = vim.fn.filereadable(dir .. "/" .. name .. ".cpp") == 1 and vim.fn.readfile(dir .. "/" .. name .. ".cpp") or {}
    vim.cmd("silent! %bwipeout!")
    return table.concat(out, "\n"), table.concat(said, "\n")
  end
  local function count(text, piece)
    return select(2, text:gsub(vim.pesc(piece), ""))
  end
  local function compiles(name)
    if vim.fn.executable("g++") == 0 then
      return true
    end
    local r = vim.system({ "g++", "-std=c++20", "-fsyntax-only", name .. ".cpp" }, { cwd = dir, text = true }):wait()
    return r.code == 0, r.stderr
  end
  if have then
    local header = [[
#pragma once
#include <functional>
#include <map>
#include <ostream>
#include <vector>
namespace banco {
constexpr int padrao_x = 3;
struct Registro { int id; };
class Conta {
public:
  struct Item { int v; };
  using Lista = std::vector<Item>;
  Conta(int a, int b = 2);
  virtual ~Conta();
  explicit operator bool() const;
  operator const char*() const;
  friend std::ostream& operator<<(std::ostream& o, const Conta& c);
  friend int conta_itens(const Conta& c, Item* it);
  void ajustar(int x = padrao_x);
  void zerar(int default_x = 0);
  Item* achar(int id);
  Lista todos(std::map<int, int> m = {}) const noexcept;
  Registro ultimo();
  Conta& operator=(const Conta& o);
  int (*pegar(int a))(double);
  int (&tabela())[3];
  void aviso(const char* fmt, ...);
  void cb(std::function<void(int)> f = [](int) {});
  auto fim() -> Item;
  int soma(int a) const;
  int soma(int a);
  virtual void pura() = 0;
  int (*ponteiro)(double);
};
Registro novo(int id);
}]]
    local targets = {
      "Conta(int a", "~Conta", "operator bool", "operator const", "void ajustar", "void zerar",
      "Item* achar", "Lista todos", "Registro ultimo", "operator=", "pegar", "tabela", "aviso", "void cb", "fim()",
      "soma(int a) const", "soma(int a);", "Registro novo",
      "operator<<", "friend int", -- por último: friend abre o namespace, e o resto passaria a ir para dentro dele
    }
    -- .cpp novo: tudo qualificado; sem o corpo, só o -fsyntax-only (faltam os return)
    H.caso("gera e compila", function()
      local out, said = generate("nova", header, nil, targets)
      local good, err = compiles("nova")
      ok(good, "tudo o que gera compila (.cpp novo)", (err or "") .. out .. said)
      ok(out:find("banco::Conta::Item* banco::Conta::achar(int id)", 1, true) or out:find("banco::Conta::Item *banco::Conta::achar(int id)", 1, true), "tipo de dentro da classe sai qualificado", out)
      ok(out:find("int (*banco::Conta::pegar(int a))(double) {", 1, true), "função que devolve ponteiro para função", out)
      ok(count(out, "soma(int a)") == 2, "soma() e soma() const são duas", out)
      -- de novo em cada uma: nada duplica
      local again = generate("nova", header, out, targets)
      ok(again == out, "repetir em todas não duplica nenhuma", again)
    end)
    H.caso("namespace já aberto no .cpp", function()
      local source = '#include "bloco.hpp"\n\nnamespace banco {\n\nint Conta::soma(int a) const {\n  return a;\n}\n\n}  // namespace banco'
      local out, said = generate("bloco", header, source, targets)
      ok(count(out, "soma(int a) const") == 1 and said:find("já existe"), "acha a que está em namespace x { }", out)
      ok(not out:find("banco::", 1, true) and count(out, "namespace banco {") == 1, "escreve dentro do bloco, sem repetir o namespace", out)
      ok(vim.endswith(out, "}\n}  // namespace banco") or vim.endswith(out, "}\n\n}  // namespace banco"), "o fim do namespace continua no fim", out)
      local good, err = compiles("bloco")
      ok(good, "tudo o que gera compila (dentro do namespace)", (err or "") .. out)
    end)
    H.caso("using namespace", function()
      local source = '#include "uso.hpp"\nusing namespace banco;\nvoid Conta::ajustar(int valor) {\n}'
      local out = generate("uso", header, source, { "void ajustar" })
      ok(out == source, "acha a que depende de using namespace", out)
    end)
    H.caso("sem namespace", function()
      local out = generate("solta", "class Conta {\npublic:\n  struct Item {};\n  Item um();\n  friend void ver(Item i);\n};\nint livre(int a = 1);", nil, { "Item um", "friend void", "int livre" })
      ok(out:find("Conta::Item Conta::um() {", 1, true) and out:find("\nvoid ver(Conta::Item i) {", 1, true) and out:find("\nint livre(int a) {", 1, true), "classe, friend e função livre sem namespace", out)
      ok(compiles("solta"), "compila")
    end)
    H.caso("recusa", function()
      local out, said = generate("recusa", header, nil, { "virtual void pura", "int (*ponteiro)" })
      ok(out == "" and said:find("pura/default/delete") and said:find("não é uma declaração de função"), "virtual pura e variável ponteiro: explica e não cria nada", said)
    end)
  end
  vim.o.runtimepath = rtp
end

section("Cenários: executar arquivo (<leader>rf / <leader>rr)")
do
  local user = H.user
  local R = require("custom.codigo.executar_projeto")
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
  -- caminho com espaço: compila fora do terminal (lista de argumentos) e o terminal só roda
  vim.fn.mkdir(dir .. "/com espaço", "p")
  vim.fn.writefile({ "int main(){return 0;}" }, dir .. "/com espaço/m.c")
  local args = R.compile_args("c", dir .. "/com espaço/m.c", { "-g" })
  ok(vim.tbl_contains(args, dir .. "/com espaço/m.c"), "compilação recebe o caminho com espaço inteiro", vim.inspect(args))
  if vim.fn.executable("gcc") == 1 and not O.is_win then
    vim.cmd.edit(vim.fn.fnameescape(dir .. "/com espaço/m.c"))
    vim.bo.filetype = "c"
    ran = nil
    R.run_file()
    wait(function()
      return ran ~= nil
    end, 30000)
    ok(ran and not ran.cmd:find("gcc") and ran.cmd:find("m['\"]?$"), "terminal roda só o programa", ran and ran.cmd)
    if ran then
      local res = vim.system({ "sh", "-c", ran.cmd }, { cwd = ran.cwd, text = true }):wait()
      ok(res.code == 0, "o programa compilado roda de verdade (gcc)", res.stderr)
    end
    -- <leader>rl: recompila o último executado, mesmo com outro arquivo aberto
    vim.fn.writefile({ "int main(){return 3;}" }, dir .. "/outro.c")
    vim.cmd.edit(vim.fn.fnameescape(dir .. "/outro.c"))
    vim.bo.filetype = "c"
    ran = nil
    R.rerun()
    wait(function()
      return ran ~= nil
    end, 30000)
    ok(ran and ran.cwd:find("com espaço", 1, true) and ran.cmd:find("m['\"]?$"), "<leader>rl recompila o último executado, não o arquivo aberto agora", ran and ran.cmd)
    vim.cmd.edit(vim.fn.fnameescape(dir .. "/com espaço/m.c"))
    vim.bo.filetype = "c"
    -- erro de compilação: quickfix com arquivo e linha, terminal não abre
    vim.fn.writefile({ "int main(){", "  return x;", "}" }, dir .. "/com espaço/m.c")
    vim.cmd("silent! edit!")
    ran = nil
    local r2 = user({}, function(rr)
      R.run_file()
      wait(function()
        return rr.said("falhou")
      end, 30000)
    end)
    local qf = vim.tbl_filter(function(i)
      return i.valid == 1 and i.type == "E"
    end, vim.fn.getqflist())
    ok(ran == nil and #qf > 0 and qf[1].lnum == 2, "erro de compilação vai para a quickfix (linha 2)", r2.all())
    vim.cmd("silent! cclose")
    -- <leader>rx e <leader>rd compilam de verdade (antes paravam mostrando o nome da pasta)
    local saved_compile, called = R.compile, nil
    R.compile = function(cmd)
      called = cmd
    end
    R.run_file_sanitize()
    ok(called and vim.tbl_contains(called, "-fsanitize=address,undefined"), "<leader>rx compila com sanitizers", vim.inspect(called))
    called = nil
    R.debug_file()
    ok(called and vim.tbl_contains(called, "-O0"), "<leader>rd compila para debug", vim.inspect(called))
    R.compile = saved_compile
  end
  Snacks.terminal = saved_term
  vim.cmd("silent! %bwipeout!")
end

section("Runner: quickfix, terminal único, projetos")
do
  local R = require("custom.codigo.executar_projeto")
  local items, errors, warnings = R.parse_errors(
    table.concat({
      "[1/2] Building CXX object CMakeFiles/main.dir/src/main.cpp.o",
      "src/main.cpp:7:3: error: 'x' was not declared in this scope",
      "/abs/a.h:2:1: warning: unused variable 'y' [-Wunused-variable]",
      "/usr/bin/ld: main.o: in function `main': undefined reference to `glfwInit'",
      "CMake Error at CMakeLists.txt:6 (find_package):",
      "collect2: error: ld returned 1 exit status",
    }, "\n"),
    "/proj"
  )
  ok(
    items[2].filename == "/proj/src/main.cpp" and items[2].lnum == 7 and items[2].col == 3 and items[2].type == "E",
    "erro do gcc: arquivo relativo vira absoluto, linha e coluna",
    vim.inspect(items[2])
  )
  ok(items[3].type == "W" and items[3].filename == "/abs/a.h", "aviso do gcc", vim.inspect(items[3]))
  ok(items[5].filename == "/proj/CMakeLists.txt" and items[5].lnum == 6, "CMake Error com arquivo e linha", vim.inspect(items[5]))
  ok(errors == 2 and warnings == 1, "conta erros com arquivo e avisos", errors .. " / " .. warnings)
  ok(items[4].type == "E" and items[6].type == "E", "linhas de erro de link ficam marcadas como erro")
  ok(items[1].valid == 0 and items[1].text:find("Building"), "linha de progresso fica como texto")

  -- terminal único: a 2ª execução fecha a 1ª
  _G.Snacks = _G.Snacks or {}
  local saved = Snacks.terminal
  local closed = 0
  Snacks.terminal = {
    open = function()
      local buf = vim.api.nvim_create_buf(false, true)
      return {
        buf = buf,
        valid = function()
          return true
        end,
        close = function()
          closed = closed + 1
        end,
      }
    end,
  }
  R.exec("echo 1", H.tmp)
  R.exec("echo 2", H.tmp)
  ok(closed == 1, "rodar de novo fecha o terminal anterior (não acumula)", closed)
  R.close_term()
  Snacks.terminal = saved

  -- PlatformIO vence o CMake na mesma pasta (ESP-IDF)
  local pio = H.tmp .. "/pio proj"
  vim.fn.mkdir(pio .. "/src", "p")
  vim.fn.writefile({ "[env:esp32dev]" }, pio .. "/platformio.ini")
  vim.fn.writefile({ "cmake_minimum_required(VERSION 3.16)" }, pio .. "/CMakeLists.txt")
  vim.fn.writefile({ "void setup(){}" }, pio .. "/src/main.cpp")
  vim.cmd.edit(vim.fn.fnameescape(pio .. "/src/main.cpp"))
  local p = R.detect()
  ok(p and p.name == "platformio", "platformio.ini: projeto ESP32 (não cmake)", p and p.name)
  vim.cmd("silent! %bwipeout!")

  -- clangd em arquivo avulso recebe as flags do runner; em projeto, não
  local sent
  local fake = {
    notify = function(_, method, params)
      sent = { method = method, params = params }
    end,
  }
  local lone = H.tmp .. "/avulso/a.cpp"
  vim.fn.mkdir(vim.fs.dirname(lone), "p")
  vim.fn.writefile({ "int main(){}" }, lone)
  vim.cmd.edit(vim.fn.fnameescape(lone))
  vim.bo.filetype = "cpp"
  R.clangd_single(fake, 0)
  local ch = sent and sent.params.settings.compilationDatabaseChanges[vim.api.nvim_buf_get_name(0)]
  ok(
    ch and vim.tbl_contains(ch.compilationCommand, "-std=c++20"),
    "clangd: arquivo avulso usa -std=c++20 (igual ao <leader>rf)",
    vim.inspect(sent)
  )
  sent = nil
  vim.cmd.edit(vim.fn.fnameescape(pio .. "/src/main.cpp"))
  vim.bo.filetype = "cpp"
  ok(not R.clangd_single(fake, 0) and sent == nil, "clangd: arquivo de projeto não recebe flags do runner")
  vim.cmd("silent! %bwipeout!")
end

section("Maven, Gradle e painel de Projeto (<leader>r)")
do
  local R = require("custom.codigo.executar_projeto")
  -- erros de Maven, Kotlin e Go viram itens com arquivo e linha
  local items = R.parse_errors(table.concat({
    "[ERROR] /p/src/main/java/app/Main.java:[5,9] cannot find symbol",
    "[WARNING] /p/src/main/java/app/Main.java:[7,1] deprecated",
    "e: file:///p/src/main/kotlin/A.kt:3:5 Unresolved reference: x",
    "./main.go:12:2: undefined: foo",
  }, "\n"), "/p")
  ok(items[1].filename == "/p/src/main/java/app/Main.java" and items[1].lnum == 5 and items[1].col == 9 and items[1].type == "E", "erro do Maven", vim.inspect(items[1]))
  ok(items[2].type == "W", "aviso do Maven", vim.inspect(items[2]))
  ok(items[3].filename == "/p/src/main/kotlin/A.kt" and items[3].lnum == 3, "erro do Kotlin (Gradle)", vim.inspect(items[3]))
  ok(items[4].filename == "/p/main.go" and items[4].lnum == 12, "erro do Go", vim.inspect(items[4]))

  -- argumentos e entrada no jeito de cada ferramenta
  local s = { args = "a b", input = "/p/in.txt" }
  ok(R.apply_io("mvn exec:java", s, "maven"):find("-Dexec.args=a b", 1, true), "Maven: -Dexec.args", R.apply_io("mvn exec:java", s, "maven"))
  ok(R.apply_io("gradle run", s, "gradle"):find("--args=a b", 1, true), "Gradle: --args", R.apply_io("gradle run", s, "gradle"))
  ok(R.apply_io("npm run dev", s, "npm"):find(" -- a b", 1, true), "npm: -- args")
  ok(R.apply_io("go run .", s):find("< '/p/in.txt'", 1, true) or O.is_win, "entrada vira < arquivo", R.apply_io("go run .", s))

  -- Maven sem mainClass: acha a classe com main()
  local mv = H.tmp .. "/maven simples"
  vim.fn.mkdir(mv .. "/src/main/java/com/ex", "p")
  vim.fn.writefile({ "<project><modelVersion>4.0.0</modelVersion></project>" }, mv .. "/pom.xml")
  vim.fn.writefile({ "package com.ex;", "public class App {", "  public static void main(String[] a) {}", "}" }, mv .. "/src/main/java/com/ex/App.java")
  vim.fn.writefile({ "package com.ex;", "class Util {}" }, mv .. "/src/main/java/com/ex/Util.java")
  ok(vim.deep_equal(R.java_mains(mv), { "com.ex.App" }), "acha a classe com main()", vim.inspect(R.java_mains(mv)))
  R.settings(mv).main = nil
  local done
  R.choose_main(mv, function()
    done = true
  end)
  ok(done and R.settings(mv).main == "com.ex.App", "uma classe só: usa sem perguntar", R.settings(mv).main)

  -- .class com erro gerado pelo jdtls: apagado antes do Maven compilar (senão o Maven diz "ok")
  vim.fn.mkdir(mv .. "/target/classes/com/ex", "p")
  vim.fn.writefile({ "\202\254\186\190 java/lang/Error Unresolved compilation problem: x" }, mv .. "/target/classes/com/ex/App.class")
  vim.fn.writefile({ "\202\254\186\190 ok" }, mv .. "/target/classes/com/ex/Util.class")
  ok(R.purge_broken_classes(mv) == 1 and not uv.fs_stat(mv .. "/target/classes/com/ex/App.class") and uv.fs_stat(mv .. "/target/classes/com/ex/Util.class"),
    "apaga só o .class com erro do jdtls")
  -- o Maven repete cada erro no resumo: conta uma vez
  local _, dup = R.parse_errors("[ERROR] /p/A.java:[1,1] x\n[ERROR] /p/A.java:[1,1] x", "/p")
  ok(dup == 1, "erro repetido do Maven conta uma vez", dup)

  -- <leader>r r num Maven: compila fora do terminal, depois roda exec:java com a classe
  vim.cmd.edit(vim.fn.fnameescape(mv .. "/src/main/java/com/ex/App.java"))
  local saved_compile, saved_exec = R.compile, R.exec
  local compiled, ran
  R.compile = function(cmd, _, _, on_ok)
    compiled = cmd
    on_ok()
  end
  R.exec = function(cmd)
    ran = cmd
    R.last = { cmd = cmd }
  end
  R.action("run")
  R.compile, R.exec = saved_compile, saved_exec
  ok(compiled and compiled[#compiled] == "compile", "Maven: compila antes (erros na quickfix)", vim.inspect(compiled))
  ok(ran and ran:find("exec:java") and ran:find("-Dexec.mainClass=com.ex.App", 1, true), "Maven: roda a classe achada", ran)

  -- painel: nenhuma linha passa da borda (projeto Maven, C++ avulso e sem projeto)
  local P = require("custom.codigo.painel_do_projeto")
  local function fits(label)
    local ctx = P.context()
    local lines = P.lines(ctx, P.width)
    local worst = 0
    for _, l in ipairs(lines) do
      worst = math.max(worst, vim.fn.strdisplaywidth(l))
    end
    ok(worst <= P.width - 2, "painel (" .. label .. ") cabe na caixa", worst .. " > " .. (P.width - 2))
    return lines
  end
  local lines = fits("Maven")
  -- pasta comprida (tmp do macOS/Windows): corta pela esquerda e mantém o fim
  local long = P.lines({ project = R.projects[1], root = "/" .. string.rep("pasta-longa/", 12) .. "fim-do-projeto", file = "", ft = "" }, P.width)
  local pasta = vim.tbl_filter(function(l)
    return l:find("Pasta")
  end, long)[1]
  ok(pasta and pasta:find("…", 1, true) and pasta:find("fim%-do%-projeto$") and vim.fn.strdisplaywidth(pasta) <= P.width - 2,
    "pasta comprida: '…/fim-do-projeto' dentro da caixa", pasta)
  ok(lines[1]:find("Maven") and table.concat(lines, "\n"):find("com.ex.App", 1, true), "painel mostra Maven e a classe", table.concat(lines, "\n"))
  local keys = vim.tbl_map(function(a)
    return a[1]
  end, P.actions(P.context()))
  ok(vim.tbl_contains(keys, "m") and vim.tbl_contains(keys, "r") and vim.tbl_contains(keys, "b"), "painel Maven: r, b e m", table.concat(keys, " "))
  vim.fn.mkdir(H.tmp .. "/solto", "p")
  vim.fn.writefile({ "int main(){}" }, H.tmp .. "/solto/q.cpp")
  vim.cmd.edit(vim.fn.fnameescape(H.tmp .. "/solto/q.cpp"))
  vim.bo.filetype = "cpp"
  lines = fits("C++ avulso")
  keys = vim.tbl_map(function(a)
    return a[1]
  end, P.actions(P.context()))
  for _, k in ipairs({ "r", "b", "t", "T", "f", "i", "x", "X", "d", "s", "c", "l" }) do
    ok(vim.tbl_contains(keys, k), "letra " .. k .. " do antigo <leader>r" .. k .. " existe no painel")
  end
  vim.cmd.enew()
  fits("sem arquivo")
  vim.cmd("silent! %bwipeout!")
end

section("Aprender (:Aprender / <leader>aL): pasta do curso")
do
  local A = require("custom.codigo.aprender")
  ok(A.slug("C++") == "cpp" and A.slug("C#") == "csharp" and A.slug(" Spring Boot ") == "spring-boot"
    and A.slug("Programação em Áudio") == "programacao-em-audio", "nomes de pasta", A.slug("Programação em Áudio"))
  ok(A.desktop() ~= "" and A.base():find("/aprender$"), "área de trabalho do sistema + /aprender", A.base())
  local base = H.tmp .. "/aprender teste"
  local dir = A.prepare("C++", base)
  ok(dir == base .. "/cpp" and uv.fs_stat(dir .. "/aulas") and uv.fs_stat(dir .. "/exercicios"), "cria a pasta do curso", dir)
  local claude = table.concat(vim.fn.readfile(dir .. "/CLAUDE.md"), "\n")
  ok(claude:find("^# Professor de C%+%+") and claude:find("diagnóstico") and claude:find("sem as respostas")
    and not claude:find("{{assunto}}", 1, true), "CLAUDE.md com as regras do professor para C++")
  local okj, settings = pcall(vim.json.decode, table.concat(vim.fn.readfile(dir .. "/.claude/settings.json"), "\n"))
  ok(okj and vim.tbl_contains(settings.permissions.allow, "Edit(./**)"), "permissão de escrever só na pasta do curso", vim.inspect(settings))
  -- não sobrescreve o que o aluno (ou o professor) já mudou
  vim.fn.writefile({ "# Professor de C++", "minha regra" }, dir .. "/CLAUDE.md")
  A.prepare("C++", base)
  ok(vim.fn.readfile(dir .. "/CLAUDE.md")[2] == "minha regra", "abrir de novo não apaga o CLAUDE.md editado")
  -- o que abre em cima: sem aula → CLAUDE.md; com plano → PLANO.md; com aulas → a mais recente
  ok(A.current_file(dir) == dir .. "/CLAUDE.md", "curso novo abre o CLAUDE.md")
  ok(A.first_prompt(dir):find("diagnóstico"), "curso novo começa pelo diagnóstico")
  vim.fn.writefile({ "# Plano" }, dir .. "/PLANO.md")
  ok(A.current_file(dir) == dir .. "/PLANO.md" and A.first_prompt(dir):find("PROGRESSO"), "com plano: abre o plano e retoma")
  vim.fn.writefile({ "# 1" }, dir .. "/aulas/01-binario.md")
  vim.fn.writefile({ "# 2" }, dir .. "/aulas/02-cpu.md")
  ok(A.current_file(dir) == dir .. "/aulas/02-cpu.md", "com aulas: abre a mais recente")
  vim.fn.writefile({ "# 99" }, dir .. "/aulas/99-quase.md")
  vim.fn.writefile({ "# 100" }, dir .. "/aulas/100-depois.md")
  ok(A.current_file(dir) == dir .. "/aulas/100-depois.md", "aula 100 vem depois da 99", A.current_file(dir))

  -- nome que não vira pasta: nada é criado (antes gravava CLAUDE.md solto em aprender/)
  local vazio = H.tmp .. "/aprender vazio"
  ok(A.prepare("...", vazio) == nil and A.prepare("日本語", vazio) == nil and not uv.fs_stat(vazio .. "/CLAUDE.md")
    and not uv.fs_stat(vazio .. "/aulas"), "nome sem letra nem número não cria nada")
  local avisos = H.user({}, function()
    A.start("...")
  end)
  ok(#avisos.msgs == 1 and avisos.said("nome de pasta"), "…e :Aprender avisa o que fazer", avisos.all())

  -- retomar vai pela pasta, mesmo com o título do CLAUDE.md editado
  local base2 = H.tmp .. "/aprender titulo"
  local d2 = A.prepare("C++", base2)
  vim.fn.writefile({ "# Professor de C++ moderno", "regra minha" }, d2 .. "/CLAUDE.md")
  local achou = A.find("C++ moderno", base2)
  ok(achou and achou.dir == d2 and A.find("cpp", base2).dir == d2 and A.find("C++", base2).dir == d2,
    "acha o curso pelo título editado, pela pasta e pelo nome original", vim.inspect(achou))
  ok(A.find("Java", base2) == nil, "assunto que não existe não é confundido com outro")
  ok(A.prepare(achou.title, base2, achou.dir) == d2 and not uv.fs_stat(base2 .. "/cpp-moderno"),
    "retomar com o título editado não cria uma segunda pasta")

  -- regras novas na config chegam aos cursos antigos, sem apagar nada sem perguntar
  local base3 = H.tmp .. "/aprender regras"
  local d3 = A.prepare("Go", base3)
  ok(A.rules_state(d3) == "igual", "curso recém-criado: regras iguais às da config")
  local antigas = A.protocol
  A.protocol = antigas .. "\n## Regra nova\n- vale para {{assunto}}\n"
  ok(A.rules_state(d3) == "antigo", "regras mudaram e o CLAUDE.md nunca foi editado", A.rules_state(d3))
  A.rules_keep(d3)
  ok(A.rules_state(d3) == "mantido" and not table.concat(vim.fn.readfile(d3 .. "/CLAUDE.md"), "\n"):find("Regra nova"),
    "manter: o arquivo fica como está e não pergunta de novo")
  A.protocol = antigas .. "\n## Outra regra\n"
  vim.fn.writefile({ "# Professor de Go", "regra minha" }, d3 .. "/CLAUDE.md")
  ok(A.rules_state(d3) == "editado", "regras mudaram de novo e o CLAUDE.md foi editado à mão", A.rules_state(d3))
  A.rules_update(d3)
  local novo = table.concat(vim.fn.readfile(d3 .. "/CLAUDE.md"), "\n")
  ok(novo:find("^# Professor de Go") and novo:find("Outra regra") and A.rules_state(d3) == "igual",
    "atualizar: CLAUDE.md com as regras novas, para o mesmo assunto")
  ok(vim.fn.readfile(d3 .. "/CLAUDE.md.bak")[2] == "regra minha", "…e o anterior fica em CLAUDE.md.bak")
  -- curso de antes desta checagem (sem a cópia das regras): trata como editado, nunca troca calado
  vim.fn.delete(d3 .. "/.claude/regras-da-config.md")
  vim.fn.writefile({ "# Professor de Go", "regras de uma versão antiga" }, d3 .. "/CLAUDE.md")
  ok(A.rules_state(d3) == "editado", "curso antigo sem registro das regras: pergunta com o padrão em manter")
  A.protocol = antigas

  -- Área de trabalho movida para o OneDrive (Windows): ~/Desktop não existe, a do OneDrive sim
  local casa, nuvem = H.tmp .. "/perfil", H.tmp .. "/perfil/OneDrive"
  vim.fn.mkdir(nuvem .. "/Desktop", "p")
  ok(A.desktop_in(casa, { nuvem }) == nuvem .. "/Desktop", "área de trabalho no OneDrive é achada", A.desktop_in(casa, { nuvem }))
  ok(A.desktop_in(casa, {}) == nil, "sem OneDrive e sem ~/Desktop: nenhuma (cai no padrão)")
  vim.fn.mkdir(casa .. "/Desktop", "p")
  ok(A.desktop_in(casa, { nuvem }) == casa .. "/Desktop", "a do perfil, quando existe, vem primeiro")
  ok(A.desktop() == A.desktop() and uv.fs_stat(vim.fs.dirname(A.desktop())), "pergunta ao sistema uma vez e guarda", A.desktop())

  -- curso que já tem aba: acha a aba em vez de abrir outra
  vim.cmd("tabnew")
  vim.t.aprender_dir = d3
  local aba = vim.api.nvim_get_current_tabpage()
  vim.cmd("tabfirst")
  ok(A.tab_of(d3) == aba and A.tab_of(d2) == nil, "acha a aba do curso aberto (e só a dele)")
  vim.cmd("tabonly")
  ok(A.tab_of(d3) == nil, "aba fechada: o curso volta a abrir numa aba nova")
end

section("Windows e macOS simulados (rodam em qualquer sistema)")
do
  local R = require("custom.codigo.executar_projeto")
  local CMK = require("custom.codigo.cmake")
  local was_win = O.is_win
  local good, err = pcall(function()
    O.is_win = true
    -- mvn/gradle/npm no Windows são .cmd/.bat: o vim.system só roda via cmd.exe /c
    local cmd = R.system_cmd({ "mvn", "-B", "compile" }, H.tmp, function()
      return "C:/maven/bin/mvn.cmd"
    end)
    ok(vim.deep_equal(cmd, { "cmd.exe", "/d", "/c", "C:/maven/bin/mvn.cmd", "-B", "compile" }), "Windows: mvn.cmd via cmd.exe /c", vim.inspect(cmd))
    cmd = R.system_cmd({ "cmake", "--build" }, H.tmp, function()
      return "C:/cmake/bin/cmake.exe"
    end)
    ok(cmd and cmd[1] == "C:/cmake/bin/cmake.exe", "Windows: .exe roda direto", vim.inspect(cmd))
    ok(R.system_cmd({ "nao-existe" }, H.tmp, function()
      return ""
    end) == nil, "programa ausente: nil (vira aviso do DevCheck)")
    -- wrapper do projeto (mvnw.cmd) é da pasta do projeto, não do cwd do Neovim
    local wp = H.tmp .. "/win maven"
    vim.fn.mkdir(wp, "p")
    vim.fn.writefile({ "<project/>" }, wp .. "/pom.xml")
    vim.fn.writefile({ "@echo off" }, wp .. "/mvnw.cmd")
    local maven
    for _, p in ipairs(R.projects) do
      if p.name == "maven" then
        maven = p
      end
    end
    local list = maven.compile(wp)
    ok(list[1] == "mvnw.cmd", "Windows: Maven usa mvnw.cmd do projeto", vim.inspect(list))
    cmd = R.system_cmd(list, wp)
    ok(cmd and cmd[1] == "cmd.exe" and cmd[4] == vim.fs.normalize(wp .. "/mvnw.cmd"), "Windows: mvnw.cmd roda via cmd.exe", vim.inspect(cmd))
    -- executável do CMake: cmd.exe não aceita "./" nem "/"
    local cp = H.tmp .. "/win cmake"
    vim.fn.mkdir(cp, "p")
    vim.fn.writefile({ "project(x)" }, cp .. "/CMakeLists.txt")
    local line = CMK.run_cmd(cp, { path = cp .. "/build/bin/demo.exe" })
    ok(line == [["build\bin\demo.exe"]], "Windows: alvo do CMake roda como build\\bin\\demo.exe", line)
    -- link simbólico exige admin no Windows: copia o compile_commands.json
    vim.fn.mkdir(cp .. "/out", "p")
    vim.fn.writefile({ "[1]" }, cp .. "/out/compile_commands.json")
    CMK.state(cp).preset, CMK.state(cp).preset_dir = "x", cp .. "/out"
    ok(CMK.link_compile_commands(cp), "Windows: cria a cópia do compile_commands.json")
    local lst = uv.fs_lstat(cp .. "/compile_commands.json")
    ok(lst and lst.type == "file" and CMK.state(cp).cc_copy, "Windows: é cópia (não link) e fica marcada como nossa")
    vim.fn.writefile({ "[2]" }, cp .. "/out/compile_commands.json")
    CMK.link_compile_commands(cp)
    ok(vim.fn.readfile(cp .. "/compile_commands.json")[1] == "[2]", "Windows: a cópia é atualizada depois de configurar")
    CMK.state(cp).preset, CMK.state(cp).preset_dir, CMK.state(cp).cc_copy = nil, nil, nil
  end)
  O.is_win = was_win
  ok(good, "simulação do Windows rodou até o fim", err)

  -- Linux/macOS: o alvo roda como './build/...'
  if not O.is_win then
    local cp = H.tmp .. "/unix cmake"
    vim.fn.mkdir(cp, "p")
    vim.fn.writefile({ "project(x)" }, cp .. "/CMakeLists.txt")
    ok(CMK.run_cmd(cp, { path = cp .. "/build/bin/demo" }) == "'./build/bin/demo'", "Linux/macOS: './build/bin/demo'")
  end

  -- Kotlin no Windows: "e: file:///C:/x/A.kt:3:5 msg" não pode virar "/C:/x"
  local items = R.parse_errors("e: file:///C:/x/A.kt:3:5 Unresolved", "/p")
  ok(items[1].filename:find("C:/x/A.kt", 1, true) and not items[1].filename:find("/C:/x", 1, true)
    and (not O.is_win or items[1].filename == "C:/x/A.kt"), "Kotlin no Windows: caminho com letra de drive", items[1].filename)

  -- macOS: /var é link para /private/var. Cache criado pelo caminho do link não é "projeto movido"
  if not O.is_win then
    local real = H.tmp .. "/real proj"
    vim.fn.mkdir(real .. "/build", "p")
    vim.fn.writefile({ "project(x)" }, real .. "/CMakeLists.txt")
    uv.fs_symlink(real, H.tmp .. "/link proj")
    vim.fn.writefile({ "CMAKE_HOME_DIRECTORY:INTERNAL=" .. H.tmp .. "/link proj" }, real .. "/build/CMakeCache.txt")
    ok(not CMK.cache_moved(real), "macOS (/var → /private/var): mesmo projeto por link não é 'movido'")
  end
end

section("CMake: compile_commands.json e cache movido")
do
  local CMK = require("custom.codigo.cmake")
  local proj = H.tmp .. "/cc proj"
  vim.fn.mkdir(proj .. "/out/Debug", "p")
  vim.fn.mkdir(proj .. "/build", "p")
  vim.fn.writefile({ "project(x)" }, proj .. "/CMakeLists.txt")
  vim.fn.writefile({ "[]" }, proj .. "/build/compile_commands.json")
  vim.fn.writefile({ "[]" }, proj .. "/out/Debug/compile_commands.json")
  if not O.is_win then
    -- sem nada na raiz e build em build/: não cria arquivo (o clangd acha sozinho)
    ok(not CMK.link_compile_commands(proj) and not uv.fs_lstat(proj .. "/compile_commands.json"), "não cria link à toa")
    -- link velho (cmake-tools) → troca
    uv.fs_symlink(proj .. "/out/Debug/compile_commands.json", proj .. "/compile_commands.json")
    ok(CMK.link_compile_commands(proj), "link velho é trocado")
    ok(
      vim.fs.normalize(uv.fs_readlink(proj .. "/compile_commands.json")) == proj .. "/build/compile_commands.json",
      "link aponta para a pasta de build atual",
      uv.fs_readlink(proj .. "/compile_commands.json")
    )
    ok(not CMK.link_compile_commands(proj), "link certo: não mexe (clangd não reinicia)")
    -- arquivo comum: não apaga
    uv.fs_unlink(proj .. "/compile_commands.json")
    vim.fn.writefile({ "[1]" }, proj .. "/compile_commands.json")
    local r = H.user({}, function()
      ok(not CMK.link_compile_commands(proj), "arquivo comum na raiz não é trocado")
    end)
    ok(vim.fn.readfile(proj .. "/compile_commands.json")[1] == "[1]" and r.said("não é um link"), "avisa e preserva", r.all())
  end
  -- alvo gráfico (glfw/OpenGL): o terminal não pega o teclado
  ok(
    CMK.is_gui({ link = { commandFragments = { { fragment = "/usr/lib/x86_64-linux-gnu/libglfw.so.3.4" } } } }),
    "alvo com glfw é gráfico"
  )
  ok(not CMK.is_gui({ link = { commandFragments = { { fragment = "-lpthread" } } } }), "alvo de console não é gráfico")
  -- cache de outra pasta
  vim.fn.writefile({ "# cache", "CMAKE_HOME_DIRECTORY:INTERNAL=/outro/lugar/projeto" }, proj .. "/build/CMakeCache.txt")
  ok(CMK.cache_moved(proj), "cache criado noutra pasta é detectado")
  vim.fn.writefile({ "# cache", "CMAKE_HOME_DIRECTORY:INTERNAL=" .. proj }, proj .. "/build/CMakeCache.txt")
  ok(not CMK.cache_moved(proj), "cache da própria pasta: ok")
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
  local R = require("custom.codigo.executar_projeto")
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

section("Rust, Zig e Julia: projeto e arquivo sozinho")
do
  local R = require("custom.codigo.executar_projeto")
  local function project(name)
    for _, p in ipairs(R.projects) do
      if p.name == name then
        return p
      end
    end
  end
  local cargo, zig, julia = project("cargo"), project("zig"), project("julia")
  H.ok(cargo and zig and julia, "os três tipos de projeto existem")
  if cargo and zig and julia then
    H.ok(cargo.run("/x", { args = "a b" }) == "cargo run --quiet -- a b", "cargo: argumentos depois de --")
    H.ok(zig.run("/x", { args = "3 1.5" }) == "zig build run -- 3 1.5", "zig: argumentos depois de --")

    local root = H.tmp .. "/projeto julia"
    vim.fn.mkdir(root .. "/test", "p")
    vim.fn.writefile({ "[deps]" }, root .. "/Project.toml")
    H.ok(julia.test(root):find("Pkg.test()", 1, true), "julia sem test/runtests.jl: Pkg.test()")
    vim.fn.writefile({ "" }, root .. "/main.jl")
    vim.fn.writefile({ "" }, root .. "/test/runtests.jl")
    H.ok(julia.run(root, {}):find("^julia %-%-project=%. ['\"]?main%.jl"), "julia roda o main.jl da raiz", julia.run(root, {}))
    H.ok(julia.test(root) == "julia --project=. test/runtests.jl", "julia com test/runtests.jl roda o arquivo")

    -- servidor pronto em Rust tem Cargo.toml e compose.yaml na mesma pasta: vale o da linguagem (como no Go)
    local both = H.tmp .. "/rust-compose"
    vim.fn.mkdir(both .. "/src", "p")
    vim.fn.writefile({ "[package]" }, both .. "/Cargo.toml")
    vim.fn.writefile({ "services: {}" }, both .. "/compose.yaml")
    vim.fn.writefile({ "fn main() {}" }, both .. "/src/main.rs")
    vim.cmd.edit(vim.fn.fnameescape(both .. "/src/main.rs"))
    local found = R.detect()
    H.ok(found and found.name == "cargo", "Cargo.toml + compose.yaml: projeto cargo", found and found.name)
    vim.cmd("silent! %bwipeout!")
  end
  for ft, prog in pairs({ julia = "julia ", r = "Rscript ", zig = "zig run ", rust = "rustc ", asm = "nasm ", nasm = "nasm " }) do
    local cmd = R.single[ft] and R.single[ft](H.tmp .. "/meu arquivo.x")
    H.ok(cmd and cmd:sub(1, #prog) == prog and cmd:find("meu arquivo.x", 1, true), "arquivo sozinho: " .. ft, cmd)
  end
end

section("Perfis de compilação e assembly (painel <leader>r: P e A)")
do
  local R = require("custom.codigo.executar_projeto")
  local P = require("custom.codigo.painel_do_projeto")
  local dir = tmp .. "/perfis"
  vim.fn.mkdir(dir, "p")
  local file = dir .. "/p.c"
  vim.fn.writefile({ "int dobro(int valor) { return valor * 2; }", "int main(void) { return dobro(21) - 42; }" }, file)
  ok(R.profile(file).id == "padrao" and vim.deep_equal(R.profile(file).flags, { "-g" }), "sem escolha: compila como sempre compilou (-g)")
  ok(R.profile("").id == "padrao", "buffer sem nome: perfil padrão")
  -- o mesmo arquivo por outro caminho (atalho de pasta) tem as mesmas configurações:
  -- é o caso do /var → /private/var do macOS
  if not O.is_win and uv.fs_symlink(dir, tmp .. "/perfis-atalho") then
    ok(R.settings(tmp .. "/perfis-atalho/p.c") == R.settings(file), "configurações do arquivo valem por qualquer caminho até ele (atalho de pasta)")
  end
  ok(R.settings((file:gsub("/perfis/", "/perfis//"))) == R.settings(file), "configurações do arquivo: barra repetida no caminho não cria outra entrada")
  local saved_file_settings = R.save_settings
  R.save_settings = function() end -- o projetos.json real não é gravado pelos testes
  vim.cmd.edit(vim.fn.fnameescape(file))
  vim.bo.filetype = "c"
  local ctx = P.context()
  local keys = vim.tbl_map(function(a)
    return a[1]
  end, P.actions(ctx))
  ok(vim.tbl_contains(keys, "P") and vim.tbl_contains(keys, "A"), "C avulso: letras P (perfil) e A (assembly) no painel", table.concat(keys, " "))
  local seen = {}
  for _, k in ipairs(keys) do
    ok(not seen[k], "letra " .. k .. " não se repete no painel")
    seen[k] = true
  end
  local r = H.user({ "Análise" }, function()
    P.set_profile(ctx)
  end)
  ok(R.profile(file).id == "analise" and r.said("Análise"), "escolher o perfil Análise fica guardado para o arquivo", r.all())
  ok(vim.tbl_contains(R.profile(file).flags, "-fno-stack-protector") and (not O.is_linux or vim.tbl_contains(R.profile(file).flags, "-no-pie")), "Análise: sem canário (e sem PIE no Linux)")
  for _, p in ipairs(R.profiles) do
    R.settings(file).profile = p.id
    local lines = P.lines(P.context())
    local worst, has = 0, false
    for _, l in ipairs(lines) do
      worst = math.max(worst, vim.fn.strdisplaywidth(l))
      has = has or (l:find("Perfil", 1, true) and l:find(p.name, 1, true)) ~= nil
    end
    ok(has and worst <= P.width - 2, "painel mostra o perfil " .. p.name .. " e cabe na caixa", worst)
  end
  -- o perfil vale para executar o arquivo e para o debug (sem compilador o runner avisa e para antes)
  local saved_compile, called = R.compile, nil
  if vim.fn.executable("gcc") == 1 then
  R.compile = function(cmd)
    called = cmd
  end
  R.settings(file).profile = "release"
  R.run_file(true)
  ok(called and vim.tbl_contains(called, "-O2") and not vim.tbl_contains(called, "-g"), "executar o arquivo usa o perfil (Release: -O2)", vim.inspect(called))
  R.settings(file).profile = "analise"
  R.debug_file()
  ok(called and vim.tbl_contains(called, "-fno-omit-frame-pointer") and vim.tbl_contains(called, "-O0"), "depurar com o perfil Análise usa as flags dele", vim.inspect(called))
  R.settings(file).profile = nil
  R.debug_file()
  ok(called and vim.tbl_contains(called, "-O0") and not vim.tbl_contains(called, "-fno-stack-protector"), "depurar sem perfil: -g -O0 como antes", vim.inspect(called))
  called = nil
  R.settings(file).profile = "pequeno"
  R.show_asm()
  ok(
    called and vim.tbl_contains(called, "-S") and vim.tbl_contains(called, "-Os") and not vim.tbl_contains(called, "-s") and called[#called]:match("p%.s$"),
    "ver assembly: -S com a otimização do perfil, sem as flags de link",
    vim.inspect(called)
  )
  end
  R.compile = saved_compile
  vim.cmd.enew()
  r = H.user({}, function()
    R.show_asm()
  end)
  ok(r.said("só para arquivos C/C++"), "ver assembly fora de C/C++ explica", r.all())
  if vim.fn.executable("gcc") == 1 and not O.is_win then
    vim.cmd.edit(vim.fn.fnameescape(file))
    vim.bo.filetype = "c"
    R.settings(file).profile = "release"
    R.show_asm()
    wait(function()
      return vim.api.nvim_buf_get_name(0):match("p%.s$") ~= nil
    end, 30000)
    local asm = table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n")
    ok(asm:find("dobro:", 1, true) and asm:find("main:", 1, true) and vim.bo.readonly, "o assembly do gcc abre ao lado, só leitura", #asm)
    ok(not O.is_linux or not asm:find(".cfi_", 1, true), "sem as diretivas de unwind (.cfi)", #asm)
    ok(not uv.os_uname().machine:match("86") or not asm:find("%eax", 1, true), "sintaxe Intel em x86")
  end
  R.settings(file).profile = nil
  R.save_settings = saved_file_settings
  vim.cmd("silent! %bwipeout!")
end

section("Banco de dados (<leader>D): conexões, telas e clientes")
do
  local B = require("custom.codigo.banco_de_dados")
  local saved_session = B.session
  B.session = {}

  -- URLs de todo tipo → conexão
  local c = B.parse_url("jdbc:postgresql://app:s3nh%40%3Ax@localhost:5433/loja?sslmode=require")
  ok(
    c and c.kind == "postgres" and c.user == "app" and c.pass == "s3nh@:x" and c.port == 5433 and c.db == "loja",
    "URL jdbc:postgresql com senha codificada",
    vim.inspect(c)
  )
  ok(
    B.url(c) == "postgres://app:s3nh%40%3Ax@localhost:5433/loja?sslmode=require",
    "volta para a URL do lazysql (senha recodificada, sslmode mantido)",
    B.url(c)
  )
  c = B.parse_url("postgres://u:p@127.0.0.1/app")
  ok(c.port == 5432 and B.url(c):match("sslmode=disable$"), "Postgres local sem TLS: sslmode=disable", B.url(c))
  c = B.parse_url("redis://:segredo@127.0.0.1:16379")
  ok(
    c.kind == "redis" and c.user == nil and c.pass == "segredo" and B.url(c) == "redis://:segredo@127.0.0.1:16379/0",
    "Redis só com senha",
    vim.inspect(c)
  )
  c = B.parse_url("mongodb://app:x@127.0.0.1:27017/loja?authSource=admin")
  ok(B.url(c) == "mongodb://app:x@127.0.0.1:27017/loja?authSource=admin", "MongoDB mantém o authSource", B.url(c))
  c = B.parse_url("oracle://APP:pw@127.0.0.1:11521/FREEPDB1")
  ok(c.kind == "oracle" and B.url(c) == "oracle://APP:pw@127.0.0.1:11521/FREEPDB1", "Oracle", B.url(c))
  c = B.parse_url("sqlserver://sa:pw@127.0.0.1:1433/app?trustServerCertificate=true")
  ok(c.db == "app" and B.url(c):match("database=app"), "SQL Server: banco do caminho vira ?database=", B.url(c))
  ok(
    B.parse_url("dados/app.sqlite3").kind == "sqlite" and B.parse_url("ftp://x") == nil,
    "arquivo .sqlite3 é SQLite; esquema desconhecido → nada"
  )

  -- a tela certa para cada banco, com a senha fora da linha de comando quando a tela deixa
  local cmd, env = B.tui_cmd(B.parse_url("mysql://root:pw@127.0.0.1:3306/app"))
  ok(
    cmd[1] == "lazysql" and vim.tbl_contains(cmd, "--no-telemetry") and env == nil,
    "MySQL → lazysql, sem telemetria",
    vim.inspect(cmd)
  )
  cmd = B.tui_cmd(B.parse_url("oracle://APP:pw@127.0.0.1:11521/FREEPDB1"))
  local s = table.concat(cmd, " ")
  ok(
    cmd[1] == "dblab"
      and s:find("--driver oracle --host 127.0.0.1 --port 11521 --user APP --pass pw --db FREEPDB1", 1, true),
    "Oracle → dblab campo a campo (a árvore de tabelas aparece)",
    s
  )
  cmd, env = B.tui_cmd(B.parse_url("mongodb://app:segredo@127.0.0.1:27017/loja?authSource=admin"))
  local yaml = table.concat(vim.fn.readfile(cmd[3]), "\n")
  ok(
    cmd[1] == "vi-mongo" and cmd[5] == "nvim" and env.NVIM_BANCO_URL:find("segredo", 1, true),
    "MongoDB → vi-mongo com a URL por variável",
    vim.inspect(cmd)
  )
  ok(
    yaml:find("$NVIM_BANCO_URL", 1, true) and not yaml:find("segredo", 1, true),
    "o config do vi-mongo não guarda a senha",
    yaml
  )
  cmd, env = B.tui_cmd(B.parse_url("redis://:segredo@127.0.0.1:6379"))
  ok(
    #cmd == 1 and cmd[1] == "iredis" and env.IREDIS_URL:find("segredo", 1, true),
    "Redis → iredis com a URL por variável",
    vim.inspect(env)
  )
  ok(B.kinds.cassandra.tui == nil, "Cassandra não tem tela: abre o cqlsh")

  -- falta a tela: avisa (iredis cai no redis-cli)
  local opened = {}
  H.with(vim.fn, {
    executable = function(b)
      return (b == "lazysql" or b == "iredis") and 0 or 1
    end,
    jobstart = function(c2)
      opened[#opened + 1] = c2
      return 1
    end,
  }, function()
    local r = H.user({}, function()
      B.tui(B.parse_url("postgres://u:p@127.0.0.1/app"))
    end)
    ok(r.said("Falta o lazysql") and r.said(":DevCheck"), "sem lazysql: avisa e aponta o :DevCheck", r.all())
    B.tui(B.parse_url("redis://:pw@127.0.0.1:6379"))
  end)
  ok(opened[1] and opened[1][1] == "redis-cli", "sem iredis: abre o redis-cli", vim.inspect(opened))
  pcall(vim.cmd, "silent! tabonly!")
  pcall(vim.cmd, "silent! %bwipeout!")

  -- .env: DATABASE_URL, Laravel (DB_*), Spring
  local e = B.read_env({
    "DB_PASSWORD=abc",
    'DATABASE_URL="postgresql://app:${DB_PASSWORD}@db:5432/app" # docker',
    "export REDIS_URL=redis://:x@127.0.0.1:6379",
  })
  ok(e.DATABASE_URL == "postgresql://app:abc@db:5432/app", ".env: aspas, comentário e ${VAR}", e.DATABASE_URL)
  local list = B.from_env(e, "/p")
  ok(
    #list == 2 and list[1].name == "DATABASE_URL" and list[2].kind == "redis",
    ".env vira conexões",
    vim.inspect(list)
  )
  ok(B.is_internal(list[1]) and not B.is_internal(list[2]), "host 'db' só existe no Docker; 127.0.0.1 é daqui")
  list = B.from_env({
    DB_CONNECTION = "pgsql",
    DB_HOST = "127.0.0.1",
    DB_DATABASE = "loja",
    DB_USERNAME = "u",
    DB_PASSWORD = "p",
  })
  ok(
    #list == 1 and list[1].kind == "postgres" and list[1].db == "loja",
    "Laravel: DB_CONNECTION=pgsql",
    vim.inspect(list)
  )

  -- compose.yaml: tipo pela imagem, senha do environment, porta publicada ou não
  local compose = table.concat({
    "services:",
    "  app:",
    "    image: node:22",
    "  db:",
    "    image: postgres:17-alpine",
    "    environment:",
    "      POSTGRES_USER: app",
    "      POSTGRES_PASSWORD: ${DB_PASSWORD}",
    "  cache:",
    '    image: "redis:7-alpine"',
    "    command: redis-server --requirepass ${REDIS_PASSWORD}",
    "    ports:",
    '      - "127.0.0.1:6380:6379"',
    "  oracle:",
    "    image: gvenzl/oracle-free:slim",
    "    environment:",
    "      - APP_USER=loja",
    "      - APP_USER_PASSWORD=pw",
  }, "\n")
  list = B.from_compose(compose, { DB_PASSWORD = "abc", REDIS_PASSWORD = "r" }, "/p")
  local by = {}
  for _, x in ipairs(list) do
    by[x.service] = x
  end
  ok(#list == 3 and not by.app, "compose: só os serviços de banco", vim.inspect(vim.tbl_keys(by)))
  ok(
    by.db.kind == "postgres" and by.db.pass == "abc" and by.db.db == "app" and not by.db.port_host,
    "Postgres sem porta para fora: senha do .env, banco = usuário"
  )
  ok(
    by.cache.port == 6380 and by.cache.port_host and by.cache.pass == "r",
    "Redis com porta publicada e --requirepass",
    vim.inspect(by.cache)
  )
  ok(
    by.oracle.kind == "oracle" and by.oracle.user == "loja" and by.oracle.db == "FREEPDB1",
    "Oracle: usuário da app no FREEPDB1",
    vim.inspect(by.oracle)
  )

  -- tudo do projeto: .env + compose + .sqlite, sem repetir o "db" do .env
  local proj = H.tmp .. "/banco-proj"
  vim.fn.mkdir(proj .. "/dados", "p")
  vim.fn.writefile(vim.split(compose, "\n"), proj .. "/compose.yaml")
  vim.fn.writefile({ "DB_PASSWORD=abc", "DATABASE_URL=postgresql://app:${DB_PASSWORD}@db:5432/app" }, proj .. "/.env")
  vim.fn.writefile({}, proj .. "/dados/app.sqlite3")
  list = B.collect(proj)
  local names = vim.tbl_map(function(x)
    return x.name
  end, list)
  ok(
    #list == 4 and vim.tbl_contains(names, "app.sqlite3") and not vim.tbl_contains(names, "DATABASE_URL"),
    "projeto: compose (3) + SQLite; o DATABASE_URL de dentro do Docker não repete",
    vim.inspect(names)
  )

  -- clientes: daqui (senha por variável) ou dentro do container (docker exec)
  cmd, env = B.client(B.parse_url("postgres://u:pw@127.0.0.1:5433/app"), true)
  ok(
    cmd[1] == "psql"
      and env.PGPASSWORD == "pw"
      and vim.tbl_contains(cmd, "ON_ERROR_STOP=1")
      and not table.concat(cmd, " "):find("pw"),
    "psql: senha em PGPASSWORD, para no 1º erro",
    vim.inspect(cmd)
  )
  cmd = B.client(B.parse_url("oracle://APP:pw@127.0.0.1:1521/FREEPDB1"), true)
  ok(
    cmd[1] == "sqlplus" and cmd[2] == "-S" and cmd[3] == "APP/pw@//127.0.0.1:1521/FREEPDB1",
    "sqlplus em modo script",
    vim.inspect(cmd)
  )
  ok(
    B.wrap_script({ kind = "oracle" }, "select 1 from dual;"):match("^WHENEVER SQLERROR EXIT") ~= nil,
    "Oracle: script para no 1º erro e sai"
  )
  H.with(B, {
    container = function()
      return "abc123"
    end,
  }, function()
    cmd = B.client(by.db, true)
    ok(
      table.concat(cmd, " ") == "docker exec -i abc123 psql -U app -d app -v ON_ERROR_STOP=1",
      "banco só do Docker: docker exec no container do serviço",
      table.concat(cmd, " ")
    )
    cmd = B.client(by.oracle, false)
    ok(
      cmd[3] == "-it" and cmd[5] == "sqlplus" and cmd[6]:match("^loja/pw@//localhost:1521/FREEPDB1$"),
      "Oracle interno: sqlplus de dentro do container",
      vim.inspect(cmd)
    )
  end)
  H.with(B, {
    container = function()
      return nil
    end,
  }, function()
    local r = H.user({}, function()
      B.run_text(by.db, "select 1", "teste")
    end)
    ok(
      r.said("não está rodando") and r.said("docker compose up -d db"),
      "banco do Docker parado: diz como subir",
      r.all()
    )
  end)

  -- menu da conexão: a tela do tipo dela + cliente + rodar + copiar
  local r = H.user({ H.ESC }, function()
    B.menu(by.oracle, proj)
  end)
  ok(r.prompts[1] and r.prompts[1]:find("Oracle", 1, true), "menu mostra o tipo do banco", vim.inspect(r.prompts))

  -- stack (<leader>kx): túnel aberto → conexão na lista e abre a tela
  local got
  H.with(B, {
    tui = function(x)
      got = x
    end,
  }, function()
    require("custom.servidores.publicar.containers_do_servidor").registrar_no_editor(
      "vps · oracle · loja",
      "oracle://loja:pw@127.0.0.1:11521/FREEPDB1"
    )
  end)
  ok(
    got and got.kind == "oracle" and got.port == 11521 and got.from == "stack",
    "stack: abre o Oracle do servidor no dblab",
    vim.inspect(got)
  )
  ok(
    #B.session == 1 and B.session[1].name == "vps · oracle · loja",
    "e a conexão fica na lista do <leader>Dd (só nesta sessão)"
  )
  B.session = saved_session
end

section("Ajustes por projeto: erro no arquivo, disco desmontado e dois Neovims")
H.caso("ajustes", function()
  -- o projetos.json e o cmake.json numa pasta temporária, com os módulos recarregados
  local state = H.tmp .. "/estado"
  vim.fn.mkdir(state, "p")
  local function open(name)
    package.loaded[name] = nil
    return H.with(vim.fn, {
      stdpath = function()
        return state
      end,
    }, function()
      return require(name)
    end)
  end
  local function disk(file)
    return table.concat(vim.fn.readfile(state .. "/" .. file), "\n")
  end
  local before_r, before_c = package.loaded["custom.codigo.executar_projeto"], package.loaded["custom.codigo.cmake"]
  local fine, err = pcall(function()
    local proj = H.tmp .. "/proj-ajustes"
    vim.fn.mkdir(proj, "p")
    vim.fn.writefile({ "" }, proj .. "/CMakeLists.txt")
    local fora = "/media/pendrive-desligado/robo"
    -- disco desmontado: as escolhas do projeto de lá não somem
    vim.fn.writefile({ vim.json.encode({ [fora] = { args = "--rapido" } }) }, state .. "/projetos.json")
    vim.fn.writefile({ vim.json.encode({ [fora] = { build_type = "Release" } }) }, state .. "/cmake.json")
    local R = open("custom.codigo.executar_projeto")
    R.settings(proj).args = "-v"
    R.save_settings()
    ok(disk("projetos.json"):find("--rapido", 1, true) and disk("projetos.json"):find('"-v"', 1, true), "projetos.json: projeto num disco desmontado continua salvo", disk("projetos.json"))
    -- outro Neovim, aberto ao mesmo tempo, mexe em outro projeto
    local outro = H.tmp .. "/proj-outro"
    vim.fn.mkdir(outro, "p")
    local R2 = open("custom.codigo.executar_projeto")
    R2.settings(outro).args = "--do-outro"
    R2.save_settings()
    R.settings(proj).args = "-vv"
    R.save_settings()
    ok(disk("projetos.json"):find("--do-outro", 1, true) and disk("projetos.json"):find("-vv", 1, true), "dois Neovims: um não apaga o que o outro salvou", disk("projetos.json"))
    -- arquivo com erro de digitação
    local bad = '{ "/a": { "args": "importante" }, }'
    vim.fn.writefile({ bad }, state .. "/projetos.json")
    local r = H.user({}, function(rr)
      local R3 = open("custom.codigo.executar_projeto")
      R3.settings(proj).args = "novo"
      R3.save_settings()
      ok(R3.settings(proj).args == "novo", "arquivo com erro: o projeto continua rodando com a escolha desta sessão")
      wait(function()
        return #rr.msgs > 0
      end, 1000)
    end)
    ok(disk("projetos.json") == bad and r.said("tem um erro"), "projetos.json com erro: avisa e não apaga", disk("projetos.json"))
    -- cmake.json: o mesmo cuidado
    local C = open("custom.codigo.cmake")
    vim.cmd.edit(vim.fn.fnameescape(proj .. "/CMakeLists.txt"))
    H.with(C, { ensure = function() end }, function()
      H.user({ "MinSizeRel" }, function()
        C.select_build_type()
      end)
    end)
    ok(disk("cmake.json"):find("pendrive", 1, true), "cmake.json: projeto num disco desmontado continua salvo", disk("cmake.json"))
    ok(disk("cmake.json"):find("MinSizeRel", 1, true), "cmake.json: e a escolha nova é gravada", disk("cmake.json"))
  end)
  package.loaded["custom.codigo.executar_projeto"], package.loaded["custom.codigo.cmake"] = before_r, before_c
  if not fine then
    error(err, 0)
  end
end)

section("Comandos que apagam coisas: repetir, kubectl e banco de outro lugar")
H.caso("destrutivos", function()
  local R = require("custom.codigo.executar_projeto")
  local ran = {}
  local saved = Snacks.terminal
  Snacks.terminal = {
    open = function(cmd)
      ran[#ran + 1] = cmd
    end,
  }
  local fine, err = pcall(function()
    -- <leader>r l
    for _, cmd in ipairs({ "kubectl delete -f 'a.yaml'", "docker compose down", "docker compose -f x.yml down -v" }) do
      R.last = { cmd = cmd, cwd = H.tmp }
      ran = {}
      local r = H.user({ "Não" }, R.rerun)
      ok(#ran == 0 and #r.prompts == 1, "repetir “" .. cmd .. "”: pergunta antes", vim.inspect(ran))
    end
    H.user({ "Sim" }, R.rerun)
    ok(#ran == 1, "respondeu Sim: repete")
    R.last, ran = { cmd = "npm run dev -- --model", cwd = H.tmp }, {}
    local r = H.user({}, R.rerun)
    ok(#ran == 1 and #r.prompts == 0, "comando comum: repete sem perguntar")

    if O.is_win then
      return
    end
    -- <leader>kka / <leader>kkd: o arquivo é o de quando o atalho foi apertado
    local bin = H.fake_bin({ kubectl = 'case "$*" in *current-context*) sleep 0.3; echo producao ;; esac' })
    local path = vim.env.PATH
    vim.env.PATH = bin .. ":" .. path
    local keys = {}
    for _, k in ipairs(dofile(H.root .. "/lua/plugins/kubernetes.lua")[1].keys) do
      keys[k[1]] = k[2]
    end
    local a, b = H.tmp .. "/um.yaml", H.tmp .. "/outro.yaml"
    vim.fn.writefile({ "a" }, a)
    vim.fn.writefile({ "b" }, b)
    for key, action in pairs({ ["<leader>kka"] = "apply", ["<leader>kkd"] = "delete" }) do
      vim.cmd.edit(vim.fn.fnameescape(a))
      ran = {}
      r = H.user({ 1 }, function(rr)
        keys[key]()
        vim.cmd.edit(vim.fn.fnameescape(b)) -- trocou de arquivo enquanto o kubectl responde
        wait(function()
          return #rr.prompts > 0
        end, 3000)
      end)
      local cmd = tostring(ran[1])
      ok(cmd:find(action .. " -f", 1, true) and cmd:find("um.yaml", 1, true), key .. ": usa o arquivo confirmado, não o aberto depois", cmd)
      ok((r.prompts[1] or ""):find("producao") and cmd:find("producao", 1, true), key .. ": mostra o contexto e aplica nele", r.prompts[1])
      ran = {}
      H.user({ 2 }, function(rr)
        keys[key]()
        wait(function()
          return #rr.prompts > 0
        end, 1500)
      end)
      ok(#ran == 0, key .. ": respondeu Não, nada roda", vim.inspect(ran))
    end
    vim.env.PATH = path
  end)
  Snacks.terminal = saved
  if not fine then
    error(err, 0)
  end

  -- <leader>Dr
  local B = require("custom.codigo.banco_de_dados")
  local where = {}
  H.with(B, {
    root = function()
      return "/p"
    end,
    run_text = function(c)
      where[#where + 1] = c.name
    end,
  }, function()
    local function run_on(url, from, answers)
      local c = B.parse_url(url, "conn")
      c.from = from or c.from
      where, B.last["/p"] = {}, "conn"
      local r
      H.with(B, {
        collect = function()
          return { c }
        end,
      }, function()
        r = H.user(answers or {}, function()
          B.run()
        end)
      end)
      return #where, r.prompts[1]
    end
    local n, asked = run_on("postgres://u:p@banco.exemplo.com/loja", nil, { "Não" })
    ok(n == 0 and (asked or ""):find("banco.exemplo.com", 1, true), "<leader>Dr num servidor: pergunta dizendo qual", asked)
    ok(run_on("postgres://u:p@banco.exemplo.com/loja", nil, { "Sim" }) == 1, "respondeu Sim: roda")
    n, asked = run_on("postgres://u:p@127.0.0.1:15432/loja", "stack", { "Não" })
    ok(n == 0 and asked, "banco do servidor pelo túnel da stack (127.0.0.1): também pergunta")
    for _, url in ipairs({ "postgres://u:p@127.0.0.1/app", "mysql://u:p@localhost/app", "dados/app.db", "postgres://u:p@db/app" }) do
      n, asked = run_on(url)
      ok(n == 1 and not asked, "banco deste PC roda direto: " .. url, asked)
    end
    local T = require("custom.servidores.tuneis_ssh")
    T.active.teste = { tunnel = { ["local"] = 15433 } }
    n = run_on("postgres://u:p@127.0.0.1:15433/loja", nil, { "Não" })
    T.active.teste = nil
    ok(n == 0, "banco por um túnel do <leader>kt: pergunta")
  end)
  vim.cmd("silent! %bwipeout!")
end)

section("<leader>sr: & e ~ no texto novo são texto")
H.caso("substituir no projeto", function()
  local dir = H.tmp .. "/trocar"
  vim.fn.mkdir(dir, "p")
  local cwd = vim.fn.getcwd()
  vim.cmd.cd(vim.fn.fnameescape(dir))
  local function replace(text, search, new)
    vim.fn.writefile({ text }, dir .. "/x.txt")
    vim.cmd.edit(vim.fn.fnameescape(dir .. "/x.txt"))
    local spec, answers, saved = dofile(H.root .. "/lua/plugins/editor.lua"), { search, new }, Snacks.input
    Snacks.input = function(_, cb)
      cb(table.remove(answers, 1))
    end
    for _, k in ipairs(spec[1].keys) do
      if k[1] == "<leader>sr" then
        vim.api.nvim_feedkeys("a", "t", false) -- "todas" na confirmação do :s///c
        local fine, err = pcall(k[2])
        if not fine then
          print(err)
        end
      end
    end
    Snacks.input = saved
    vim.cmd("silent! %bwipeout!")
    return vim.fn.readfile(dir .. "/x.txt")[1]
  end
  local got = replace("setor X", "X", "R&D")
  ok(got == "setor R&D", "R&D continua R&D", got)
  got = replace("pasta X", "X", "~/a/b")
  ok(got == "pasta ~/a/b", "~/a/b continua ~/a/b", got)
  got = replace("foo(1)", "foo(\\(\\d\\))", "bar[\\1]")
  ok(got == "bar[1]", "grupos \\1 continuam funcionando", got)
  got = replace("um X", "X", "a \\& b")
  ok(got == "um a & b", "quem já escrevia \\& tem o mesmo resultado", got)
  vim.cmd.cd(vim.fn.fnameescape(cwd))
end)

section("Etapa 2: executor, Docker e Claude")
do
  local R = require("custom.codigo.executar_projeto")
  local dir = H.tmp .. "/etapa2"
  vim.fn.mkdir(dir .. "/app/.git", "p")
  vim.fn.mkdir(dir .. "/fora", "p")
  local function open_term(text) -- janela de terminal com o foco nela
    vim.cmd("botright 5split")
    local buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_win_set_buf(0, buf)
    vim.bo[buf].buftype = "nofile"
    return buf, text
  end

  H.caso("terminais", function()
    local saved = Snacks.terminal
    local opened = {}
    Snacks.terminal = {
      open = function(cmd)
        local buf = vim.api.nvim_create_buf(false, true)
        opened[#opened + 1] = { cmd = cmd, buf = buf }
        return { buf = buf, close = function() end, valid = function() return true end }
      end,
    }
    local alive = function(i)
      return opened[i] ~= nil and vim.api.nvim_buf_is_valid(opened[i].buf)
    end
    local fine, err = pcall(function()
      vim.fn.writefile({ "a" }, dir .. "/app/a.txt")
      vim.fn.writefile({ "b" }, dir .. "/fora/b.txt")
      vim.cmd.edit(vim.fn.fnameescape(dir .. "/fora/b.txt"))
      vim.api.nvim_buf_set_lines(0, 0, -1, false, { "rascunho" })
      vim.cmd("hide edit " .. vim.fn.fnameescape(dir .. "/app/a.txt"))
      vim.api.nvim_buf_set_lines(0, 0, -1, false, { "novo" })
      R.exec("npm run dev", dir .. "/app")
      ok(vim.fn.readfile(dir .. "/app/a.txt")[1] == "novo", "executar salva os arquivos do projeto")
      ok(vim.fn.readfile(dir .. "/fora/b.txt")[1] == "b", "executar não salva o que é de outra pasta")
      vim.fn.writefile({ "services:", "  db:", "    image: postgres" }, dir .. "/app/compose.yaml")
      local D = require("custom.codigo.docker")
      local bin = H.fake_bin({ docker = "exit 0" })
      local path = vim.env.PATH
      vim.env.PATH = bin .. ":" .. path
      open_term()
      vim.cmd.lcd(vim.fn.fnameescape(H.tmp))
      local r = H.user({ "Logs ao vivo" }, D.compose)
      vim.env.PATH = path
      ok(#opened == 2 and opened[2].cmd:find("logs -f", 1, true), "Compose com o foco no terminal acha o projeto do código", r.all())
      ok(alive(1), "Docker abre em terminal próprio: o npm run dev continua")
      R.exec("docker compose ps", dir .. "/app", { own = "docker" })
      ok(alive(2) and alive(3), "os logs que ainda correm não são fechados pelo próximo comando do Docker")
      R.exec("npm start", dir .. "/app")
      ok(not alive(1) and alive(4), "app novo continua fechando o anterior (a porta fica livre)")
    end)
    Snacks.terminal = saved
    R.close_term()
    vim.cmd("silent! only!")
    vim.cmd("silent! %bwipeout!")
    if not fine then
      error(err, 0)
    end
  end)

  H.caso("prune", function()
    local D = require("custom.codigo.docker")
    local bin = H.fake_bin({ docker = "echo 'Images: 1GB'" })
    local path = vim.env.PATH
    vim.env.PATH = bin .. ":" .. path
    for choice, words in pairs({ ["volumes órfãos"] = "VOLUMES", ["TUDO"] = "TODAS as imagens" }) do
      local r = H.user({ choice, "Não" }, function(rr)
        D.prune()
        wait(function()
          return #rr.prompts > 1
        end, 3000)
      end)
      ok((r.prompts[2] or ""):find(words, 1, true), "<leader>kdx: a pergunta diz o que “" .. choice .. "” apaga", r.prompts[2])
    end
    vim.env.PATH = path
  end)

  H.caso("maven", function()
    local mv = dir .. "/mv"
    vim.fn.mkdir(mv .. "/src/main/java/ex", "p")
    vim.fn.writefile({ "<project/>" }, mv .. "/pom.xml")
    vim.fn.writefile({ "package ex;", "class Nova { public static void main(String[] a) {} }" }, mv .. "/src/main/java/ex/Nova.java")
    local s = R.settings(mv)
    s.main = "ex.Velha"
    H.with(R, { save_settings = function() end }, function()
      R.choose_main(mv, function() end)
    end)
    ok(s.main == "ex.Nova", "Maven: classe principal que não existe mais é trocada", s.main)
  end)

  H.caso("claude", function()
    local C = require("custom.codigo.pedidos_ao_claude")
    local sent = {}
    local function ask(answers)
      sent = {}
      return H.user(answers, function()
        H.with(C, {
          send = function(t)
            sent[#sent + 1] = t
          end,
        }, function()
          C.ask("explain")
        end)
      end)
    end
    vim.fn.mkdir(dir .. "/Área de trabalho", "p")
    local f = dir .. "/Área de trabalho/x.lua"
    vim.fn.writefile({ "a" }, f)
    vim.cmd.edit(vim.fn.fnameescape(f))
    ask({})
    ok((sent[1] or ""):find('@"' .. f .. '"', 1, true), "Claude: caminho com espaço vai entre aspas", sent[1])
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "mudou" })
    local r = ask({ H.ESC })
    ok(#sent == 0 and #r.prompts == 1 and vim.fn.readfile(f)[1] == "a", "Claude: mudança não salva pergunta antes, e Esc não envia nem salva", sent[1])
    ask({ "Salvar" })
    ok(#sent == 1 and vim.fn.readfile(f)[1] == "mudou", "Claude: “Salvar e enviar” grava e manda")
    -- Claude que não conecta: não cola o texto no shell
    local pasted = 0
    local timer_cb
    local mods = { claudecode = package.loaded.claudecode, term = package.loaded["claudecode.terminal"] }
    package.loaded.claudecode = { is_claude_connected = function() return false end }
    package.loaded["claudecode.terminal"] = {
      get_active_terminal_bufnr = function() end,
      send_to_terminal = function()
        pasted = pasted + 1
      end,
    }
    pcall(vim.api.nvim_create_user_command, "ClaudeCode", function() end, {})
    r = H.user({}, function(rr)
      H.with(vim.uv, {
        new_timer = function()
          local closed = false
          return {
            start = function(_, _, _, cb) timer_cb = cb end,
            stop = function() end,
            close = function() closed = true end,
            is_closing = function() return closed end,
          }
        end,
      }, function()
        C.send("oi")
      end)
      for _ = 1, 41 do
        timer_cb()
      end
      wait(function()
        return pasted > 0 or rr.said("NÃO foi enviado")
      end, 3000)
    end)
    package.loaded.claudecode, package.loaded["claudecode.terminal"] = mods.claudecode, mods.term
    pcall(vim.api.nvim_del_user_command, "ClaudeCode")
    ok(pasted == 0 and r.said("NÃO foi enviado"), "Claude: sem conexão em 20 s, avisa e não envia", r.all())
    vim.cmd("silent! %bwipeout!")
  end)
end

section("Etapa 2: banco de dados")
do
  local B = require("custom.codigo.banco_de_dados")
  local function url(u)
    local c = B.parse_url(u)
    return c and B.url(c) or "nil"
  end
  H.caso("modo seguro", function()
    local got = url("mongodb+srv://u:p@c0.abc.mongodb.net/loja?retryWrites=true")
    ok(got == "mongodb+srv://u:p@c0.abc.mongodb.net/loja?retryWrites=true", "Atlas: mongodb+srv sem porta e com os parâmetros", got)
    got = B.client(B.parse_url("mongodb+srv://u:p@c0.abc.mongodb.net/loja"))[2]
    ok(got:find("^mongodb%+srv://"), "Atlas no mongosh também", got)
    got = url("rediss://default:pw@x.upstash.io:6379")
    ok(got == "rediss://default:pw@x.upstash.io:6379/0", "rediss continua com TLS", got)
    ok(vim.tbl_contains(B.client(B.parse_url("rediss://default:pw@x.upstash.io:6379")), "--tls"), "redis-cli com --tls")
    got = url("sqlserver://sa:pw@db.exemplo.com:1433/app?encrypt=true")
    ok(got:find("encrypt=true", 1, true), "SQL Server: encrypt=true é mantido", got)
    local cmd = B.client(B.parse_url("sqlserver://sa:pw@db.exemplo.com:1433/app?encrypt=true"))
    ok(not vim.tbl_contains(cmd, "-C") and vim.tbl_contains(cmd, "-N"), "sqlcmd: confere o certificado", vim.inspect(cmd))
    local c = B.parse_url("jdbc:sqlserver://h.exemplo.com:1433;databaseName=app;encrypt=true;user=sa;password=pw")
    ok(c.host == "h.exemplo.com" and c.port == 1433 and c.db == "app" and c.user == "sa", "SQL Server do JDBC (com ;)", vim.inspect(c))
    local _, env = B.client(B.parse_url("postgres://u:p@h.exemplo.com/app?sslmode=require"))
    ok(env.PGSSLMODE == "require", "psql: sslmode mantido", vim.inspect(env))
  end)
  H.caso("drivers", function()
    ok((B.parse_url("postgresql+asyncpg://u:p@h/app") or {}).kind == "postgres", "postgresql+asyncpg é Postgres")
    ok((B.parse_url("mysql+pymysql://u:p@h/app") or {}).kind == "mysql", "mysql+pymysql é MySQL")
    local root = H.tmp .. "/prisma-proj"
    vim.fn.mkdir(root .. "/prisma", "p")
    vim.fn.writefile({ "" }, root .. "/prisma/schema.prisma")
    vim.fn.writefile({ "" }, root .. "/prisma/dev.db")
    vim.fn.writefile({ 'DATABASE_URL="file:./dev.db"' }, root .. "/.env")
    local list = vim.tbl_filter(function(c)
      return c.from ~= "sessão"
    end, B.collect(root))
    ok(#list == 1 and list[1].path == root .. "/prisma/dev.db", "Prisma: file:./dev.db é o prisma/dev.db, uma vez só", vim.inspect(list))
    local c = B.from_env({ SPRING_DATASOURCE_URL = "jdbc:mysql://h:3306/app", SPRING_DATASOURCE_USERNAME = "u", SPRING_DATASOURCE_PASSWORD = "p" })[1]
    ok(c.user == "u" and c.pass == "p", "Spring com MySQL: usuário e senha", vim.inspect(c))
  end)
  H.caso("compose", function()
    local root = H.tmp .. "/compose4"
    vim.fn.mkdir(root, "p")
    vim.fn.writefile({ "POSTGRES_USER=app", "POSTGRES_PASSWORD=doarquivo" }, root .. "/db.env")
    local text = table.concat({
      "services:",
      "# comentário na margem",
      "    db:",
      "        image: postgres:17",
      "        env_file:",
      "            - db.env",
      "        ports:",
      '            - "${DB_PORT:-5433}:5432"',
      "    mongo:",
      "        image: mongo:8",
      "    painel:",
      "        image: mongo-express:1",
    }, "\n")
    local by = {}
    for _, c in ipairs(B.from_compose(text, {}, root)) do
      by[c.service] = c
    end
    ok(by.db and by.db.port == 5433 and by.db.port_host, "compose com 4 espaços e ${VAR:-5433}", vim.inspect(by.db))
    ok(by.db and by.db.user == "app" and by.db.pass == "doarquivo", "compose: senha do env_file")
    ok(by.mongo and not by.painel, "mongo-express não é banco")
    H.with(B, {
      container = function()
        return "abc"
      end,
    }, function()
      local cmd = B.client(by.mongo or { kind = "mongodb", service = "mongo", db = "admin", root = root })
      ok(not vim.tbl_contains(cmd, "-u") and cmd[#cmd] == "admin", "Mongo sem senha: mongosh sem -u", vim.inspect(cmd))
    end)
  end)
end

section("Etapa 2: CMake")
do
  local C = require("custom.codigo.cmake")
  ok(
    vim.deep_equal(C.split_args([[C:\dados\x.txt "C:\Meus Docs\a.txt" d'agua \"oi\"]], true), { [[C:\dados\x.txt]], [[C:\Meus Docs\a.txt]], "d'agua", '"oi"' }),
    "argumentos no Windows mantêm a barra dos caminhos",
    vim.inspect(C.split_args([[C:\dados\x.txt "C:\Meus Docs\a.txt" d'agua \"oi\"]], true))
  )
  H.caso("lentidão e kit", function()
    local root = H.tmp .. "/cmk"
    vim.fn.mkdir(root, "p")
    vim.fn.writefile({ "project(x)" }, root .. "/CMakeLists.txt")
    vim.fn.writefile({ '{"version":3,"configurePresets":[{"name":"meu"}]}' }, root .. "/CMakePresets.json")
    local bin = H.fake_bin({ cmake = "sleep 1; echo; echo '  \"meu\" - Meu'", ["g++-99"] = "sleep 1; echo versao 99" })
    local path = vim.env.PATH
    vim.env.PATH = bin .. ":/bin"
    local got
    local t0 = vim.uv.hrtime()
    local fine, err = pcall(C.presets, root, function(l)
      got = l
    end)
    local ms = (vim.uv.hrtime() - t0) / 1e6
    wait(function()
      return got ~= nil
    end, 4000)
    ok(fine and ms < 500 and got and got[1].name == "meu", "presets: a tela não trava enquanto o cmake responde", err or ms)
    local kits
    t0 = vim.uv.hrtime()
    pcall(C.kits, function(l)
      kits = l
    end)
    ms = (vim.uv.hrtime() - t0) / 1e6
    wait(function()
      return kits ~= nil
    end, 8000)
    ok(ms < 700 and kits and #kits > 0, "kits: idem", ms)
    vim.env.PATH = path
    local st = C.state(root)
    st.kit = { name = "g++-sumiu", cxx = "/nao/existe/g++-sumiu", version = "" }
    local r = H.user({}, function()
      if C.drop_missing_kit then
        C.drop_missing_kit(root)
      end
    end)
    ok(not table.concat(C.configure_cmd(root), " "):find("g++-sumiu", 1, true) and r.said("não existe mais"), "compilador salvo que sumiu: avisa e usa o padrão", r.all())
  end)
end
