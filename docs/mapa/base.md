# Mapa: base

<!-- Gerado por scripts/mapa.lua. Não edite: mude o código e gere de novo. -->

[Índice](00-indice.md)

## `lua/custom/base/abertura_rapida.lua`

ABERTURA RÁPIDA: mostra o arquivo primeiro e liga o resto em seguida.

- **Quem usa:** `lua/plugins/abertura.lua`
- **Depende de:** `lua/custom/codigo/ferramentas_de_linguagem.lua`
- **Testes que citam:** `tests/interface.lua`
- **Funções públicas:**
  - `defer_heavy_colors()`: Na primeira vez que uma linguagem pesada aparece, o texto é mostrado com a cor
  - `setup()`
  - `reuse_mason_list()`: Guarda a lista de pacotes já lida enquanto o arquivo do catálogo não mudar.

## `lua/custom/base/acao_segura.lua`

BASE · AÇÃO SEGURA: envolve um comando que mexe na rede para que, no pior caso, ele não valha. A volta é agendada ANTES (fora do Neovim: sobrevive a fechar ou travar), depois a internet é conferida e, se caiu, tudo é desfeito.

- **Quem usa:** `lua/custom/rede/conexao_atual.lua`, `lua/custom/rede/hotspot.lua`, `lua/custom/rede/vpn.lua`, `lua/custom/servidores/este_pc/chaves_ssh.lua`, `lua/custom/servidores/este_pc/receber_chave.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/sistema_operacional.lua`
- **Testes que citam:** `tests/base.lua`, `tests/rede.lua`
- **Funções públicas:**
  - `script(a)`: `sudo`: a volta precisa de administrador (vira temporizador do sistema, pedido junto com o comando)
  - `gravar(path, text)`: Grava só para você ler (600). O arquivo antigo só sai quando o novo está inteiro no disco:
  - `terminou(titulo, apos)`: aviso do fim, separando "não rodou" e "foi desfeito" de um erro comum

## `lua/custom/base/ajustes_salvos.lua`

BASE · AJUSTES SALVOS: escolhas por projeto guardadas num arquivo JSON do stdpath("state") (projetos.json, cmake.json). Um erro no arquivo, um disco desmontado ou outro Neovim aberto não podem apagar o que estava salvo:

- **Quem usa:** `lua/custom/codigo/cmake.lua`, `lua/custom/codigo/executar_projeto.lua`, `lua/custom/reverso/editor_hex.lua`, `lua/custom/servidores/servicos.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`
- **Testes que citam:** nenhum pelo nome
- **Funções públicas:**
  - `abrir(path, opts)`

## `lua/custom/base/arquivos_repetidos.lua`

REPETIDOS: junta arquivos idênticos de pastas que trazem o mesmo conteúdo (hardlink: o arquivo continua em cada pasta, mas ocupa o disco uma vez só).

- **Quem usa:** `lua/plugins/web.lua`
- **Depende de:** nenhum módulo da config
- **Testes que citam:** `tests/base.lua`
- **Funções públicas:**
  - `same_content(a, b)`: conteúdo igual? (lê aos pedaços: arquivo grande não vai inteiro para a memória)
  - `link_same(ref, other)`: Troca cada arquivo de `other` que é igual ao de mesmo caminho em `ref` por um
  - `run(dirs)`: junta as pastas `dirs[2..]` com a `dirs[1]` (as que não existem são ignoradas)
  - `mason(name)`: Chamado quando o Mason instala/atualiza `name`: se ele faz parte de um grupo,

## `lua/custom/base/avisos_e_perguntas.lua`

UI: peças de tela usadas por vários módulos (avisos, perguntas, janela flutuante). Sem plugins: com o snacks.nvim, vim.ui.input/select já ficam iguais aos outros menus.

