# Mapa: reverso

<!-- Gerado por scripts/mapa.lua. Não edite: mude o código e gere de novo. -->

[Índice](00-indice.md)

## `lua/custom/reverso/analise_estatica.lua`

REVERSO · ESTÁTICO: o que dá para saber de um programa PARADO. Nada aqui executa o arquivo analisado: só leem os bytes dele (file, readelf, nm, strings, objdump). Por isso as bibliotecas vêm do `readelf -d`, e não do `ldd`, que roda o carregador do próprio arquivo.

- **Quem usa:** `lua/custom/reverso/init.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/sistema_operacional.lua`, `lua/custom/reverso/arquivo_analisado.lua`
- **Testes que citam:** `tests/reverso.lua`
- **Funções públicas:**
  - `protections(text)`: Lê a saída de `readelf -W -h -l -d -S -s` (em inglês)
  - `protection_summary(p)`: uma linha para o painel: "PIE ✓ · NX ✓ · RELRO total · canário ✗ · símbolos ✓"
  - `protection_lines(p)`: explicação de cada proteção (tela de resumo)
  - `info(path, cb)`: Informação básica (usada pelo painel)
  - `summary(path)`: Resumo: tipo, tamanho, identidade (sha256) e as proteções explicadas
  - `sections(path)`
  - `symbols(path)`: Símbolos do programa (.symtab) e os importados/exportados (.dynsym), com os
  - `needed(text)`: bibliotecas pedidas e caminhos de procura, da seção dinâmica (`readelf -d`) ou
  - `libs(path)`
  - `strings(path)`: Textos dentro do arquivo, com o offset em hexadecimal (o mesmo do editor hex)
  - `parse_functions(text)`: Desmontagem
  - `objdump_args(path, extra)`: argumentos do objdump para `path` (Intel só em x86; -C = nomes de C++ legíveis)
  - `disasm_all(path)`
  - `disasm(path)`: Escolhe uma função (main primeiro) e desmonta só ela. Sem nomes (strip): tudo.

## `lua/custom/reverso/arquivo_analisado.lua`

REVERSO · ALVO: qual arquivo está sendo analisado, de que tipo ele é (pelos primeiros bytes, não pela extensão) e as peças que os outros arquivos da pasta usam: rodar uma ferramenta sem shell e mostrar a saída.

