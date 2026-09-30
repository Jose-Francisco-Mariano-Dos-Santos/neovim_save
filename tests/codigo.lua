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
    ok(R.last and R.last.redo == R.run_file, "<leader>rl recompila (redo)")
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
  local R = require("custom.codigo.runner")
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
  local R = require("custom.codigo.runner")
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
  local P = require("custom.codigo.painel")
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

section("Windows e macOS simulados (rodam em qualquer sistema)")
do
  local R = require("custom.codigo.runner")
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