- **Quem usa:** `lua/custom/arsenal/init.lua`, `lua/custom/base/acao_segura.lua`, `lua/custom/base/ajustes_salvos.lua`, `lua/custom/codigo/aprender.lua`, `lua/custom/codigo/banco_de_dados.lua`, `lua/custom/codigo/cmake.lua`, `lua/custom/codigo/docker.lua`, `lua/custom/codigo/executar_projeto.lua`, `lua/custom/codigo/ferramentas_de_linguagem.lua`, `lua/custom/codigo/pedidos_ao_claude.lua`, `lua/custom/codigo/placas.lua`, `lua/custom/interface/links_markdown.lua`, `lua/custom/manutencao/espaco_em_disco.lua`, `lua/custom/projetos/executar_e_compactar.lua`, `lua/custom/projetos/snippets.lua`, `lua/custom/projetos/templates.lua`, `lua/custom/rede/chisel.lua`, `lua/custom/rede/conexao_atual.lua`, `lua/custom/rede/hotspot.lua`, `lua/custom/rede/proxy.lua`, `lua/custom/rede/publicar_de_qualquer_rede.lua`, `lua/custom/rede/tor.lua`, `lua/custom/rede/vpn.lua`, `lua/custom/reverso/analise_estatica.lua`, `lua/custom/reverso/arquivo_analisado.lua`, `lua/custom/reverso/descompilar.lua`, `lua/custom/reverso/editor_hex.lua`, `lua/custom/reverso/laboratorio_linux.lua`, `lua/custom/reverso/programa_em_execucao.lua`, `lua/custom/servidores/compartilhar/init.lua`, `lua/custom/servidores/dados_salvos.lua`, `lua/custom/servidores/este_pc/acesso_remoto.lua`, `lua/custom/servidores/este_pc/chaves_ssh.lua`, `lua/custom/servidores/este_pc/init.lua`, `lua/custom/servidores/este_pc/receber_chave.lua`, `lua/custom/servidores/executar_com_previa.lua`, `lua/custom/servidores/gerenciar_servidores.lua`, `lua/custom/servidores/monitor.lua`, `lua/custom/servidores/painel_geral.lua`, `lua/custom/servidores/portas_e_rede_local.lua`, `lua/custom/servidores/publicar/containers_do_servidor.lua`, `lua/custom/servidores/publicar/init.lua`, `lua/custom/servidores/publicar/oracle_cloud.lua`, `lua/custom/servidores/publicar/preparar_servidor.lua`, `lua/custom/servidores/seguranca/acessos_abertos.lua`, `lua/custom/servidores/seguranca/init.lua`, `lua/custom/servidores/seguranca/verificacao_automatica.lua`, `lua/custom/servidores/servicos.lua`, `lua/custom/servidores/ssh.lua`, `lua/custom/servidores/tuneis_ssh.lua`
- **Depende de:** nenhum módulo da config
- **Testes que citam:** `tests/este_pc.lua`, `tests/publicar.lua`
- **Funções públicas:**
  - `notifier(title, extra)`: função notify(msg, nível) com o título da área
  - `input(prompt, default, cb, completion)`: pede um texto; cb(texto sem espaços nas pontas). Esc não chama cb.
  - `valid_port(text, min)`: número de porta válido (min..65535) ou nil
  - `input_port(prompt, default, cb, opts)`: pede uma porta; se vier errada ("abc", 70000, vazio), explica e pergunta de
  - `input_valid(prompt, default, check, cb, opts, _retry)`: pede um texto que precisa passar em `check(texto) → ok, motivo`; se não
  - `select(items, prompt, format, cb)`: escolhe um item; cb(item). Esc não chama cb.
  - `ask_yes(prompt, cb, default_no)`: pergunta sim/não; cb() só no "Sim". default_no: "Não" vem primeiro (Enter = não)
  - `marcar(items, prompt, opts, cb)`: lista de marcar: cada item troca de estado ao ser escolhido, até "▶ Continuar"
  - `float(title, lines, ft, footer)`: janela flutuante centralizada (q/Esc fecham) → buf, close

## `lua/custom/base/inicializacao.lua`

Setup antecipado (chamado de lua/config/options.lua, antes dos plugins).

- **Quem usa:** `lua/config/options.lua`
- **Depende de:** `lua/custom/arsenal/init.lua`, `lua/custom/base/sistema_operacional.lua`, `lua/custom/codigo/aprender.lua`, `lua/custom/codigo/ferramentas_de_linguagem.lua`, `lua/custom/codigo/painel_do_projeto.lua`, `lua/custom/codigo/placas.lua`, `lua/custom/interface/contador_de_busca.lua`, `lua/custom/interface/guias.lua`, `lua/custom/interface/links_markdown.lua`, `lua/custom/interface/tabelas_markdown.lua`, `lua/custom/manutencao/devcheck.lua`, `lua/custom/manutencao/espaco_em_disco.lua`, `lua/custom/projetos/snippets.lua`, `lua/custom/projetos/templates.lua`, `lua/custom/rede/init.lua`, `lua/custom/reverso/init.lua`, `lua/custom/servidores/init.lua`, `lua/custom/servidores/seguranca/verificacao_automatica.lua`, `lua/custom/web/live_server.lua`, `lua/custom/web/requisicoes_http.lua`
- **Testes que citam:** nenhum pelo nome

