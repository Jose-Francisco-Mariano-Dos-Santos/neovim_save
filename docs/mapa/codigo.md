# Mapa: codigo

<!-- Gerado por scripts/mapa.lua. Não edite: mude o código e gere de novo. -->

[Índice](00-indice.md)

## `lua/custom/codigo/aprender.lua`

APRENDER: curso completo de um assunto com o Claude como professor. :Aprender [assunto] / \<leader>aL

- **Quem usa:** `lua/custom/base/inicializacao.lua`, `lua/plugins/claude.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/sistema_operacional.lua`
- **Testes que citam:** `tests/codigo.lua`
- **Funções públicas:**
  - `desktop_in(home, roots)`: Primeira pasta de Área de trabalho que existe: no perfil, depois nas pastas do OneDrive
  - `desktop()`: Área de trabalho do sistema. Pergunta ao sistema uma vez só (no Windows é um PowerShell, lento).
  - `base()`
  - `slug(name)`: Nome da pasta: "C++" → "cpp", "C#" → "csharp", "Spring Boot" → "spring-boot"
  - `subjects(base)`: Assuntos já começados (pastas com CLAUDE.md), o mais recente primeiro
  - `find(name, base)`: Curso já começado com esse nome: vale o título, o nome da pasta ou o que viraria a pasta.
  - `title(dir)`: Nome do assunto salvo no CLAUDE.md ("# Professor de \<assunto>")
  - `rules(name)`: As regras atuais desta config para um assunto (o texto do CLAUDE.md novo)
  - `prepare(name, base, dir)`: Cria a pasta do assunto com as regras (não sobrescreve o que já existe).
  - `rules_state(dir)`: As regras desta config mudaram depois que o curso foi criado?
  - `rules_update(dir)`: Troca o CLAUDE.md pelas regras atuais; o anterior fica em CLAUDE.md.bak
  - `rules_keep(dir)`: Fica com o CLAUDE.md como está e não pergunta de novo até as regras mudarem outra vez
  - `current_file(dir)`: Arquivo para abrir em cima: a aula mais recente, senão o PLANO, senão o CLAUDE.md
  - `first_prompt(dir)`: Primeira mensagem ao professor (nova ou retomando)
  - `tab_of(dir)`: Aba em que o curso desta pasta já está aberto (marcada em M.start)
  - `start(name, dir)`: Abre o curso: aba própria, aula em cima, Claude embaixo.
  - `open(name)`: :Aprender [assunto] — sem assunto, lista os cursos começados e oferece um novo

## `lua/custom/codigo/banco_de_dados.lua`

BANCO DE DADOS (\<leader>D): acha as conexões do projeto e abre cada uma na tela (TUI) do tipo dela ou no cliente do próprio banco, e roda um arquivo .sql (ou a seleção) numa conexão.

