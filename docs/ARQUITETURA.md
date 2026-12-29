# Arquitetura: onde fica cada coisa

Mapa para quem vai mexer na config, seja pessoa ou IA. Regra geral: **uma pasta = uma área; um arquivo = uma funcionalidade**. Em pastas com `init.lua`, o topo desse arquivo lista as partes da pasta.

- `lua/plugins/`: **quais** plugins e **quais atalhos**. Só descreve o que existe.
- `lua/custom/`: **a lógica**. Cada módulo só é carregado (`require`) quando um atalho ou comando dele é usado.

**Mapa gerado:** [`docs/mapa/`](mapa/00-indice.md) lista, por área, cada módulo com resumo, funções públicas, quem usa, de quem depende e quais testes o citam. Sai do próprio código (`nvim --headless -u NONE -l scripts/mapa.lua`), então não se edita à mão; `tests/mapa.lua` falha se ele ficar velho. Este arquivo aqui é o manual: decisões, convenções e onde mexer.

## Quero mexer em…

| Assunto | Arquivo |
|---|---|
| Diferenças Linux / macOS / Windows (portas, shell, IP, firewall) | `lua/custom/base/sistema_operacional.lua` |
| Avisos, perguntas, porta/valor validado, janela flutuante | `lua/custom/base/avisos_e_perguntas.lua` |
| Comando que mexe na rede (volta agendada, confere a internet, desfaz sozinho) | `lua/custom/base/acao_segura.lua` |
| Janela de lista com teclas (painel, segurança, portas, chaves…) | `lua/custom/base/janela_de_lista.lua` |
| Comandos `:Template`, `:Servers`, `:DevCheck`…; otimizações do tree-sitter | `lua/custom/base/inicializacao.lua` |
| Núcleos de CPU (clangd, CMake) | `lua/custom/base/nucleos_cpu.lua` |
| Tela inicial / contador de busca | `lua/custom/interface/{tela_inicial,contador_de_busca}.lua` |
| Ordem da abertura: o arquivo é desenhado antes de LSP, lint, git e Mason (evento `User ArquivoNaTela`); nas linguagens de `M.heavy` (C++, TS, PHP…) o tree-sitter também entra depois, na primeira vez. Plugin que não muda o texto da tela e pesa ao abrir arquivo: pôr `event = after_file` em `plugins/abertura.lua` | `lua/custom/base/abertura_rapida.lua` |
| Cores (paleta JetBrains sobre o tokyonight, barra de status, abas, `<leader>uB`) / painéis nas posições do JetBrains (`Alt+1`…, `<leader>i`) | `lua/custom/interface/{tema_jetbrains,paineis_ide}.lua`, ligados em `plugins/aparencia.lua` |
| Painel de atalhos (o que abre no `<leader>`; substitui o which-key, desligado em `plugins/atalhos.lua` e ligado em `config/autocmds.lua`). `init.lua` é o motor: uma foto dos atalhos por abertura (`build_snapshot`, pelo `lhsraw`), `collect` por nível, `next_key` lê a tecla inteira (UTF-8 ou especial de 3 bytes). **Executar = devolver o `lhs` ao Neovim com remap** (`exec`), nunca chamar o callback à mão: é isso que mantém `expr`, contagem, seleção visual e os erros iguais a digitar o atalho. Grupo novo: uma linha em `grupos.lua` (`M.groups`); seções da tela: `M.sections` (tecla fora delas vai para "Outros"); rótulo curto: `atalhos/rotulos.lua` | `lua/custom/interface/atalhos/{init,grupos}.lua` + `lua/custom/interface/atalhos/rotulos.lua` |
| Tabelas markdown em comentários (extmarks: `conceal` + `virt_text` inline + `virt_lines` nas bordas; tree-sitter confirma que é comentário/string; `.md` fica com o render-markdown) / seguir links markdown (`<CR>`/`gf` nos .md, `gx` global que cai no gx original) | `lua/custom/interface/{tabelas_markdown,links_markdown}.lua`, ligados em `custom/base/inicializacao.lua` |
| Arquivos repetidos → hardlink: grupos de pacotes do Mason com o mesmo conteúdo (`M.mason_groups`; hoje eslint/css/json/html-lsp). O gancho é o evento `package:install:success` do `mason-registry`, registrado no `opts` de um spec do mason em `plugins/web.lua` (o `init` não mescla entre specs); roda em outro processo (`nvim -l arquivos_repetidos.lua`) 3 s depois do último evento. Só junta mesmo caminho + tamanho + modo + conteúdo; troca atômica (link temporário + rename) | `lua/custom/base/arquivos_repetidos.lua` |
| Documentação. **README** = vitrine para o GitHub (o que faz, por área, com link para o guia; instalação rápida; cola de atalhos e comandos). **Guias** (`docs/guias/NN-tema.md`; `:Guias`, `<leader>Ug`, `h` na tela inicial) = todo o detalhe, por objetivo; o manual que antes estava no README foi dividido entre eles. Estrutura de um guia: título → `[← Índice]` → "Você vai precisar / No fim você sabe" → atalhos → receitas → problemas comuns → ideias para mostrar → rodapé `← anterior · Índice · próximo →`. Guia novo: arquivo em `docs/guias/` + link no `00-indice.md` + rodapé do anterior. O teste (`tests/interface.lua`) confere que todo link aponta para arquivo/seção existente, que todo guia está no índice e que todo atalho citado existe na cola do README ou no código: **mudou um atalho, atualize a cola e o guia**. **Manual** (`docs/manual/<assunto>/NN-tema.md`; `:Manual`, `<leader>Um`) = o uso completo de cada ferramenta que os painéis usam por baixo (gdb, psql, ssh, kubectl…), uma pasta por assunto e um só `00-indice.md`; não repete os guias, aponta para eles. O mesmo teste confere as páginas (e, nas duas pastas, que toda linha de tabela tem as colunas do cabeçalho: `|` dentro de célula vai com barra) | `lua/custom/interface/guias.lua` + `docs/guias/` + `docs/manual/` |
| Painel do projeto (`<leader>r`, `:Projeto`): só a tela; cada letra chama o `executar_projeto`/`cmake`. As letras repetem os atalhos antigos (`<leader>r` + `r` = executar). Nenhuma linha passa de `M.width - 2` (testado) | `lua/custom/codigo/painel_do_projeto.lua` |
| Executar / compilar / testar (lógica do painel). Tipo de projeto com `compile` (Maven, Gradle, Go) compila com `vim.system` antes de rodar; `prepare` pergunta o que falta (classe do Maven). Argumentos/entrada/classe por projeto em `stdpath("state")/projetos.json` (`M.settings`, `M.apply_io`). Maven: `purge_broken_classes` apaga `.class` com erro que o jdtls grava em `target/classes` (senão o Maven diz "ok"). Regra: C/C++ e CMake **compilam com `vim.system` (`runner.compile`) e os erros vão para a quickfix**; o terminal (um só, reaproveitado) roda apenas o programa. Foco: programa de console pega o teclado enquanto roda e, ao terminar, o foco volta ao código em modo normal (`TermClose`); alvo gráfico (`cmake.is_gui`: glfw/SDL/raylib/GL...) nem pega o teclado. `<leader>rl` recompila (`M.last.redo`). Arquivo avulso: o clangd recebe as flags do runner (`clangd_single`) | `lua/custom/codigo/executar_projeto.lua` |
| Perfis de compilação do C/C++ avulso (`R.profiles`: Padrão, Release, Pequeno, Análise; `R.profile(arquivo)` devolve o escolhido, guardado em `projetos.json` com a chave do arquivo) e `R.show_asm` (assembly do compilador, tecla `A`). Perfil novo: uma linha em `R.profiles` | `lua/custom/codigo/executar_projeto.lua` |
| Servidor (LSP), formatador e linter por linguagem (`:Ferramentas`): tabela única `M.languages`, com ordem de preferência e nível de instalação. **Linguagem nova: uma entrada nela.** `lua/plugins/formatacao.lua` só entrega a tabela ao lspconfig, conform, nvim-lint, Mason e tree-sitter, por cima dos extras do LazyVim. Os servidores ficam com `mason = false` e são instalados pelo `ensure_installed` do Mason (pelo mason-lspconfig, a 1ª abertura de uma máquina nova não baixava nenhum); os de nível “abrir”, pelo `on_open`. Terminada a instalação, o LazyVim religa pelo evento `FileType`. `jdtls`: `adjust_catalog` fixa a versão que roda no Java instalado, e `rescue_jdtls` usa o endereço permanente quando a Eclipse apaga o build. C/C++ formata pelo clangd, que lê o `.clang-format`. Modelos em `templates/formato/` | `lua/custom/codigo/ferramentas_de_linguagem.lua`, `lua/plugins/formatacao.lua` |
| CMake (`<leader>m`). Depois do configure: `link_compile_commands` troca link velho na raiz e o clangd reinicia se a pasta mudou; cache de outra pasta (projeto movido) oferece apagar e refazer | `lua/custom/codigo/cmake.lua` |
| Implementar função no .cpp | `lua/custom/codigo/cpp_gerar_funcao.lua` |
| Placas pelo PlatformIO: ESP32, ESP8266, Arduino, Pico, STM32, Teensy (`<leader>E`, `:Esp`). A lógica mora no script `bin/esp` (`~/.local/bin/esp` é um link para ele); o módulo só pergunta, abre o terminal (`M.term`) e passa `-e`/`--porta`. **Placa nova na lista: duas tabelas iguais**, `PLACAS` no script (dá a plataforma) e `M.boards` no Lua (a lista da tela); o teste confere que batem. Placa fora da lista: o script pergunta a plataforma ao `pio boards --json-output`. Por família (`bloco_env`, `arquivo_clangd`): decodificador de exceção e flags do `.clangd`. Placa (`esp_env`) e porta (`esp_port`) do projeto ficam no `projetos.json` do runner (`M.state`, `M.options`). No bash, `x="$(raiz_ou_erro)"` sempre em linha própria: dentro de `cd "$(...)"` o erro não para o script. Testes do script usam um `pio` falso no PATH e rodam no CI dos três sistemas. **Portabilidade do script**: bash 3.2 (macOS), nada de `sed -i` (use `trocar`), Python por `python_ou_erro` (`$PY`; saída sempre com `tr -d '\r'`, mensagens com acento ficam no bash). No Windows quem roda é o bash do Git: sempre monte o comando com `M.cmd(args)`, nunca `{ M.bin(), ... }`. Dependências no grupo "Placas" do `devcheck.lua` | `lua/custom/codigo/placas.lua` + `bin/esp` |
| Pedidos prontos ao Claude (`<leader>a`) | `lua/custom/codigo/pedidos_ao_claude.lua` |
| Docker deste PC (`<leader>kd*`): compose, build, imagens, prune | `lua/custom/codigo/docker.lua` |
| Banco de dados (`<leader>D`; atalhos e o desligamento do dadbod em `lua/plugins/banco_de_dados.lua`). `M.collect` junta as conexões (`.env` → `M.from_env`, `compose.yaml` → `M.from_compose` lido pela indentação, sem biblioteca de YAML, arquivos SQLite, `M.session`). **Tipo de banco novo: uma linha em `M.kinds`** (cliente, porta, `tui`) + o caso dele em `M.url`, `M.client` e, se tiver tela, `M.tui_cmd`. Senha nunca em arquivo: vai por variável (`PGPASSWORD`, `IREDIS_URL`, `NVIM_BANCO_URL` do vi-mongo); só o dblab e o sqlplus a recebem na linha de comando. Banco só do Docker: `M.container` acha o container pelos rótulos do Compose; cliente = `docker exec`, telas = `M.ponte` (socat em `127.0.0.1`, fechada no `VimLeavePre`). A stack do servidor entra por `M.from_stack` | `lua/custom/codigo/banco_de_dados.lua` |
| Curso do zero com o Claude como professor (`<leader>aL`, `:Aprender`): as regras do professor estão em `M.protocol` e viram o `CLAUDE.md` da pasta do assunto (`<Área de trabalho>/aprender/<assunto>/`); o estado do curso mora nos arquivos (PLANO/PROGRESSO), nunca na conversa. Retomar vai pela **pasta** (`M.find`), não pelo título; a aba do curso é marcada com `vim.t.aprender_dir` e reaproveitada (`M.tab_of`). A Área de trabalho vem do sistema (`xdg-user-dir`, PowerShell no Windows) e fica guardada em `M._desktop`. `.claude/regras-da-config.md` guarda as últimas regras que o curso recebeu ou recusou: é com ela que `M.rules_state` decide se pergunta antes de trocar o `CLAUDE.md` (o anterior vai para `CLAUDE.md.bak`). Abre o terminal pelo `claudecode.terminal.open` (cwd = pasta, embaixo) | `lua/custom/codigo/aprender.lua` |
| Templates de arquivo/projeto (`<leader>T`) | `lua/custom/projetos/templates.lua` + `templates/` (`servidor/` = servidores prontos com compose; `ia/`, `dados/`, `simulacao/` = projetos Python com `Makefile` e `.venv` próprio, que o runner roda como projeto Make). Categoria nova que deva subir no seletor para um filetype: `M.ft_categories` |
| Snippets próprios | `lua/custom/projetos/snippets.lua` + `snippets/` |
| Úteis: comando, dependência, zip/tar, enviar (`<leader>U`) | `lua/custom/projetos/executar_e_compactar.lua` |
| Placa não aparece (`<leader>Ed` `udevadm monitor` sem sudo; `<leader>Ev` `lsusb` + `/dev/serial/by-id`; só Linux): `term_temporario` encerra o processo ao fechar a janela. Não são subcomandos do `bin/esp` (ficam fora de `M.subcommands`); o `esp portas` sem placa cita os dois | `lua/custom/codigo/placas.lua` |
| Buscar e substituir no projeto (`<leader>sr`; a tela e a regex do Vim ficam em `lua/plugins/editor.lua`): pré-filtro com o `rg`. `M.literal_seed` devolve o trecho que TODA linha casada contém, ou `nil` (lê todos os arquivos) quando a regex tem alternativa, quantificador, classe `[...]` ou `\c`. Na dúvida é `nil`: pré-filtro errado esconde resultado | `lua/custom/projetos/buscar_e_substituir.lua` |
| Live Server (também na rede local) / debug no navegador / requisições `.http` | `lua/custom/web/{live_server,depurar_no_navegador,requisicoes_http}.lua` |
| Instalar dependências do sistema. `optional = true` numa ferramenta: aparece com ○, não conta como faltando e só instala com `--opcionais`. **Tolerância:** nomes com alternativas `a|b` (pkg/brew/winget); no Linux o script gerado confere cada nome antes (`want`, funções de `M.pm_shell` por gerenciador) e sugere os parecidos; lote → um por vez; cada instalador próprio é um passo isolado (`sh_step` no bash, `Step` no PowerShell) e o fim lista `FALHAS`. Instaladores próprios: `script` (Linux, `M.prelude`), `sh_mac` (`M.prelude_mac`, pasta bin do Homebrew), `ps` (`M.prelude_win`, `%LOCALAPPDATA%\nvim-tools` + atalhos `.cmd`; **no PowerShell `$b` = `$B`: laços usam `$n`**). Detecção: `M.where` procura também em `M.extra_dirs()` (igual a `os.extra_bin_dirs()`, que `inicializacao.lua` acrescenta ao PATH do Neovim; um teste confere que as listas batem). `lab = true`: ferramenta só do Linux que no macOS/Windows vai para o laboratório (Docker). Teste "todo sistema instala sozinho" falha se uma ferramenta obrigatória ficar só com `manual` | `lua/custom/manutencao/devcheck.lua` (script avulso: `nvim -l lua/custom/manutencao/devcheck.lua`, `--so a,b`) |
| Laboratório Linux do `<leader>B`: valgrind/strace/ltrace/gdb+GEF num container Debian (docker ou podman) quando a ferramenta não existe no sistema (`Lab.wanted`). Fonte C/C++ é compilado lá; ELF roda direto; Mach-O/PE → acha o fonte (`source_for`). Imagem `nvim-lab-linux:<sha do Dockerfile>` (mudar `M.dockerfile` reconstrói). `--ulimit nofile=1024` é obrigatório (o valgrind recusa o limite padrão do Docker); `SYS_PTRACE` + `seccomp=unconfined` para ptrace. Teste real com `NVIM_TESTE_LAB=1` (CI Linux) | `lua/custom/reverso/laboratorio_linux.lua` |
| Espaço em disco (`:Espaco`): Mason, caches e Docker, com remoção por item. Cache novo: uma linha em `M.caches`; toda remoção passa por `M.removal` (pergunta + comando), que os testes conferem sem apagar nada | `lua/custom/manutencao/espaco_em_disco.lua` |