## `lua/custom/base/janela_de_lista.lua`

LISTA: janela flutuante genérica com itens, teclas e atualização. Usada pelas telas de servidores, painel, segurança e chaves.

- **Quem usa:** `lua/custom/arsenal/init.lua`, `lua/custom/codigo/ferramentas_de_linguagem.lua`, `lua/custom/codigo/painel_do_projeto.lua`, `lua/custom/manutencao/espaco_em_disco.lua`, `lua/custom/rede/chisel.lua`, `lua/custom/rede/conexao_atual.lua`, `lua/custom/rede/hotspot.lua`, `lua/custom/rede/proxy.lua`, `lua/custom/rede/tor.lua`, `lua/custom/rede/vpn.lua`, `lua/custom/reverso/init.lua`, `lua/custom/servidores/este_pc/chaves_ssh.lua`, `lua/custom/servidores/gerenciar_servidores.lua`, `lua/custom/servidores/monitor.lua`, `lua/custom/servidores/painel_geral.lua`, `lua/custom/servidores/portas_e_rede_local.lua`, `lua/custom/servidores/seguranca/init.lua`, `lua/custom/servidores/servicos.lua`, `lua/custom/servidores/tuneis_ssh.lua`
- **Depende de:** nenhum módulo da config
- **Testes que citam:** `tests/interface.lua`
- **Funções públicas:**
  - `view(opts)`

## `lua/custom/base/nucleos_cpu.lua`

Núcleos de CPU para tarefas pesadas (indexação do clangd, build do CMake). Usa todos quando há 1-2 núcleos (o clangd já indexa em prioridade baixa); acima disso deixa 1 livre para o editor continuar responsivo.

- **Quem usa:** `lua/custom/codigo/cmake.lua`, `lua/plugins/codigo.lua`
- **Depende de:** nenhum módulo da config
- **Testes que citam:** nenhum pelo nome
- **Funções públicas:**
  - `total()`
  - `jobs()`
  - `describe()`

## `lua/custom/base/sistema_operacional.lua`

OS: tudo o que muda entre Linux, macOS e Windows fica aqui. Os outros módulos (servidores/, executar_projeto, cmake, executar_e_compactar, devcheck) só chamam estas funções.