- **Quem usa:** `lua/custom/reverso/analise_estatica.lua`, `lua/custom/reverso/descompilar.lua`, `lua/custom/reverso/editor_hex.lua`, `lua/custom/reverso/init.lua`, `lua/custom/reverso/programa_em_execucao.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/codigo/executar_projeto.lua`
- **Testes que citam:** `tests/reverso.lua`
- **Funções públicas:**
  - `kind(path)`: tipo do arquivo pelos bytes mágicos (nil = não deu para ler)
  - `is_x86(path)`: ELF/PE de x86 (32 ou 64 bits)? Decide a sintaxe Intel na desmontagem.
  - `size_text(n)`: "16,2 KB"
  - `candidates()`: Escolha do alvo
  - `set(path)`: troca o alvo da sessão (caminho já conferido por quem chama)
  - `choose(cb)`: pergunta o arquivo (Tab completa); valor errado explica e pergunta de novo
  - `get(cb)`: alvo escolhido; sem escolha, o do arquivo aberto agora (não o do primeiro arquivo
  - `bin(...)`: Ferramentas
  - `missing(what)`: aviso padrão de ferramenta ausente (diz onde instalar)
  - `capture(cmd, cb, opts)`: Roda `cmd` (lista, sem shell) e entrega a saída: cb(stdout, res). Mensagens em
  - `show(title, text, ft)`: Abre `text` (texto ou linhas) ao lado, só leitura; q fecha. → buffer

## `lua/custom/reverso/descompilar.lua`

REVERSO · DESCOMPILAR: do binário de volta a algo parecido com o fonte. Um "motor" por ferramenta; o painel oferece os que servem para o tipo do arquivo e estão instalados (os outros aparecem no aviso, com o :DevCheck).

- **Quem usa:** `lua/custom/reverso/init.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/sistema_operacional.lua`, `lua/custom/reverso/arquivo_analisado.lua`
- **Testes que citam:** `tests/devcheck.lua`, `tests/reverso.lua`
- **Funções públicas:**
  - `workdir(path, engine)`: pasta de trabalho do par (arquivo, motor); muda quando o arquivo muda
  - `r2()`
  - `parse_afl(text)`: Funções da saída do `afl` do radare2: programa primeiro (main na frente), importadas no fim
  - `pick_r2(out)`: escolhe a parte do r2ghidra (pdg) se ela veio; senão o pseudo-C do próprio radare2 (pdc)
  - `ghidra()`: Ghidra (headless)
  - `ghidra_cmd(bin, path, dir, out)`: linha de comando do Ghidra: importa, analisa, exporta o C e apaga o projeto temporário
  - `for_kind(kind)`: motores que servem para o tipo → instalados, todos
  - `decompile(path)`: Descompila `path`: um motor instalado → usa; vários → pergunta

## `lua/custom/reverso/editor_hex.lua`

REVERSO · HEX: ver e alterar os bytes de um arquivo (xxd), e os campos do ELF que o patchelf troca (interpretador e rpath).

- **Quem usa:** `lua/custom/reverso/init.lua`, `lua/custom/reverso/programa_em_execucao.lua`
- **Depende de:** `lua/custom/base/ajustes_salvos.lua`, `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/reverso/arquivo_analisado.lua`
- **Testes que citam:** `tests/reverso.lua`
- **Funções públicas:**
  - `backup_path(path)`: onde fica o original desta versão do arquivo → caminho, já existe?
  - `remember(path, bak)`: depois de gravar: lembra a cópia e como o arquivo ficou
  - `backup(path)`: cópia do original, uma por versão → caminho da cópia, se foi criada agora
  - `number(text)`: decimal ("4096") ou hexadecimal com 0x ("0x1000") → número, ou nil
  - `write(buf, path)`: Grava os bytes do buffer hex em `path` (xxd -r escreve cada linha no offset
  - `open(path)`
  - `patch(path)`: patchelf

## `lua/custom/reverso/init.lua`

REVERSO: painel de engenharia reversa (\<leader>B, :Reverso [arquivo]). Mostra o arquivo em análise (tipo, tamanho, proteções) e uma letra para cada ação. Aqui só a tela; a lógica fica nos arquivos da pasta:

- **Quem usa:** `lua/custom/base/inicializacao.lua`, `lua/plugins/reverso.lua`
- **Depende de:** `lua/custom/base/janela_de_lista.lua`, `lua/custom/reverso/analise_estatica.lua`, `lua/custom/reverso/arquivo_analisado.lua`, `lua/custom/reverso/descompilar.lua`, `lua/custom/reverso/editor_hex.lua`, `lua/custom/reverso/laboratorio_linux.lua`, `lua/custom/reverso/programa_em_execucao.lua`
- **Testes que citam:** `tests/reverso.lua`, `tests/telas.lua`
- **Funções públicas:**
  - `sections(ctx)`: Ações em duas partes; cada uma: { letra, rótulo, função(ctx) }
  - `lines(ctx, width)`: Linhas do painel: mesma margem dos dois lados, nada passa de width - 2
  - `open(path)`: Abre o painel para `path` (sem ele: o alvo da sessão, o arquivo aberto, ou pergunta)

## `lua/custom/reverso/laboratorio_linux.lua`

REVERSO · LABORATÓRIO LINUX: valgrind, strace, ltrace e gdb+GEF dentro de um container Debian. Essas ferramentas leem o kernel e o formato ELF do Linux: não existem no macOS nem no Windows. No Linux, o lab só entra quando a ferramenta não está instalada.

- **Quem usa:** `lua/custom/reverso/init.lua`, `lua/custom/reverso/programa_em_execucao.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/sistema_operacional.lua`, `lua/custom/codigo/executar_projeto.lua`, `lua/custom/servidores/executar_com_previa.lua`
- **Testes que citam:** `tests/reverso.lua`
- **Funções públicas:**
  - `engine()`: docker ou podman (nil = nenhum)
  - `wanted(tool)`: `tool` vai para o lab? (fora do Linux sempre; no Linux só se faltar a ferramenta)
  - `inner(tool, name, args, log)`: Comando dentro do container: compila (se for fonte) e roda sob a ferramenta
  - `cmd(engine, tool, dir, name, args, logdir, log)`: Comando completo (lista) para o terminal
  - `source_for(path)`: O fonte de um binário que não é ELF: o runner compila \<pasta>/\<nome>.cpp em
  - `target(path, kind, cb)`: o que montar e rodar: pasta + nome dentro dela → cb(dir, name)
  - `has_image(engine, cb)`: a imagem existe? → cb(true|false)
  - `build(engine, cb)`: constrói a imagem num terminal (mostra o progresso) → cb() se deu certo
  - `ensure(cb)`: engine pronto e imagem construída → cb(engine)
  - `run(tool, path, kind, args, logdir, log, on_exit)`: Roda `path` (binário ou fonte) sob `tool` no laboratório

## `lua/custom/reverso/programa_em_execucao.lua`

REVERSO · PROCESSO: programa RODANDO (Linux: ptrace e /proc).

- **Quem usa:** `lua/custom/reverso/init.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/sistema_operacional.lua`, `lua/custom/codigo/cmake.lua`, `lua/custom/codigo/executar_projeto.lua`, `lua/custom/reverso/arquivo_analisado.lua`, `lua/custom/reverso/editor_hex.lua`, `lua/custom/reverso/laboratorio_linux.lua`, `lua/custom/servidores/executar_com_previa.lua`
- **Testes que citam:** `tests/reverso.lua`
- **Funções públicas:**
  - `supported()`: Só no Linux; nos outros diz o que usar no lugar
  - `parse_ps(text)`: Lista de processos
  - `list(cb)`: processos do usuário, os mais novos primeiro (sem o próprio Neovim) → cb(lista)
  - `ptrace_scope()`: Permissão para anexar (ptrace)
  - `descends(pid, ancestor)`: `pid` descende de `ancestor`?
  - `blocked(pid, scope, itself)`: por que este usuário não consegue anexar a `pid` (nil = consegue)
  - `guard(pid, run, sudo_ok, itself)`: Chama run(prefixo) com {} ou {"sudo"}; se o kernel bloqueia, explica e deixa escolher.
  - `attach_cmd(tool, pid, log)`: comando (lista) que anexa `tool` ao processo
  - `start_cmd(tool, path, args, log)`: comando (lista) que inicia `path` já sob `tool`
  - `attach(tool, pid)`
  - `attach_dap(pid)`: debugger do Neovim (DAP, codelldb) anexado ao processo: breakpoints no código-fonte
  - `confirm_exec(path, cb)`: Pergunta antes de EXECUTAR um arquivo que não saiu do runner desta config
  - `start(tool, path)`: Inicia `path` sob gdb, strace, ltrace ou valgrind (pergunta os argumentos).
  - `parse_maps(text)`: /proc: mapas de memória, arquivos abertos, ambiente
  - `info_lines(pid)`: Texto com o que /proc conta do processo → linhas (nil = processo sumiu)
  - `maps(pid)`
  - `environ(pid)`: variáveis de ambiente do processo (podem conter senhas: só aparecem a pedido)
  - `read_memory(pid, from, to, out)`: Copia [from, to) da memória do processo para um arquivo → caminho | nil, motivo
  - `dump(pid)`: Escolhe uma região legível do processo e abre no editor hex (cópia: o processo não muda)
  - `core(pid)`: core dump do processo inteiro (gcore, vem com o gdb): abre depois com `gdb programa core`
  - `menu(pid, cmd)`
  - `pick()`: Escolhe um processo seu e abre o menu dele