### Servidores e acesso remoto: `lua/custom/servidores/`

| Assunto | Arquivo |
|---|---|
| Menu `:Servers` e índice da pasta | `init.lua` |
| `servers.json`: lista de servidores, checagens, túneis, apps; exportar/importar | `dados_salvos.lua` |
| Montar o `ssh`, rodar no servidor, testar a conexão, explicar a falha | `ssh.lua` |
| Prévia editável de script + terminal que avisa ao terminar | `executar_com_previa.lua` |
| Portas (deste PC ou do servidor) e rede local | `portas_e_rede_local.lua` |
| Checagens, monitor, aviso "󰒍 2 fora" na barra | `monitor.lua` |
| Túneis SSH | `tuneis_ssh.lua` |
| systemd, Docker, firewall | `servicos.lua` |
| Cadastrar/remover servidor, menu do servidor, executar comando | `gerenciar_servidores.lua` |
| Painel `<leader>ks` | `painel_geral.lua` |
| **Outros aparelhos entrando NESTE PC** por SSH (`<leader>kh`) | `este_pc/init.lua` |
| ↳ receber a chave por curl e conferir | `este_pc/receber_chave.lua` |
| ↳ chaves autorizadas (`<leader>kA`) | `este_pc/chaves_ssh.lua` |
| ↳ servidor SSH em cada sistema (scripts) | `este_pc/servidor_ssh.lua` |
| **O que este PC expõe** (`<leader>kz`) | `seguranca/init.lua` |
| ↳ o que o Neovim abriu, com prazo | `seguranca/acessos_abertos.lua` |
| ↳ o que está aberto por fora | `seguranca/procurar_portas_abertas.lua` |
| ↳ avisos em segundo plano | `seguranca/verificacao_automatica.lua` |
| ↳ porta temporária no ufw (só rede local, fecha ao terminar) | `seguranca/porta_temporaria.lua` |
| **Mostrar pasta/app deste PC** (`<leader>kie`) | `compartilhar/init.lua` |
| ↳ servidor HTTP só-leitura / link da Cloudflare | `compartilhar/{servidor_pasta,link_cloudflare}.lua` |
| ↳ link reserva pela 443 (pinggy.io); também o SSH de outra rede do `<leader>kh` | `compartilhar/link_pinggy.lua` |
| ↳ ponte TLS → sshd para esse SSH de outra rede (o `tls@` do pinggy só repassa o TLS). Python pelo `O.python()`; `on_stop` fecha o item da Segurança se a ponte cair | `este_pc/ponte_tls.{lua,py}` |
| ↳ **Acesso de outra rede** (menu do `<leader>kh`): caminhos ordenados por quanto firewall atravessam — Tailscale → link 443 → serviço oculto Tor (`.onion`) → chisel; `M.methods` diz o que está pronto, `M.help_text` explica a escada | `este_pc/acesso_remoto.lua` |
| ↳ serviço oculto Tor (`.onion`) para o SSH: sobe um Tor próprio (sem root) com `HiddenServiceDir` apontando para o sshd. Fura o bloqueio mais pesado (tudo vai por dentro do Tor; pontes obfs4 se o Tor for bloqueado) | `este_pc/acesso_onion.lua` |
| **Levar o projeto para um servidor** (`<leader>kw`) | `publicar/init.lua` |
| ↳ preparar servidor / containers / Oracle Cloud | `publicar/{preparar_servidor,containers_do_servidor,oracle_cloud}.lua` |
| ↳ dados de stack/deploy | `publicar/dados_de_publicacao.lua` |
| ↳ bancos da stack (o que cada um põe no compose, variáveis das apps, banco próprio de cada app, endereço para o `<leader>D`) | `publicar/bancos_do_servidor.lua` |