- **Quem usa:** `lua/custom/servidores/publicar/containers_do_servidor.lua`, `lua/plugins/banco_de_dados.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/servidores/tuneis_ssh.lua`
- **Testes que citam:** `tests/codigo.lua`
- **Funções públicas:**
  - `parse_url(url, name)`: "postgresql://u:p@h:5432/db?x=1" (também jdbc:…, sqlite:arquivo, caminho .db) → BancoConn
  - `is_internal(c)`: a conexão chega daqui? Um host sem ponto (db, postgres, mysql) é nome de
  - `url(c)`: URL da conexão no formato que a tela dela entende (lazysql, dblab, vi-mongo, iredis)
  - `describe(c)`: texto curto para a lista: onde está e qual banco
  - `read_env(lines)`: .env e compose.yaml
  - `expand(v, env)`: ${VAR}, ${VAR:-padrão}, ${VAR:?erro}, $VAR com os valores de `env`
  - `from_env(env, root)`: conexões descritas num .env
  - `image_kind(image)`: imagem do compose → tipo de banco (nil = não é banco)
  - `compose_services(text)`: Lê os serviços de um compose.yaml (sem biblioteca de YAML: só o que importa,
  - `from_compose(text, env, root)`: conexões dos serviços de banco de um compose.yaml
  - `root(buf)`: pasta do projeto do buffer atual (onde estão .env / compose / .git)
  - `collect(root)`
  - `container(c)`: Comandos dos clientes
  - `client(c, batch)`: Cliente interativo ou para rodar SQL (`batch`) → cmd, env (nil se o banco do Docker está parado).
  - `wrap_script(c, text)`: o que o SQL precisa em volta para parar no primeiro erro e sair (Oracle)
  - `ponte(c, cb)`: sobe (ou reaproveita) a ponte e chama cb(c) com host/porta daqui
  - `fechar_pontes()`: fecha as pontes abertas nesta sessão
  - `lazysql()`: \<leader>Dl: o lazysql sozinho, com as conexões que ele mesmo guarda
  - `vimongo_config(c)`: vi-mongo não aceita URL na linha de comando: um config dele só para esta
  - `tui_cmd(c)`: comando da tela da conexão (sem ponte: c já aponta para host/porta daqui) → cmd, env
  - `tui(c)`: abre a conexão na tela do tipo dela (passando pela ponte, se o banco só existe no Docker)
  - `open_client(c)`: abre o cliente do banco (psql, mysql, sqlite3, sqlcmd, sqlplus, mongosh, redis-cli, cqlsh)
  - `run_text(c, text, label)`: Roda `text` (um arquivo .sql, .js do Mongo, comandos do Redis…) na conexão;
  - `pick(root, prompt, cb)`: escolhe uma conexão do projeto → cb(c)
  - `paste(cb)`: nova conexão a partir de uma URL (fica nesta sessão)
  - `add(c)`: guarda uma conexão nesta sessão (a stack chama com o túnel já aberto)
  - `menu(c, root)`: menu de uma conexão
  - `open()`: \<leader>Dd: conexões do projeto → menu
  - `is_local(c)`: o banco está neste PC? Pela stack (\<leader>kx) ou por um túnel (\<leader>kt) o
  - `run(range)`: \<leader>Dr: roda o arquivo (ou a seleção) na última conexão usada neste projeto
  - `run_choose(range)`: \<leader>DR: escolher de novo onde o \<leader>Dr roda
  - `from_stack(nome, url)`: A stack (\<leader>kx) abriu um túnel até o banco do servidor: guarda a

## `lua/custom/codigo/cmake.lua`

CMAKE: configurar / compilar / executar / depurar / testar sem plugin. (substitui o cmake-tools.nvim)

- **Quem usa:** `lua/custom/codigo/executar_projeto.lua`, `lua/custom/codigo/painel_do_projeto.lua`, `lua/custom/reverso/programa_em_execucao.lua`, `lua/plugins/aparencia.lua`, `lua/plugins/cmake.lua`
- **Depende de:** `lua/custom/base/ajustes_salvos.lua`, `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/nucleos_cpu.lua`, `lua/custom/base/sistema_operacional.lua`, `lua/custom/codigo/executar_projeto.lua`
- **Testes que citam:** `tests/codigo.lua`
- **Funções públicas:**
  - `root(buf)`: Projeto e estado salvo
  - `state(root)`
  - `has_presets(root)`: Presets (CMakePresets.json / CMakeUserPresets.json)
  - `presets(root, cb)`: Presets de configuração visíveis: {name, desc}. Usa o próprio cmake
  - `build_dir(root)`
  - `kits(cb)`: compiladores do PATH com a versão de cada um, sem travar a tela
  - `is_gui(tj)`
  - `targets(root)`
  - `executables(root)`
  - `configure_cmd(root)`
  - `cache_moved(root)`: O cache foi criado noutra pasta (projeto copiado/movido)? Aí todo configure/build falha.
  - `link_compile_commands(root)`: compile_commands.json na raiz: o clangd procura nela antes de \<raiz>/build.
  - `status()`: Para a statusline: "󱌢 alvo · Debug" quando o buffer está num projeto CMake.
  - `drop_missing_kit(root)`: O compilador salvo (\<leader>mk) foi desinstalado? Volta ao padrão e diz.
  - `ensure(root, force, cb)`: Configura se preciso (ou se `force`) e chama `cb` quando estiver pronto
  - `build_args(root, target)`: o mesmo build como lista (vim.system, sem shell)
  - `wipe_and_configure(root, question, on_cancel, cb)`: Apaga a pasta de build atual (pede confirmação) e configura do zero; depois chama `cb`
  - `split_args(s, win)`: Separa argumentos como o shell: respeita "aspas duplas", 'simples' e \
  - `run_cmd(root, t)`: Linha que roda o executável do alvo (na raiz): argumentos + entrada do painel.
  - `tasks(root)`: Tarefas para \<leader>rs (comandos de shell, rodam na raiz)

## `lua/custom/codigo/cpp_gerar_funcao.lua`

C++: gerar a implementação de uma função declarada no header.

- **Quem usa:** `lua/plugins/codigo.lua`
- **Depende de:** nenhum módulo da config
- **Testes que citam:** `tests/codigo.lua`
- **Funções públicas:**
  - `declaration(buf)`: Lê a declaração sob o cursor
  - `full_name(info)`: nome completo: banco::Conta::soma (uma friend é do namespace, não da classe)
  - `signature(info, inside)`: A assinatura da definição. `inside` = vai ser escrita dentro de `namespace x { }`
  - `param_shape(params)`: Tipos dos parâmetros, sem nomes/espaços: {"int a", "const T& b = x"} → "int,constT&"
  - `scan(src, lang)`: O que um arquivo já define: funções (com o namespace em volta), blocos de namespace
  - `find_definition(info, scan)`: A definição de `info` que já existe no arquivo lido por M.scan (mesmo nome E mesmos
  - `plan(info, scan, lines)`: Onde escrever e o que escrever: `at` = linha (0-based) antes da qual entra
  - `implement()`

## `lua/custom/codigo/docker.lua`

CÓDIGO · DOCKER (local): gestão de containers deste PC fora do Kubernetes — Compose (up/down/logs/ps/build), build de um Dockerfile e limpeza (prune). O painel de containers em si (logs, start/stop/remover) fica em custom/servidores/servicos.lua (docker); aqui ficam as ações de projeto. Atalhos em…

- **Quem usa:** `lua/plugins/kubernetes.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/codigo/executar_projeto.lua`, `lua/custom/servidores/executar_com_previa.lua`
- **Testes que citam:** `tests/codigo.lua`
- **Funções públicas:**
  - `compose()`
  - `build()`
  - `images()`: imagens locais: o painel kdd é só de containers; aqui lista e remove imagens
  - `prune()`

## `lua/custom/codigo/executar_projeto.lua`

RUNNER: executar / compilar / testar o projeto ou o arquivo atual.

- **Quem usa:** `lua/custom/codigo/cmake.lua`, `lua/custom/codigo/docker.lua`, `lua/custom/codigo/painel_do_projeto.lua`, `lua/custom/codigo/placas.lua`, `lua/custom/projetos/executar_e_compactar.lua`, `lua/custom/projetos/templates.lua`, `lua/custom/reverso/arquivo_analisado.lua`, `lua/custom/reverso/laboratorio_linux.lua`, `lua/custom/reverso/programa_em_execucao.lua`, `lua/plugins/cmake.lua`, `lua/plugins/codigo.lua`, `lua/plugins/kubernetes.lua`, `lua/plugins/web.lua`
- **Depende de:** `lua/custom/base/ajustes_salvos.lua`, `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/sistema_operacional.lua`, `lua/custom/codigo/cmake.lua`, `lua/custom/codigo/placas.lua`
- **Testes que citam:** `tests/codigo.lua`, `tests/reverso.lua`
- **Funções públicas:**
  - `settings(key)`
  - `save_settings()`
  - `apply_io(cmd, s, style)`: Argumentos e entrada no fim do comando, no jeito de cada ferramenta
  - `java_mains(root)`: Classes com main() em src/main/java: {"pacote.Classe", ...}
  - `purge_broken_classes(root)`: O jdtls (LSP do Java) compila no mesmo target/classes do Maven. Arquivo com erro
  - `choose_main(root, cb, force)`: Maven sem classe no pom: acha a classe com main (uma → usa; várias → pergunta
  - `profile(file)`: perfil do arquivo (sem escolha = o primeiro, que compila como sempre compilou)
  - `compile_args(ft, f, flags)`: mesma compilação como lista de argumentos (vim.system, sem shell)
  - `focus_code()`: Atalho usado com o foco no terminal/quickfix/explorer: volta para a janela de
  - `close_term()`: Fecha o terminal da execução anterior (e mata o programa, se ainda roda)
  - `save_files(dir)`: Salva os arquivos modificados do projeto que vai rodar (o .git acima de `dir`,
  - `exec(cmd, cwd, opts)`: `cwd` pode vir com o motivo de não haver comando (de file_cmd): é mostrado.
  - `parse_errors(text, cwd)`: Saída de gcc/clang/ld/CMake → itens da quickfix. Linhas de contexto ficam
  - `quickfix(title, text, cwd, open)`: Preenche a quickfix com a saída do compilador; `open` abre a janela
  - `system_cmd(cmd, cwd, resolve)`: Acha o programa de cmd[1] → (lista pronta para vim.system, ou nil se não existe).
  - `compile(cmd, cwd, title, on_ok)`: Compila com vim.system (lista de argumentos, sem shell). Erro → quickfix
  - `detect(buf)`: Projeto do buffer atual: a raiz mais profunda vence; empate -> ordem de M.projects.
  - `action(action, project, root)`
  - `run_file(from_action)`: Rodar só o arquivo. C/C++ de um projeto CMake: pergunta antes (sozinho, o
  - `input_file(file, create)`: Arquivo de entrada para o programa: \<nome>.in, input.txt, in.txt ou entrada.txt
  - `run_file_input()`: Executa o arquivo com a entrada vinda de um arquivo (stdin \< input.txt)
  - `run_file_sanitize(thread)`: C/C++: compila com AddressSanitizer + UBSan + STL de debug (vazamentos, acesso inválido,
  - `debug_file()`: C/C++: compila com -g -O0 e abre o debugger (codelldb) no arquivo atual.
  - `show_asm()`: C/C++: o assembly que o compilador gera para o arquivo atual (sintaxe Intel em
  - `clangd_single(client, buf)`
  - `test_file()`
  - `tasks()`
  - `custom()`
  - `destructive(cmd)`
  - `rerun()`

## `lua/custom/codigo/ferramentas_de_linguagem.lua`

FERRAMENTAS DE LINGUAGEM (:Ferramentas): qual servidor (LSP), formatador e linter cada linguagem usa, em ordem de preferência, e quando o Mason instala. Máquina nova: nada a fazer, tudo sai desta tabela.

- **Quem usa:** `lua/custom/base/abertura_rapida.lua`, `lua/custom/base/inicializacao.lua`, `lua/custom/manutencao/espaco_em_disco.lua`, `lua/plugins/formatacao.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/janela_de_lista.lua`, `lua/custom/base/sistema_operacional.lua`
- **Testes que citam:** `tests/ferramentas.lua`, `tests/mason.lua`
- **Funções públicas:**
  - `package(tool)`: Escolhas
  - `installed(pkg)`
  - `active(lang)`: a linguagem existe neste PC (ou é das que valem sempre)?
  - `plan(lang)`: O que uma linguagem usa neste PC
  - `enabled()`: linguagens ligadas (sem as que a pessoa desligou)
  - `startup_packages()`: pacotes instalados na abertura: { [pacote] = true }
  - `spare_packages()`: pacotes que são só reserva (de linguagens ligadas): não instalar sozinho
  - `vtsls_vue()`: Ligação com os plugins (lua/plugins/formatacao.lua)
  - `servers(servers)`: Servidores do nvim-lspconfig: liga o escolhido e desliga as reservas.
  - `ensure(list)`: completa a lista do Mason; tira dela o que aqui é só reserva
  - `formatters(opts)`: conform.nvim: formatadores por tipo de arquivo, na ordem da tabela
  - `linters(opts)`: nvim-lint: linters por tipo de arquivo; o que não está instalado fica calado em vez de dar erro
  - `parsers(list)`: parsers do tree-sitter das linguagens que existem neste PC
  - `java_major()`: versão do Java que o jdtls vai usar (JAVA_HOME, depois o PATH); nil = não descobriu
  - `read_java()`: Lê a versão do Java. Chamar ANTES de o Mason ler o catálogo: numa máquina nova ele o lê
  - `adjust_catalog(specs)`: Catálogo do Mason, ao ser lido: num Java antigo o jdtls passa a ser o que roda nele
  - `jdtls_too_new()`: o jdtls instalado é novo demais para o Java daqui?
  - `jdtls_url(url, latest)`: A Eclipse apaga os builds do jdtls depois de algumas semanas, e o catálogo do Mason
  - `rescue_jdtls(pkg, cb)`: jdtls falhou: tenta uma vez pelo endereço permanente → cb(deu_certo)
  - `watch_mason()`: a mesma saída quando quem instala é o próprio Mason, na abertura
  - `install(pkgs, cb)`: instala pelo Mason o que falta de `pkgs` → cb(instalados, falharam)
  - `for_buffer(buf)`: linguagens de um buffer (o Angular é reconhecido pela pasta, não pelo tipo do arquivo)
  - `on_open(buf)`: 1º arquivo de uma linguagem: instala o que falta dela
  - `install_now(all)`: :Ferramentas! → instala agora o que falta e espera (bom para preparar uma máquina):
  - `lines()`: Linhas de :Ferramentas
  - `open()`

## `lua/custom/codigo/painel_do_projeto.lua`

PAINEL DE PROJETO (\<leader>r, :Projeto): que projeto é, como vai rodar (argumentos, entrada, classe/alvo), o resultado da última vez e uma letra para cada ação. As letras repetem os atalhos antigos: \<leader>r + r = executar (o antigo \<leader>rr), + b = compilar, + f = só o arquivo... A lógica fica…

- **Quem usa:** `lua/custom/base/inicializacao.lua`, `lua/custom/interface/paineis_ide.lua`, `lua/plugins/codigo.lua`
- **Depende de:** `lua/custom/base/janela_de_lista.lua`, `lua/custom/codigo/cmake.lua`, `lua/custom/codigo/executar_projeto.lua`
- **Testes que citam:** `tests/codigo.lua`
- **Funções públicas:**
  - `context()`
  - `last_line()`: "Última": resultado da última compilação e da última execução
  - `actions(ctx)`
  - `lines(ctx, width)`: Monta as linhas (duas colunas de ações, mesma margem dos dois lados)
  - `set_args(ctx)`: Argumentos do programa (CMake guarda os dele; o resto fica em projetos.json)
  - `set_profile(ctx)`: Perfil de compilação do arquivo C/C++ avulso (R.profiles); vale para f, i e A
  - `input_candidates(dir)`: Arquivos candidatos a entrada: *.in e *.txt da pasta do projeto/arquivo
  - `set_input(ctx)`: Escolhe o arquivo que vira a entrada (stdin) do programa
  - `open()`

## `lua/custom/codigo/pedidos_ao_claude.lua`

Pedidos prontos para o Claude Code (claudecode.nvim). Monta o texto com a referência @arquivo#Lx-y do trecho atual e envia ao terminal do Claude (abre e espera conectar se ainda não estiver rodando).

- **Quem usa:** `lua/plugins/claude.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`
- **Testes que citam:** `tests/codigo.lua`
- **Funções públicas:**
  - `send(text)`
  - `ask(kind)`: Pedido pronto (explain/review/tests/doc) sobre a seleção ou o arquivo
  - `fix()`: Corrigir os diagnósticos da seleção / da linha atual (ou do arquivo, se a linha não tiver)
  - `prompt()`: Pergunta livre sobre a seleção / o arquivo

## `lua/custom/codigo/placas.lua`

Placas (PlatformIO, sem interface gráfica): \<leader>E / :Esp ESP32, ESP8266, Arduino (Uno, Nano, Mega…), Pico, STM32, Teensy.

- **Quem usa:** `lua/custom/base/inicializacao.lua`, `lua/custom/codigo/executar_projeto.lua`, `lua/plugins/placas.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/sistema_operacional.lua`, `lua/custom/codigo/executar_projeto.lua`
- **Testes que citam:** `tests/atalhos.lua`, `tests/devcheck.lua`, `tests/esp.lua`, `tests/placas.lua`
- **Funções públicas:**
  - `bin()`: caminho do script: PATH, ~/.local/bin ou o bin/esp desta config (máquina nova)
  - `bash()`: Windows: o bash do Git (entende C:/...). O bash.exe do System32 é o WSL,
  - `cmd(args)`: comando completo de `esp <args>`: no Windows vai pelo bash do Git → lista, ou nil e o motivo
  - `valid_board(id)`: mesma regra do script para o ID da placa
  - `valid_name(name)`: mesma regra do script: letras, números, _ e -, sem começar com -
  - `root(buf)`: pasta com platformio.ini acima do buffer (ou do cwd)
  - `state(root)`: Escolhas guardadas por projeto, ambientes e lista de placas
  - `save_state()`
  - `envs(root)`: placas ([env:...]) do platformio.ini, na ordem do arquivo
  - `default_envs(root)`: placas do default_envs ([platformio]): só elas são usadas quando nenhuma foi escolhida
  - `foreign(root)`: o arquivo aberto é de fora de `root`? (o projeto veio da pasta atual do Neovim)
  - `confirm_target(root, what, cb)`: Antes de gravar/apagar: mostra projeto e placa. Pergunta quando dá para errar: arquivo
  - `libs(root)`: bibliotecas do lib_deps (todas as placas do projeto, sem repetir)
  - `options(root, want)`: opções do script com o que foi escolhido para o projeto: -e \<placa> e
  - `pick_board(prompt, cb)`: escolhe a placa numa lista (as mais usadas + digitar o ID); cb(id)
  - `term(args, cwd, on_ok)`: roda `esp <args>` no terminal de baixo; on_ok() se terminar com sucesso
  - `novo(name, board)`: Criar
  - `importar(file, board)`: :Esp importar [sketch.ino] [placa]; sem arquivo, usa o .ino do buffer ou pergunta.
  - `move_buffers(old, new)`: Renomear
  - `leave_project(root)`: O Windows não renomeia uma pasta em uso: nem o cwd do Neovim nem o do clangd
  - `renomear(new_name)`: :Esp renomear [novo]; sem nome, pergunta (padrão = nome atual)
  - `port_connected(port, cb)`: a porta está ligada agora? → cb(bool). No Windows "COM3" não é um arquivo: pergunta ao script
  - `parar()`: fecha o monitor serial (\<leader>Em/\<leader>Eg) e libera a porta para outro programa
  - `apagar()`: apaga a flash inteira: só depois do "Sim" ("Não" vem primeiro)
  - `ambiente(name)`: Placa (ambiente) e porta do projeto
  - `placa(id)`: :Esp placa [id]; acrescenta um [env:\<id>] ao projeto (o mesmo código em outra placa)
  - `parse_ports(text)`: "porta\<TAB>descrição" por linha (saída de `esp portas --lista`)
  - `porta(port)`: :Esp porta [porta|auto]; fixa a porta do projeto (duas placas ligadas ao mesmo tempo)
  - `portas()`
  - `detectar()`: \<leader>Ed: mostra ao vivo o que o sistema detecta ao plugar/desplugar (udevadm, sem sudo)
  - `usb()`: \<leader>Ev: dispositivos USB e portas seriais por nome (o chip da placa aparece?)
  - `placas(filter)`: :Esp placas [filtro]; sem filtro, as mais usadas
  - `lib(action, ...)`: :Esp lib [buscar|instalar|remover|listar] [nome]
  - `command(opts)`: :Esp \<subcomando> [args]
