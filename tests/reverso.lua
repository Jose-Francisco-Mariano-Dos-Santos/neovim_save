-- Engenharia reversa (lua/custom/reverso/): tipo do arquivo, proteções, desmontagem,
-- descompilação, editor hex e processos. Compila um C pequeno e analisa de verdade;
-- ferramenta que falta neste sistema vira aviso com o :DevCheck, não erro.
local H = ...
local ok, section, wait, tmp, O, uv = H.ok, H.section, H.wait, H.tmp, H.O, vim.uv
local Alvo = require("custom.reverso.arquivo_analisado")
local E = require("custom.reverso.analise_estatica")
local D = require("custom.reverso.descompilar")
local Hex = require("custom.reverso.editor_hex")
local P = require("custom.reverso.programa_em_execucao")
local Painel = require("custom.reverso")

local dir = tmp .. "/reverso"
vim.fn.mkdir(dir, "p")
local function bytes(name, data)
  local f = assert(io.open(dir .. "/" .. name, "wb"))
  f:write(data)
  f:close()
  return dir .. "/" .. name
end
--- buffers abertos pelo Alvo.show (reverso://…) → texto do último
local function shown(prefix)
  for _, b in ipairs(vim.api.nvim_list_bufs()) do
    local name = vim.api.nvim_buf_get_name(b)
    if name:find(prefix, 1, true) then
      return table.concat(vim.api.nvim_buf_get_lines(b, 0, -1, false), "\n"), b
    end
  end
end
local function wait_shown(prefix, ms)
  wait(function()
    return shown(prefix) ~= nil
  end, ms or 20000)
  return shown(prefix)
end

---------------------------------------------------------------
section("Reverso: tipo do arquivo pelos primeiros bytes")
local kinds = {
  { "a.out", "\127ELF\2\1\1\0" .. ("\0"):rep(16), "elf" },
  { "a.exe", "MZ\144\0\3\0\0\0", "pe" },
  { "macho", "\207\250\237\254\7\0\0\1", "macho" },
  { "fat", "\202\254\186\190\0\0\0\2", "macho" },
  { "A.class", "\202\254\186\190\0\0\0\65", "class" },
  { "app.jar", "PK\3\4\20\0\8\8", "jar" },
  { "app.apk", "PK\3\4\20\0\8\8", "apk" },
  { "dados.zip", "PK\3\4\20\0\8\8", "zip" },
  { "classes.dex", "dex\n035\0", "dex" },
  { "m.wasm", "\0asm\1\0\0\0", "wasm" },
  { "m.pyc", "\203\13\r\n\0\0\0\0", "pyc" },
  { "notas.txt", "ola mundo", "outro" },
}
for _, k in ipairs(kinds) do
  ok(Alvo.kind(bytes(k[1], k[2])) == k[3], k[1] .. " → " .. k[3], Alvo.kind(dir .. "/" .. k[1]))
end
ok(Alvo.kind(dir .. "/nao-existe") == nil, "arquivo que não existe → nil")
ok(Alvo.size_text(512) == "512 B" and Alvo.size_text(16589) == "16,2 KB", "tamanho legível", Alvo.size_text(16589))

section("Reverso: proteções (saídas gravadas do readelf)")
local seguro = E.protections([[
ELF Header:
  Type:                              DYN (Position-Independent Executable file)
  Machine:                           Advanced Micro Devices X86-64
Program Headers:
  INTERP         0x000318 0x0000000000000318 0x0000000000000318 0x00001c 0x00001c R   0x1
  GNU_STACK      0x000000 0x0000000000000000 0x0000000000000000 0x000000 0x000000 RW  0x10
  GNU_RELRO      0x002db8 0x0000000000003db8 0x0000000000003db8 0x000248 0x000248 R   0x1
 0x000000000000001e (FLAGS)              BIND_NOW
 0x000000006ffffffb (FLAGS_1)            Flags: NOW PIE
  [27] .symtab           SYMTAB          0000000000000000 003040 000390 18     28  18  8
     5: 0000000000000000     0 FUNC    GLOBAL DEFAULT  UND __stack_chk_fail@GLIBC_2.4 (3)
     6: 0000000000000000     0 FUNC    GLOBAL DEFAULT  UND __printf_chk@GLIBC_2.3.4 (4)
]])
ok(
  seguro.pie and seguro.nx and seguro.relro == "total" and seguro.canary and seguro.fortify and not seguro.stripped and not seguro.lib,
  "binário protegido: PIE, NX, RELRO total, canário, fortify, com símbolos",
  vim.inspect(seguro)
)
ok(seguro.arch and seguro.arch:find("X86-64", 1, true), "arquitetura", seguro.arch)
local fraco = E.protections([[
ELF Header:
  Type:                              EXEC (Executable file)
Program Headers:
  INTERP         0x000318 0x0000000000400318 0x0000000000400318 0x00001c 0x00001c R   0x1
  GNU_STACK      0x000000 0x0000000000000000 0x0000000000000000 0x000000 0x000000 RWE 0x10
]])
ok(
  not fraco.pie and not fraco.nx and fraco.relro == false and not fraco.canary and fraco.stripped,
  "binário sem proteção: sem PIE, pilha executável, sem RELRO, sem canário, sem símbolos",
  vim.inspect(fraco)
)
local lib = E.protections("\n  Type:                              DYN (Shared object file)\n  GNU_STACK      0x0 0x0 0x0 0x0 0x0 RW  0x10\n  GNU_RELRO      0x0 0x0 0x0 0x0 0x0 R   0x1\n")
ok(lib.lib and not lib.pie and lib.relro == "parcial", "biblioteca .so: não é PIE de programa; RELRO parcial", vim.inspect(lib))
for _, p in ipairs({ seguro, fraco, lib }) do
  local line = E.protection_summary(p)
  ok(vim.fn.strdisplaywidth(line) <= 52, "resumo das proteções cabe no painel", line)
end
ok(#E.protection_lines(seguro) == 6 and E.protection_lines(fraco)[2]:find("✗", 1, true), "explicação de cada proteção")

section("Reverso: leitores de nm, readelf -d, afl, ps e /proc/maps")
local funcs = E.parse_functions(table.concat({
  "0000000000001139 0000000000000015 T soma(int, int)",
  "000000000000114e 000000000000002a T main",
  "0000000000001180 t rotulo_asm",
  "0000000000001190 T depois",
  "0000000000004010 0000000000000004 D dado",
  "                 U puts",
}, "\n"))
ok(#funcs == 4 and funcs[1].name == "soma(int, int)" and funcs[1].size == 0x15, "funções com nome de C++ e tamanho", vim.inspect(funcs))
ok(funcs[3].name == "rotulo_asm" and funcs[3].size == 0x10, "rótulo sem tamanho vai até a próxima função", vim.inspect(funcs[3]))
local needed = E.needed(table.concat({
  " 0x0000000000000001 (NEEDED)             Shared library: [libm.so.6]",
  " 0x0000000000000001 (NEEDED)             Shared library: [libc.so.6]",
  " 0x000000000000001d (RUNPATH)            Library runpath: [$ORIGIN/lib]",
  "	DLL Name: KERNEL32.dll",
}, "\n"))
ok(vim.deep_equal(needed, { "libm.so.6", "libc.so.6", "runpath: $ORIGIN/lib", "KERNEL32.dll" }), "bibliotecas pedidas (ELF e PE)", vim.inspect(needed))
local afl = D.parse_afl(table.concat({
  "0x00001060    1 46           entry0",
  "0x00001050    1 11           sym.imp.puts",
  "0x00001149    1 30           main",
  "0x00001139    1 16           sym.soma",
}, "\n"))
ok(#afl == 4 and afl[1].name == "main" and afl[4].name == "sym.imp.puts", "radare2: main primeiro, importadas por último", vim.inspect(afl))
local code, engine = D.pick_r2("\n---r2-pdc---\nint main () {\n}\n")
ok(code:find("int main", 1, true) and engine == "pdc", "radare2 sem r2ghidra: usa o pdc", engine)
code, engine = D.pick_r2("undefined8 main(void) {}\n---r2-pdc---\nint main () {}\n")
ok(code == "undefined8 main(void) {}" and engine == "r2ghidra", "radare2 com r2ghidra: usa o pdg", code)
local ps = P.parse_ps("   1234    01:02:03 /usr/bin/python3 app.py --porta 8000\n  99  00:01 sleep 60\n")
ok(#ps == 2 and ps[1].pid == 1234 and ps[1].cmd:find("--porta 8000", 1, true) and ps[2].etime == "00:01", "lista de processos", vim.inspect(ps))
local maps = P.parse_maps(table.concat({
  "55d0c8a00000-55d0c8a01000 r--p 00000000 08:02 1311  /usr/bin/cat",
  "7ffc1a3f0000-7ffc1a411000 rw-p 00000000 00:00 0     [stack]",
  "7f10a0000000-7f10a0021000 rw-p 00000000 00:00 0 ",
}, "\n"))
ok(
  #maps == 3 and maps[1].name == "/usr/bin/cat" and maps[1].to - maps[1].from == 4096 and maps[2].name == "[stack]" and maps[3].name == "",
  "/proc/PID/maps: endereços, permissões e origem",
  vim.inspect(maps)
)

section("Reverso: quem pode anexar a um processo (ptrace_scope)")
ok(P.blocked(1, 0) == nil, "ptrace_scope=0: pode anexar a qualquer processo seu")
if uv.getuid and uv.getuid() ~= 0 then
  ok((P.blocked(1, 1) or ""):find("ptrace_scope=1", 1, true), "ptrace_scope=1: processo que não é filho fica bloqueado, com o motivo", P.blocked(1, 1))
  ok((P.blocked(1, 2) or ""):find("administrador", 1, true), "ptrace_scope=2: só o administrador")
  ok((P.blocked(1, 3) or ""):find("desligado", 1, true), "ptrace_scope=3: desligado")
end
ok(vim.deep_equal(P.attach_cmd("strace", 42, "/tmp/x.log"), { "strace", "-f", "-o", "/tmp/x.log", "-p", "42" }), "strace anexado grava num registro")
ok(P.attach_cmd("gdb", 42)[#P.attach_cmd("gdb", 42)] == "42" and vim.tbl_contains(P.attach_cmd("gdb", 42), "set disassembly-flavor intel"), "gdb anexado, sintaxe Intel")
local start = P.start_cmd("ltrace", "/x/prog com espaço", { "a", "b c" }, "/tmp/l.log")
ok(start[#start] == "b c" and start[#start - 2] == "/x/prog com espaço" and vim.tbl_contains(start, "--"), "iniciar sob ltrace: caminho e argumentos inteiros (sem shell)", vim.inspect(start))
ok(vim.tbl_contains(P.start_cmd("gdb", "/x/p", { "1" }), "--args"), "iniciar no gdb passa os argumentos com --args")

section("Reverso: descompiladores por tipo")
for kind, ids in pairs({
  elf = "r2,ghidra",
  pe = "r2,ghidra",
  macho = "r2,ghidra",
  class = "cfr,javap",
  jar = "cfr,jadx",
  pyc = "pycdc,dis",
  apk = "jadx",
  dex = "jadx",
  wasm = "wasm-decompile,wasm2wat",
}) do
  local _, all = D.for_kind(kind)
  local got = table.concat(vim.tbl_map(function(e)
    return e.id
  end, all), ",")
  ok(got == ids, kind .. ": " .. ids, got)
end
ok(#select(2, D.for_kind("outro")) == 0, "tipo desconhecido: nenhum descompilador")
ok(vim.fn.filereadable(D.scripts .. "/ExportarC.java") == 1, "o script do Ghidra (bin/ghidra/ExportarC.java) existe", D.scripts)
local gcmd = D.ghidra_cmd("/opt/ghidra/support/analyzeHeadless", "/x/prog", "/c/dir", "/c/dir/prog.c")
ok(
  gcmd[4] == "-import" and gcmd[5] == "/x/prog" and vim.tbl_contains(gcmd, "ExportarC.java") and vim.tbl_contains(gcmd, "-deleteProject") and vim.tbl_contains(gcmd, D.scripts),
  "Ghidra headless: importa, roda o ExportarC e apaga o projeto",
  vim.inspect(gcmd)
)
-- motores instalados/ausentes: a mensagem diz as opções e onde instalar
do
  local saved = {}
  for _, e in ipairs(D.engines) do
    saved[e.id], e.bin = e.bin, function() end
  end
  local r = H.user({}, function()
    D.decompile(dir .. "/a.out")
  end)
  ok(r.said("radare2") and r.said("Ghidra") and r.said("DevCheck"), "nenhum instalado: diz as duas opções (radare2, Ghidra) e o :DevCheck", r.all())
  r = H.user({}, function()
    D.decompile(dir .. "/notas.txt")
  end)
  ok(r.said("Strings") and r.left == 0, "tipo sem descompilador: sugere strings e hex", r.all())
  -- os dois instalados: pergunta qual; a resposta escolhe o motor
  local ran
  for _, e in ipairs(D.engines) do
    if e.id == "r2" or e.id == "ghidra" then
      e.bin = function()
        return e.id
      end
      saved[e.id .. ":run"], e.run = e.run, function()
        ran = e.id
      end
    end
  end
  r = H.user({ "Ghidra" }, function()
    D.decompile(dir .. "/a.out")
  end)
  ok(ran == "ghidra" and r.prompts[1]:find("Descompilar", 1, true), "radare2 e Ghidra instalados: pergunta qual usar", vim.inspect(r.prompts))
  for _, e in ipairs(D.engines) do
    e.bin, e.run = saved[e.id], saved[e.id .. ":run"] or e.run
  end
end

section("Reverso: painel (nada passa da caixa)")
for _, ctx in ipairs({
  { path = dir .. "/a.out", kind = "elf", size = 16589, file = "ELF 64-bit LSB pie executable, x86-64, version 1 (SYSV), dynamically linked, interpreter /lib64/ld-linux-x86-64.so.2, not stripped", prot = seguro },
  { path = "/uma/pasta/bem/comprida/para/caber/na/linha/do/painel/de/engenharia/reversa/App.class", kind = "class", size = 900 },
  { path = dir .. "/notas.txt", kind = "outro", size = 9 },
}) do
  for _, width in ipairs({ Painel.width, 50 }) do
    local lines = Painel.lines(ctx, width)
    local worst = 0
    for _, l in ipairs(lines) do
      worst = math.max(worst, vim.fn.strdisplaywidth(l))
    end
    ok(worst <= width - 2, ("%s, largura %d: maior linha %d"):format(ctx.kind, width, worst))
  end
end
do
  local letters, dup = {}, {}
  for _, s in ipairs(Painel.sections({ path = dir .. "/a.out", kind = "elf", size = 1 })) do
    for _, a in ipairs(s.list) do
      if letters[a[1]] or a[1] == "q" then
        dup[#dup + 1] = a[1]
      end
      letters[a[1]] = true
    end
  end
  ok(#dup == 0 and letters.d and letters.c and letters.x and letters.P and letters.t, "ELF: cada ação tem a sua letra (sem repetir, sem o q de sair)", table.concat(dup, " "))
  local class = {}
  for _, s in ipairs(Painel.sections({ path = dir .. "/A.class", kind = "class", size = 1 })) do
    for _, a in ipairs(s.list) do
      class[a[1]] = true
    end
  end
  ok(
    class.c and class.s and class.x and class.o and class.P and not (class.d or class.g or class.p or class.t),
    ".class: descompilar, strings, hex e processos; sem desmontar, gdb, strace e patchelf",
    table.concat(vim.tbl_keys(class), " ")
  )
end
do
  local r = H.user({ "/nao/existe", H.ESC }, function()
    Alvo.set(nil)
    vim.cmd.enew()
    Painel.open()
  end)
  ok(r.said("não existe") and r.prompts[2]:find("✗", 1, true), "sem alvo: pergunta o arquivo; caminho errado explica e pergunta de novo", r.all())
  r = H.user({}, function()
    Painel.open(dir .. "/sumiu.bin")
  end)
  ok(r.said("não existe"), ":Reverso com arquivo que não existe avisa", r.all())
end

---------------------------------------------------------------
if O.is_win or vim.fn.executable("gcc") == 0 then
  section("Reverso: análise de verdade — pulada (precisa de gcc; no Windows os testes usam só os leitores)")
  return
end
section("Reverso: programa de verdade (compilado agora)")
-- avisos de andamento ("Desmontando…") não interessam aqui; H.user continua vendo os dele
local saved_notify = vim.notify
vim.notify = function() end
vim.fn.writefile({
  "#include <stdio.h>",
  "#include <string.h>",
  'static const char *segredo = "senha-muito-secreta";',
  "int soma(int a, int b) { return a + b; }",
  "int main(int argc, char **argv) {",
  '  if (argc > 1 && strcmp(argv[1], segredo) == 0) puts("entrou");',
  '  printf("%d\\n", soma(2, 3));',
  "  return 0;",
  "}",
}, dir .. "/alvo.c")
local bin = dir .. "/alvo"
-- fácil de analisar: sem otimização, sem canário e (no Linux) sem PIE
local flags = { "gcc", "-g", "-O0", "-fno-omit-frame-pointer", "-fno-stack-protector" }
if O.is_linux then
  flags[#flags + 1] = "-no-pie"
end
local cc = vim.system(vim.list_extend(flags, { dir .. "/alvo.c", "-o", bin }), { text = true }):wait(60000)
ok(cc.code == 0 and Alvo.kind(bin) == (O.is_mac and "macho" or "elf"), "compila o programa de teste (sem PIE, sem canário)", cc.stderr)
local tools = {}
for _, t in ipairs({ "readelf", "nm", "objdump", "strings", "xxd", "file" }) do
  tools[t] = vim.fn.executable(t) == 1
end

if O.is_linux and tools.readelf then
  local info
  E.info(bin, function(i)
    info = i
  end)
  wait(function()
    return info ~= nil
  end)
  ok(info and info.kind == "elf" and info.size > 1000, "info: tipo e tamanho", vim.inspect(info))
  ok(info and info.prot and not info.prot.pie and not info.prot.canary and not info.prot.stripped and info.prot.nx, "sem PIE, sem canário, com símbolos (lido do binário)", vim.inspect(info and info.prot))
  ok(not tools.file or (info.file or ""):find("ELF", 1, true), "info: saída do file", info and info.file)
  -- o mesmo fonte com as proteções padrão do sistema: o leitor vê a diferença
  local hard = dir .. "/alvo-protegido"
  vim.system({ "gcc", "-O2", "-fstack-protector-all", "-pie", "-fPIE", "-Wl,-z,relro,-z,now", "-s", dir .. "/alvo.c", "-o", hard }):wait(60000)
  local hinfo
  E.info(hard, function(i)
    hinfo = i
  end)
  wait(function()
    return hinfo ~= nil
  end)
  ok(
    hinfo and hinfo.prot and hinfo.prot.pie and hinfo.prot.canary and hinfo.prot.relro == "total" and hinfo.prot.stripped,
    "compilado protegido e com strip: PIE, canário, RELRO total, sem símbolos",
    vim.inspect(hinfo and hinfo.prot)
  )
  E.summary(bin)
  local text = wait_shown("reverso://resumo alvo")
  ok(text and text:find("== Proteções", 1, true) and (text:find("sha256", 1, true) or vim.fn.executable("sha256sum") == 0), "resumo com proteções e sha256", text)
  E.libs(bin)
  text = wait_shown("reverso://bibliotecas alvo")
  ok(text and text:find("libc.so", 1, true), "bibliotecas pedidas: libc (sem executar o arquivo)", text)
end

if tools.strings then
  E.strings(bin)
  local text = wait_shown("reverso://strings alvo")
  ok(text and text:find("senha-muito-secreta", 1, true), "strings acha o texto escondido no programa", text and #text)
end
if tools.nm and tools.objdump and O.is_linux then
  E.symbols(bin)
  local text = wait_shown("reverso://símbolos alvo")
  ok(text and text:find(" T soma", 1, true) and text:find("U puts", 1, true), "símbolos: função do programa e função importada", text and #text)
  local r = H.user({ "soma" }, function()
    E.disasm(bin)
    wait_shown("reverso://asm alvo · soma")
  end)
  text = shown("reverso://asm alvo · soma")
  ok(text and text:find("<soma>:", 1, true) and not text:find("<main>:", 1, true), "desmontar função: só a escolhida", r.all())
  ok(not text or uv.os_uname().machine ~= "x86_64" or text:find("rbp", 1, true) and not text:find("%rbp", 1, true), "sintaxe Intel em x86 (sem %)", text)
  ok(r.prompts[1] and r.prompts[1]:find("Função", 1, true), "pergunta a função (main primeiro)", vim.inspect(r.prompts))
  E.disasm_all(bin)
  -- "asm alvo · soma" também começa assim: espera o buffer do programa inteiro
  local full
  wait(function()
    for _, b in ipairs(vim.api.nvim_list_bufs()) do
      if vim.api.nvim_buf_get_name(b):match("reverso://asm alvo$") then
        full = table.concat(vim.api.nvim_buf_get_lines(b, 0, -1, false), "\n")
      end
    end
    return full ~= nil
  end, 20000)
  ok(full and full:find("<main>:", 1, true) and full:find("<soma>:", 1, true), "desmontar tudo: main e soma", full and #full)
  -- arquivo grande: pergunta antes de desmontar tudo
  local saved_max = E.max_full
  E.max_full = 10
  r = H.user({ "Não" }, function()
    E.disasm_all(bin)
  end)
  E.max_full = saved_max
  ok(r.prompts[1] and r.prompts[1]:find("Desmontar tudo", 1, true), "arquivo grande: pergunta antes de desmontar tudo", vim.inspect(r.prompts))
end
vim.cmd("silent! %bwipeout!")

section("Reverso: ferramenta que falta")
do
  local r = H.user({}, function()
    ok(Alvo.capture({ "ferramenta-que-nao-existe", "x" }, function() end) == false, "capture devolve false sem o programa")
  end)
  ok(r.said("não está instalado") and r.said("DevCheck") and r.said("Engenharia reversa"), "diz o que falta e o grupo do :DevCheck", r.all())
end

if tools.xxd then
  section("Reverso: editor hexadecimal (ida e volta, com .bak)")
  local alvo = bytes("patch.bin", "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
  Hex.open(alvo)
  local hexbuf
  wait(function()
    for _, b in ipairs(vim.api.nvim_list_bufs()) do
      if vim.api.nvim_buf_get_name(b):find("hex://", 1, true) then
        hexbuf = b
      end
    end
    return hexbuf ~= nil
  end)
  ok(hexbuf and vim.bo[hexbuf].buftype == "acwrite" and vim.bo[hexbuf].filetype == "xxd", "abre num buffer próprio (salvar passa pela pergunta)")
  if hexbuf then
    local first = vim.api.nvim_buf_get_lines(hexbuf, 0, 1, false)[1]
    ok(first:find("4142 4344", 1, true), "mostra os bytes", first)
    vim.api.nvim_buf_set_lines(hexbuf, 0, 1, false, { (first:gsub("4142 4344", "6162 4344", 1)) })
    -- "Não": nada muda, nem .bak aparece
    local r = H.user({ 2 }, function()
      ok(Hex.write(hexbuf, alvo) == false, "responder Não: não grava")
    end)
    ok(io.open(alvo, "rb"):read("*a"):sub(1, 4) == "ABCD" and not uv.fs_stat(alvo .. ".bak"), "responder Não: arquivo intacto e sem .bak", r.all())
    r = H.user({ 1 }, function()
      ok(Hex.write(hexbuf, alvo) == true, "responder Sim: grava")
    end)
    local now = io.open(alvo, "rb"):read("*a")
    ok(now == "abCDEFGHIJKLMNOPQRSTUVWXYZ0123456789", "só os bytes alterados mudam; o tamanho fica igual", now)
    ok(io.open(alvo .. ".bak", "rb"):read("*a"):sub(1, 4) == "ABCD", "o original fica em .bak")
    ok(r.prompts[1]:find(".bak", 1, true), "a pergunta avisa da cópia .bak", r.prompts[1])
    -- segunda gravação: o .bak antigo (o original de verdade) é mantido
    vim.api.nvim_buf_set_lines(hexbuf, 0, 1, false, { (vim.api.nvim_buf_get_lines(hexbuf, 0, 1, false)[1]:gsub("6162 4344", "7a7a 4344", 1)) })
    r = H.user({ 1 }, function()
      Hex.write(hexbuf, alvo)
    end)
    ok(io.open(alvo, "rb"):read("*a"):sub(1, 2) == "zz" and io.open(alvo .. ".bak", "rb"):read("*a"):sub(1, 4) == "ABCD" and r.said("mantida"), "segunda gravação não troca o .bak", r.all())
  end
  ok(Hex.number("0x1000") == 4096 and Hex.number("4096") == 4096 and Hex.number("1f") == nil and Hex.number("") == nil, "offset: decimal ou 0x…")
  -- arquivo grande: pergunta o trecho; valor errado explica e pergunta de novo
  local saved_max = Hex.max
  Hex.max = 8
  local r = H.user({ "abc", "0x4", "4" }, function()
    Hex.open(alvo)
  end)
  Hex.max = saved_max
  ok(r.said("Número inválido") and r.left == 0, "arquivo grande: pede offset e tamanho, valor errado pergunta de novo", r.all())
  vim.cmd("silent! %bwipeout!")
end

if O.is_linux then
  section("Reverso: processo rodando (este próprio Neovim e um filho)")
  local me = uv.os_getpid()
  local lines = P.info_lines(me)
  local text = table.concat(lines or {}, "\n")
  ok(lines and text:find("Programa", 1, true) and text:find("nvim", 1, true) and text:find("== Mapa de memória", 1, true), "/proc: programa, arquivos abertos e mapa de memória", #text)
  ok(P.info_lines(4194000) == nil, "processo que não existe → nil")
  -- copia um pedaço da memória de um processo filho e acha nele o texto do programa
  local child = vim.system({ "sleep", "30" })
  wait(function()
    return (io.open("/proc/" .. child.pid .. "/maps") ~= nil)
  end, 5000)
  ok(P.descends(child.pid, me) and not P.descends(1, me), "o filho descende do Neovim; o init não")
  ok(P.blocked(child.pid, 1, true) == nil, "ptrace_scope=1: o próprio Neovim lê a memória de um filho")
  ok(P.blocked(child.pid, 1) ~= nil, "ptrace_scope=1: gdb/strace são irmãos do programa, não o pai: bloqueado")
  local found
  P.list(function(l)
    found = l
  end)
  wait(function()
    return found ~= nil
  end)
  local has_child, has_me = false, false
  for _, p in ipairs(found or {}) do
    has_child = has_child or p.pid == child.pid
    has_me = has_me or p.pid == me
  end
  ok(has_child and not has_me, "lista de processos: acha o filho e esconde o próprio Neovim", #(found or {}))
  local region
  for _, m in ipairs(P.parse_maps(io.open("/proc/" .. child.pid .. "/maps"):read("*a"))) do
    if not region and m.perms:sub(1, 1) == "r" and m.name:find("sleep", 1, true) then
      region = m
    end
  end
  local out, why = nil, "sem região"
  if region then
    out, why = P.read_memory(child.pid, region.from, region.to, dir .. "/mem.bin")
  end
  ok(out and io.open(out, "rb"):read(4) == "\127ELF", "copia uma região da memória do processo (começa com o cabeçalho ELF)", why)
  child:kill(9)
end
vim.notify = saved_notify

---------------------------------------------------------------
section("Laboratório Linux (strace, ltrace, valgrind, gdb+GEF num container)")
local Lab = require("custom.reverso.laboratorio_linux")
local inner = Lab.inner("strace", "vaza.c", { "it's ok" }, "s.log")
ok(inner:find("^gcc %-std=c17 %-g %-O0") and inner:find("-no-pie", 1, true) and inner:find([['it'\''s ok']], 1, true), "fonte C: compila no perfil Análise e passa o argumento com aspas", inner)
ok(Lab.inner("valgrind", "prog", {}, "v.log") == "valgrind --leak-check=full --show-leak-kinds=all --track-origins=yes --log-file='/log/v.log' './prog'", "ELF: roda direto, sem compilar", Lab.inner("valgrind", "prog", {}, "v.log"))
ok(Lab.inner("gdb", "a.cpp", {}, "x"):find("^g%+%+ %-std=c%+%+20") ~= nil, "fonte C++ compila com g++")
local cmd = table.concat(Lab.cmd("docker", "ltrace", "/tmp/x", "a.c", {}, "/tmp/log", "l.log"), " ")
ok(cmd:find("--cap-add=SYS_PTRACE", 1, true) and cmd:find("nofile=1024:1024", 1, true) and cmd:find("/tmp/x:/w", 1, true) and cmd:find(Lab.image, 1, true), "container com ptrace, limite de arquivos (valgrind) e a pasta montada", cmd)
ok(Lab.image:match("^nvim%-lab%-linux:%x+$") ~= nil, "a etiqueta da imagem acompanha o Dockerfile", Lab.image)
if O.is_linux then
  ok(Lab.wanted("strace") == (vim.fn.executable("strace") == 0), "Linux: lab só quando falta a ferramenta")
else
  ok(Lab.wanted("strace") and Lab.wanted("ltrace") and Lab.wanted("valgrind"), O.name .. ": strace, ltrace e valgrind vão para o lab")
end
ok(not Lab.wanted("objdump"), "ferramenta que não é do lab nunca vai para ele")

-- De verdade: precisa do Docker rodando. Constrói a imagem só com NVIM_TESTE_LAB=1
-- (no CI do Linux) ou se ela já existir.
local engine = Lab.engine()
local running = engine and vim.system({ engine, "info" }, { text = true }):wait().code == 0
local has_img = running and vim.system({ engine, "image", "inspect", Lab.image }, { text = true }):wait().code == 0
if running and not has_img and vim.env.NVIM_TESTE_LAB == "1" then
  local dir = tmp .. "/lab-img"
  vim.fn.mkdir(dir, "p")
  vim.fn.writefile(vim.split(Lab.dockerfile, "\n"), dir .. "/Dockerfile")
  local b = vim.system({ engine, "build", "-q", "-t", Lab.image, dir }, { text = true }):wait()
  ok(b.code == 0, "constrói a imagem do laboratório", b.stderr)
  has_img = b.code == 0
end
if not has_img then
  io.stdout:write("  (laboratório de verdade pulado: sem " .. (engine or "docker") .. " rodando ou sem a imagem; NVIM_TESTE_LAB=1 constrói)\n")
else
  local w, log = tmp .. "/lab-w", tmp .. "/lab-log"
  vim.fn.mkdir(w, "p")
  vim.fn.mkdir(log, "p")
  vim.fn.writefile({
    "#include <stdio.h>",
    "#include <stdlib.h>",
    "#include <string.h>",
    "int main(int c, char **v) { char *p = malloc(32); strcpy(p, c > 1 ? v[1] : \"oi\"); puts(p); return 0; }",
  }, w .. "/vaza.c")
  local function run(tool)
    local c = Lab.cmd(engine, tool, w, "vaza.c", { "it's ok" }, log, tool .. ".log")
    table.remove(c, vim.fn.index(c, "-it") + 1) -- sem terminal no teste
    return vim.system(c, { text = true }):wait()
  end
  local function read_log(name)
    local f = io.open(log .. "/" .. name, "r")
    local s = f and f:read("*a") or ""
    if f then
      f:close()
    end
    return s
  end
  local r = run("strace")
  ok(r.code == 0 and read_log("strace.log"):find([[write(1, "it's ok\n"]], 1, true), "strace: vê a escrita do programa", r.stderr)
  r = run("ltrace")
  ok(r.code == 0 and read_log("ltrace.log"):find("malloc(32)", 1, true), "ltrace: vê o malloc", r.stderr)
  r = run("valgrind")
  ok(r.code == 0 and read_log("valgrind.log"):find("definitely lost: 32 bytes", 1, true), "valgrind: acha o vazamento de 32 bytes", r.stderr .. read_log("valgrind.log"))
end

section("Etapa 2: alvo da sessão e cópias do editor hex")
do
  local Alvo = require("custom.reverso.arquivo_analisado")
  local Hex = require("custom.reverso.editor_hex")
  local R = require("custom.codigo.executar_projeto")
  local dir = H.tmp .. "/alvo"
  local function built(path)
    vim.fn.mkdir(vim.fs.dirname(dir .. "/" .. path), "p")
    vim.fn.writefile({ "int main(){}" }, dir .. "/" .. path)
    local out = R.out_path(dir .. "/" .. path)
    vim.fn.mkdir(vim.fs.dirname(out), "p")
    vim.fn.writefile({ path }, out)
    return out
  end
  H.caso("alvo", function()
    Alvo.set(nil)
    local a, b = built("aula1/exerc.c"), built("aula2/exerc.c")
    ok(a ~= b, "dois fontes de mesmo nome têm binários diferentes", a)
    local got
    local function get()
      Alvo.get(function(p)
        got = p
      end)
      return got
    end
    vim.cmd.edit(vim.fn.fnameescape(dir .. "/aula1/exerc.c"))
    ok(get() == vim.fs.normalize(a), "alvo: o do arquivo aberto", got)
    vim.cmd.edit(vim.fn.fnameescape(dir .. "/aula2/exerc.c"))
    ok(get() == vim.fs.normalize(b), "abriu outro arquivo: o alvo acompanha", got)
    Alvo.set(a)
    ok(get() == a, "alvo escolhido pela pessoa fica", got)
    Alvo.set(nil)
    vim.fn.delete(vim.fs.dirname(a), "rf")
    vim.fn.delete(vim.fs.dirname(b), "rf")
    vim.cmd("silent! %bwipeout!")
  end)
  H.caso("hex", function()
    local f = dir .. "/prog"
    local function put(p, text)
      local h = assert(io.open(p, "wb"))
      h:write(text)
      h:close()
    end
    local function get(p)
      local h = io.open(p, "rb")
      return h and h:read("*a") or nil, h and h:close()
    end
    local function patch(text) -- o que o :w do editor hex faz com as cópias
      local bak = Hex.backup(f)
      put(f, text)
      if Hex.remember then
        Hex.remember(f, bak)
      end
      return bak
    end
    put(f, "versao 1")
    patch("versao X")
    patch("versao Y")
    ok(get(f .. ".bak") == "versao 1" and not uv.fs_stat(f .. ".bak2"), "gravações seguidas mantêm o mesmo .bak")
    vim.uv.sleep(20)
    put(f, "versao 2") -- recompilado
    local bak = patch("versao Z")
    ok(bak == f .. ".bak2" and get(f .. ".bak2") == "versao 2" and get(f .. ".bak") == "versao 1", "recompilado depois da cópia: a cópia nova vai para .bak2", bak)
  end)
end