### Rede e saída para a internet: `lua/custom/rede/` (`<leader>ki*`, `:Rede`)

| Assunto | Arquivo |
|---|---|
| Menu `:Rede` e índice (`M.sections`; túneis, compartilhar, rede local e firewall só apontam para `servidores/`) | `init.lua` |
| Como este PC sai: IP, DNS, VPN/proxy/Tor, vazamento; texto da lualine (`M.status`, guardado por 1 s) | `conexao_atual.lua` |
| Proxy do Neovim (variáveis de ambiente), SOCKS por `ssh -D`, proxychains | `proxy.lua` |
| WireGuard, OpenVPN, Tailscale | `vpn.lua` |
| Tor (systemd do usuário, do sistema ou em primeiro plano) | `tor.lua` |
| Internet do celular e hotspot (nmcli) | `hotspot.lua` |
| Chisel (túnel sobre HTTP/S); o instalador do Linux é o `script` da ferramenta no `devcheck.lua` | `chisel.lua` |
| Cascata "publicar de qualquer rede" | `publicar_de_qualquer_rede.lua` |

Regras desta pasta:
- **O que cada sistema suporta é o que o DevCheck declara** (`only` no grupo de rede do `devcheck.lua`): WireGuard/Tor/chisel em Linux e macOS, nmcli só no Linux, Tailscale nos três. Onde a ação não existe, a tela **diz onde fazer** no sistema (app do WireGuard, Tor Browser, Ajustes) em vez de mandar bash para o PowerShell.
- Comando que muda por sistema (rota padrão, DNS) mora em `base/sistema_operacional.lua` (`default_route_cmd`, `dns_cmd`).
- **VPN ligada = interface com nome de VPN E com IPv4** (`saida.vpn_from`): o macOS mantém `utun0..3` do sistema só com IPv6. Nomes comparados em minúsculas (no Windows é o nome da placa).
- **Ligado ≠ em uso** (`conexao_atual.summary`): a VPN só conta como saída se a rota da internet sai pelo IP dela (`exit_ip`); Tor/Xray/WARP são achados pela porta (`M.LOCAL`) e o Tor é confirmado pelo site dele.
- WireGuard: `/etc/wireguard` é só do root; a lista junta a pasta (se legível, senão `sudo -n`), as interfaces ativas e as conexões do NetworkManager (`vpn.merge_wg`). Sem conseguir listar, a tela liga pelo nome.
- JSON de fora (`tailscale status --json`) traz `null` como `vim.NIL`: confira com `type(x) == "table"` antes de indexar.
- Leitores de saída (`parse_*`, `is_vpn_name`, `merge_wg`) são funções puras, testadas com texto gravado em `tests/rede.lua`.