- **Quem usa:** `lua/config/lazy.lua`, `lua/custom/arsenal/init.lua`, `lua/custom/arsenal/instalacao.lua`, `lua/custom/base/acao_segura.lua`, `lua/custom/base/inicializacao.lua`, `lua/custom/codigo/aprender.lua`, `lua/custom/codigo/cmake.lua`, `lua/custom/codigo/executar_projeto.lua`, `lua/custom/codigo/ferramentas_de_linguagem.lua`, `lua/custom/codigo/placas.lua`, `lua/custom/interface/tela_inicial.lua`, `lua/custom/manutencao/espaco_em_disco.lua`, `lua/custom/projetos/executar_e_compactar.lua`, `lua/custom/projetos/templates.lua`, `lua/custom/rede/chisel.lua`, `lua/custom/rede/conexao_atual.lua`, `lua/custom/rede/hotspot.lua`, `lua/custom/rede/proxy.lua`, `lua/custom/rede/tor.lua`, `lua/custom/rede/vpn.lua`, `lua/custom/reverso/analise_estatica.lua`, `lua/custom/reverso/descompilar.lua`, `lua/custom/reverso/laboratorio_linux.lua`, `lua/custom/reverso/programa_em_execucao.lua`, `lua/custom/servidores/compartilhar/init.lua`, `lua/custom/servidores/compartilhar/link_cloudflare.lua`, `lua/custom/servidores/compartilhar/servidor_pasta.lua`, `lua/custom/servidores/este_pc/acesso_onion.lua`, `lua/custom/servidores/este_pc/acesso_remoto.lua`, `lua/custom/servidores/este_pc/chaves_ssh.lua`, `lua/custom/servidores/este_pc/init.lua`, `lua/custom/servidores/este_pc/ponte_tls.lua`, `lua/custom/servidores/este_pc/receber_chave.lua`, `lua/custom/servidores/este_pc/servidor_ssh.lua`, `lua/custom/servidores/executar_com_previa.lua`, `lua/custom/servidores/gerenciar_servidores.lua`, `lua/custom/servidores/monitor.lua`, `lua/custom/servidores/painel_geral.lua`, `lua/custom/servidores/portas_e_rede_local.lua`, `lua/custom/servidores/publicar/init.lua`, `lua/custom/servidores/publicar/oracle_cloud.lua`, `lua/custom/servidores/publicar/preparar_servidor.lua`, `lua/custom/servidores/seguranca/acessos_abertos.lua`, `lua/custom/servidores/seguranca/init.lua`, `lua/custom/servidores/seguranca/porta_temporaria.lua`, `lua/custom/servidores/seguranca/procurar_portas_abertas.lua`, `lua/custom/servidores/servicos.lua`, `lua/custom/servidores/ssh.lua`, `lua/custom/web/live_server.lua`
- **Depende de:** nenhum módulo da config
- **Testes que citam:** `tests/arsenal.lua`, `tests/compartilhar.lua`, `tests/devcheck.lua`, `tests/helpers.lua`, `tests/macos.lua`
- **Funções públicas:**
  - `exe(name)`: nome do executável (".exe" no Windows)
  - `has(bin)`
  - `extra_bin_dirs()`: Pastas onde os instaladores (DevCheck, rustup, juliaup, winget, Git) põem
  - `extend_path()`: Acrescenta ao FIM do PATH do Neovim (e de tudo que ele abre) as pastas acima
  - `python()`: Python 3 do sistema (python3 · python · py)
  - `shell(cmd)`: comando (lista) que roda uma linha de shell local
  - `shell_and_stay(cmd)`: roda `cmd` e deixa um shell interativo aberto no mesmo terminal
  - `apt_preload(cb)`: Lê a lista do apt em segundo plano (~0,2 s) e chama cb() quando chegar.
  - `apt_wait()`: Espera a leitura começada por apt_preload, se houver (antes de instalar).
  - `apt_has(package)`: O apt desta distribuição tem o pacote? (Debian/Ubuntu e derivados).
  - `quote(arg)`: aspas para o shell local (sh: '...' · cmd: "...")
  - `join_lines(parts)`: junta partes de um comando longo com continuação de linha do shell local
  - `one_line(text)`: desfaz as continuações (cmd /c só lê uma linha)
  - `run(cmd, cb)`: executa uma linha de shell local em segundo plano → cb(ok, stdout, stderr)
  - `script_cmd(script, admin)`: Scripts locais (terminal): sh/bash no Unix, PowerShell no Windows
  - `random_hex(n)`: Aleatório e rede
  - `interfaces(vpn)`: interfaces IPv4 ativas: { {name, ip, netmask}, ... } (sem loopback, virtuais e VPN)
  - `lan_ip()`: IP deste PC na rede local, o nome da interface e se ela é de VPN (só quando não
  - `lan_range(ip)`: faixa da rede de `ip` para o firewall: "192.168.0.0/22". A faixa de verdade só vale
  - `default_route_cmd()`: comando (lista) que mostra a rota padrão: por onde a internet sai
  - `dns_cmd()`: comando (lista) que mostra os servidores DNS em uso
  - `exposure(addr)`: Portas abertas: {proto, port, addrs, exp, proc, pid}
  - `hex(text)`: hexadecimal → número, dígito a dígito: tonumber(x, 16) usa o `long` do C, que no
  - `parse_ss(text)`: Linux: `ss -tulpnH`
  - `parse_lsof(text)`: macOS: `lsof -nP +c 0 -iTCP -sTCP:LISTEN`
  - `parse_netstat(text, tasklist)`: Windows: `netstat -ano -p TCP` (+ IPv6) com nomes do `tasklist /FO CSV /NH`.
  - `listening_ports(cb)`: portas escutando neste PC → cb(lista, erro). Com erro a lista vem vazia, mas quer
  - `parse_etime(s)`: Idade dos processos (segundos desde que começaram)
  - `process_ages(pids, cb)`
  - `process_names(pids, cb)`: nome do programa de cada PID (só os que existem) → cb({ [pid] = "cloudflared" })
  - `terminate(pid, expected)`: pede para um processo terminar → ok, motivo (uv.kill devolve o erro, não o lança)
  - `firewall_allow_lan(port)`: Firewall deste PC