### Arsenal, Red Team e Blue Team: `lua/custom/arsenal/` (`<leader>H`, `<leader>A`, `:RedTeam`, `:BlueTeam`)

| Assunto | Arquivo |
|---|---|
| Painel (só a tela e as teclas), igual para os dois times | `init.lua` |
| Lista de times, campos de cada ferramenta (documentados no topo), `each` e `lint` | `catalogo.lua` |
| Ferramentas de ataque / de defesa (só dados) | `red_team.lua` / `blue_team.lua` |
| Estado no PC e comando oficial por sistema (`METHODS`/`ORDER`) | `instalacao.lua` |
| Contagem e relatório | `relatorio.lua` |

Regras desta pasta:
- **Instalação sempre de fonte oficial**: gerenciador de pacotes, `go`/`cargo`/`pipx`/`gem`/`npm` ou o instalador do próprio projeto (`script`), nunca `curl | sh`. Snap ou tap feito por terceiros não entra. `g` abre o repositório.
- **O jeito de instalar é o primeiro que já funciona neste PC** (`Instalacao.options`): pacote `apt` só vale se a distribuição o tiver (`O.apt_has`), porque o Kali tem vários que o Debian não tem.
- Ferramenta nova: um bloco em `M.tools` e o id em **uma** categoria de `M.sections` (o teste cobra). Time novo: um arquivo de dados e o id em `Catalogo.teams`.
- Executável com nome comum: `native = true` ignora scripts homônimos (`httpx` do Python).

Funções, histórico e pendências: `docs/HANDOFF_RED_TEAM.md`.

### Engenharia reversa: `lua/custom/reverso/` (`<leader>B`, `:Reverso`)

| Assunto | Arquivo |
|---|---|
| Painel (só a tela; letras = ações, em duas partes: Parado e Rodando) | `init.lua` |
| Alvo da sessão, tipo do arquivo pelos bytes mágicos (`Alvo.kind`), e as duas peças que todos usam: `Alvo.capture` (roda ferramenta sem shell, com `LC_ALL=C`) e `Alvo.show` (saída ao lado, só leitura) | `arquivo_analisado.lua` |
| Programa parado: proteções (`E.protections` lê o `readelf`), seções, símbolos, bibliotecas, strings, desmontagem por função (faixa de endereços do `nm`, nunca o nome) | `analise_estatica.lua` |
| Descompiladores: uma entrada por motor em `M.engines` (`kinds`, `bin`, `run`). Ghidra roda headless com `bin/ghidra/ExportarC.java` e guarda o resultado em `stdpath("cache")/reverso/` | `descompilar.lua` + `bin/ghidra/` |
| Editor hex (`xxd`, buffer `acwrite`: o `:w` passa por `Hex.write`, que pergunta e faz o `.bak`) e patchelf | `editor_hex.lua` |
| Programa rodando (Linux): lista de processos, `ptrace_scope` (`P.blocked`, `P.guard`), gdb/strace/ltrace no terminal, `/proc`, cópia de memória | `programa_em_execucao.lua` |

Regras desta pasta:
- **Nada de "Parado" executa o arquivo analisado** (por isso `readelf -d` e não `ldd`). O que executa passa por `P.confirm_exec`.
- **Nome que vem de dentro do binário nunca entra num comando**: ao radare2 e ao objdump vai o endereço em hexadecimal.
- Os leitores de saída (`readelf`, `nm`, `afl`, `ps`, `/proc/maps`) são funções puras, testadas com texto gravado.
- Não use `Alvo.path` de fora (é `nil` no começo e o teste de referências acusa): `Alvo.get(cb)` e `Alvo.set(caminho)`.

## Atalhos → onde estão definidos

| Atalhos | Arquivo |
|---|---|
| `<leader>r*` (executar projeto), GoogleTest, clangd | `lua/plugins/codigo.lua` |
| `<leader>m*` | `lua/plugins/cmake.lua` |
| `<leader>B` (engenharia reversa; as ações são letras do painel) | `lua/plugins/reverso.lua` |
| `<leader>E*` (placas: ESP32, Arduino…). `<leader>E` sozinho é só o grupo: o Explorer (cwd) do LazyVim foi desligado em `lua/plugins/editor.lua` (continua em `<leader>fE`) | `lua/plugins/placas.lua` |
| `<leader>j*` (Java/Spring) | `lua/plugins/java.lua` |
| `<leader>k*` (servidores) | `lua/plugins/servidores.lua` |
| `<leader>kk/ka/kd/kc/kD/kK` (Kubernetes/Docker) | `lua/plugins/kubernetes.lua` |
| `<leader>T*`, `<leader>U*` | `lua/plugins/projetos.lua` |
| `<leader>W*`, `<leader>R*` | `lua/plugins/web.lua` |
| `<leader>D*` (banco de dados; desliga o dadbod do extra `lang.sql`) | `lua/plugins/banco_de_dados.lua` |

## Convenções (para o código novo seguir)

1. **Require explícito do arquivo dono.** Escreva `require("custom.servidores.tuneis_ssh").tunnel_start(...)`. Não existe módulo que "junta tudo". Quando dois arquivos precisam um do outro, o `require` fica **dentro da função**, para evitar ciclo.
2. **Nomes dos módulos** no começo do arquivo, em maiúscula: `Dados`, `Ssh`, `Tuneis`, `Registro`, `Exec`, `O` (sistema), `ui`.
3. **Perguntas à pessoa** passam por `base/avisos_e_perguntas.lua`:
   - `ui.input_port` para portas;
   - `ui.input_valid(prompt, padrão, check, cb, {completion=})` para o resto.

   O valor errado **não encerra o fluxo**: aparece um aviso com o motivo, e a caixa pergunta de novo com o que foi digitado e `✗ motivo` no título. `Esc` sempre cancela sem salvar nada pela metade.
4. **Script que muda um servidor ou este PC** vai por `Exec.confirm_run`: prévia editável, depois terminal. Nada roda sem a pessoa ver antes.
5. **Telas de lista** usam `base/janela_de_lista.lua`, que corta linhas longas com "…" e mantém a mesma margem dos dois lados. A tela só diz o significado da linha (`Title`, `Comment`, `Diagnostic*`, `PainelAcoes`); régua, cor do sinal, teclas do rodapé e o pulo entre seções (`]`, `[`) saem de lá. Opcionais: `partes` (cor por trecho), `direita` (texto no fim da régua), `hint` (dica na linha do cursor) e `accent` (cor do título).
6. **Nada é sobrescrito sem perguntar**: templates, compactar, descompactar, apps com o mesmo nome no mesmo servidor.
7. **Mensagens de erro dizem o que fazer** (`:DevCheck`, qual menu, qual tecla), não só o erro técnico.
8. **`has("ferramenta")` só depois do `extend_path()`**: `config/lazy.lua` chama o `extend_path()` no topo, antes de decidir quais extras importar; quem procurar um programa antes disso não enxerga `~/.local/bin`, Homebrew, `nvim-tools`.

## Testes

```bash
nvim --headless -u NONE -l tests/run.lua              # tudo (também roda no CI: Linux, macOS, Windows; stable e nightly)
nvim --headless -u NONE -l tests/run.lua servidores   # só uma área
bash tests/vps.sh                                     # remoto de verdade: container com sshd + Docker
bash tests/vps.sh preparar                            # VPS zerada com systemd: "Preparar servidor" + SSH deste PC
bash tests/vps.sh escola                              # este PC numa rede de escola (só 80/443 saem)
bash tests/graficos.sh                                # templates raylib/OpenGL/Vulkan: compila e roda (container)
bash tests/placas.sh                                  # DevCheck das placas em apt/dnf/pacman/zypper (containers) + PlatformIO de verdade
bash tests/placas-real.sh uno                         # <leader>E com o pio de verdade neste PC: Uno completo (completo = + ESP32)
bash tests/servidores-prontos.sh [template[:banco]]   # templates/servidor/: compose up + /health + banco, uma vez por banco do template
bash tests/vps.sh bancos [banco]                      # stack: publica o python-api com cada banco no servidor de teste
bash tests/dockerfiles.sh                             # templates/docker/Dockerfile.*: build + healthy + sem root
bash tests/linguagens.sh                              # templates ia/ dados/ simulacao/ julia/ r/ asm/ rust/ zig/: roda programa e testes (container)
bash tests/vps.sh parar                               # apaga os containers
NVIM_TESTE_INTERNET=1 nvim --headless -u NONE -l tests/run.lua compartilhar   # link real da Cloudflare
```

O que ainda falta testar (e o que é preciso para isso) está em `TESTES_PENDENTES.txt`.

- `tests/<área>.lua`: um arquivo por área, na mesma divisão de `lua/custom/`.
- `tests/helpers.lua`: `H.user({respostas}, fn)` simula a pessoa respondendo às perguntas (`H.ESC` = apertou Esc) e devolve os avisos mostrados. `H.with_data` usa um `servers.json` temporário.
- `tests/base.lua` confere que **toda referência a `lua/custom`** existe: `require`, `require(...).f`, `call("custom.x", "f")` e `X.f`. Isso pega nome antigo esquecido ao mover ou dividir arquivos.
- `tests/mapa.lua` confere se `docs/mapa/` está em dia e se todo módulo começa com um comentário dizendo o que faz.
- `tests/remoto.lua` só roda via `tests/vps.sh`: SSH, túneis e um **deploy de ponta a ponta** (site estático por IP:porta).
- `tests/preparar.lua` só roda via `tests/vps.sh preparar`: os 5 passos do `<leader>kb` pelo menu, e os scripts de ligar/desligar o SSH deste PC.
- `tests/escola.lua` só roda via `tests/vps.sh escola`: o que funciona numa rede que só deixa sair 80/443, e se as mensagens dizem que o bloqueio é da rede.
- `tests/placas.lua` (não entra no `run.lua`) **instala de verdade** o que o DevCheck manda para as placas e confere; `tests/placas-real.sh` usa o `pio` real (cria, compila, biblioteca, importar, renomear; nunca grava em placa). Os dois rodam em containers (`tests/placas.sh`) e nos três sistemas pelo workflow `placas` (`.github/workflows/placas.yml`: só à mão ou quando esses testes mudam, porque baixa ~1 GB de compiladores).
- `tests/mason.lua` (não entra no `run.lua`; workflow `mason`) é a **máquina nova**: comanda por RPC um segundo Neovim com tela (`nvim_ui_attach`) e o Mason vazio, e confere instalação, servidor, formatador e linter de cada linguagem. Linguagem nova na tabela: um exemplo em `samples`.
- `tests/celular.lua` só roda com `NVIM_TESTE_CELULAR=...` (veja o começo do arquivo): pasta na rede local, receber chave e link da internet **vistos do celular**, dentro de um container isolado no Termux (`tests/termux-container.sh`).
- `tests/reverso.lua` compila um C pequeno e analisa de verdade (Linux; no macOS só strings e hex; no Windows só os leitores). Motores de descompilação não são instalados pelo teste: ele confere qual motor serve a qual tipo e as mensagens.
- Os testes nunca leem nem gravam o estado real (`seguranca.json`, `servers.json`): usam arquivos na pasta temporária.

## Bancos de dados: um lugar para cada coisa

Acrescentar um banco novo mexe em três pontos, nesta ordem:

1. **`templates/servidor/_bancos/<id>.frag`**: o banco no `compose.yaml` dos templates. Partes: `servico` (serviço `db`, com healthcheck que só passa quando a app consegue entrar), `env` e `env_spring` (variáveis da app), `dotenv` (senha) e `cliente` (comando para abrir o banco).
2. **`lua/custom/servidores/publicar/bancos_do_servidor.lua`** (`M.lista`): o mesmo banco na stack do servidor. As variáveis de `env` do passo 1 e as que a stack entrega têm de ter os mesmos nomes e formatos: é isso que deixa um template rodar igual no PC e no servidor.
3. **Cada template** que oferece o banco: uma opção no `# @escolha banco`, o driver e o arquivo de acesso ao banco dentro de um `#@se banco=<id>`.

Regras que valem para todos:
- Todo o acesso ao banco de um template fica num arquivo só (`app/db.py`, `banco.go`, `src/banco.ts`, `src/banco.rs`, `lib/db.ts`); as rotas não mudam com o banco.
- A app tenta abrir o banco por até 2 minutos ao subir: na stack do servidor não há `depends_on` com healthcheck.
- Na stack, app com `bancos` no deploy (`servers.json`) usa um banco próprio com o nome dela; deploy sem esse campo é anterior e continua no banco compartilhado `app`.
- Testes: `tests/servidores_prontos.lua` (cada template × cada banco), `tests/bancos.lua` (stack de ponta a ponta), a seção "Stack: outros bancos" de `tests/publicar.lua` e a seção "Banco de dados (<leader>D)" de `tests/codigo.lua` (conexões, telas e clientes do editor).
- Banco novo que o editor deve abrir: o `<leader>D` (`lua/custom/codigo/banco_de_dados.lua`) precisa reconhecer a imagem (`IMAGES`), o esquema da URL (`SCHEMES`) e as variáveis do `environment:` (`M.from_compose`).
