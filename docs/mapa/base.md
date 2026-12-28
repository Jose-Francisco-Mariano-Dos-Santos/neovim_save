# Mapa: base

<!-- Gerado por scripts/mapa.lua. Não edite: mude o código e gere de novo. -->

[Índice](00-indice.md)

## `lua/custom/base/cores.lua`

Núcleos de CPU para tarefas pesadas (indexação do clangd, build do CMake). Usa todos quando há 1-2 núcleos (o clangd já indexa em prioridade baixa); acima disso deixa 1 livre para o editor continuar responsivo.

- **Quem usa:** `lua/custom/codigo/cmake.lua`, `lua/plugins/codigo.lua`
- **Depende de:** nenhum módulo da config
- **Testes que citam:** nenhum pelo nome
- **Funções públicas:**
  - `total()`
  - `jobs()`
  - `describe()`

## `lua/custom/base/lista.lua`

LISTA: janela flutuante genérica com itens, teclas e atualização. Usada pelas telas de servidores, painel, segurança e chaves.

- **Quem usa:** `lua/custom/codigo/painel.lua`, `lua/custom/manutencao/espaco.lua`, `lua/custom/rede/chisel.lua`, `lua/custom/rede/hotspot.lua`, `lua/custom/rede/proxy.lua`, `lua/custom/rede/saida.lua`, `lua/custom/rede/tor.lua`, `lua/custom/rede/vpn.lua`, `lua/custom/reverso/init.lua`, `lua/custom/servidores/este_pc/chaves.lua`, `lua/custom/servidores/monitor.lua`, `lua/custom/servidores/painel.lua`, `lua/custom/servidores/rede.lua`, `lua/custom/servidores/remotos.lua`, `lua/custom/servidores/seguranca/init.lua`, `lua/custom/servidores/servicos.lua`, `lua/custom/servidores/tuneis.lua`
- **Depende de:** nenhum módulo da config
- **Testes que citam:** nenhum pelo nome
- **Funções públicas:**
  - `view(opts)`

## `lua/custom/base/os.lua`

OS: tudo o que muda entre Linux, macOS e Windows fica aqui. Os outros módulos (servers, painel, segurança, compartilhar, deploy, runner, cmake, uteis, devcheck) só chamam estas funções.

- **Quem usa:** `lua/config/lazy.lua`, `lua/custom/base/setup.lua`, `lua/custom/codigo/aprender.lua`, `lua/custom/codigo/cmake.lua`, `lua/custom/codigo/esp.lua`, `lua/custom/codigo/runner.lua`, `lua/custom/interface/dashboard.lua`, `lua/custom/manutencao/espaco.lua`, `lua/custom/projetos/templates.lua`, `lua/custom/projetos/uteis.lua`, `lua/custom/rede/chisel.lua`, `lua/custom/rede/hotspot.lua`, `lua/custom/rede/proxy.lua`, `lua/custom/rede/saida.lua`, `lua/custom/rede/tor.lua`, `lua/custom/rede/vpn.lua`, `lua/custom/reverso/descompilar.lua`, `lua/custom/reverso/estatico.lua`, `lua/custom/reverso/lab.lua`, `lua/custom/reverso/processo.lua`, `lua/custom/servidores/compartilhar/cloudflare.lua`, `lua/custom/servidores/compartilhar/init.lua`, `lua/custom/servidores/compartilhar/servidor_pasta.lua`, `lua/custom/servidores/este_pc/acesso_onion.lua`, `lua/custom/servidores/este_pc/acesso_remoto.lua`, `lua/custom/servidores/este_pc/chaves.lua`, `lua/custom/servidores/este_pc/init.lua`, `lua/custom/servidores/este_pc/ponte_tls.lua`, `lua/custom/servidores/este_pc/receber_chave.lua`, `lua/custom/servidores/este_pc/sistema.lua`, `lua/custom/servidores/executar.lua`, `lua/custom/servidores/painel.lua`, `lua/custom/servidores/publicar/init.lua`, `lua/custom/servidores/publicar/oracle.lua`, `lua/custom/servidores/rede.lua`, `lua/custom/servidores/remotos.lua`, `lua/custom/servidores/seguranca/porta_temporaria.lua`, `lua/custom/servidores/seguranca/varredura.lua`, `lua/custom/servidores/servicos.lua`, `lua/custom/servidores/ssh.lua`, `lua/custom/web/liveserver.lua`
- **Depende de:** nenhum módulo da config
- **Testes que citam:** `tests/compartilhar.lua`, `tests/devcheck.lua`, `tests/helpers.lua`
- **Funções públicas:**
  - `exe(name)`: nome do executável (".exe" no Windows)
  - `has(bin)`
  - `extra_bin_dirs()`: Pastas onde os instaladores (DevCheck, rustup, juliaup, winget, Git) põem
  - `extend_path()`: Acrescenta ao FIM do PATH do Neovim (e de tudo que ele abre) as pastas acima
  - `python()`: Python 3 do sistema (python3 · python · py)
  - `shell(cmd)`: comando (lista) que roda uma linha de shell local
  - `quote(arg)`: aspas para o shell local (sh: '...' · cmd: "...")
  - `join_lines(parts)`: junta partes de um comando longo com continuação de linha do shell local
  - `one_line(text)`: desfaz as continuações (cmd /c só lê uma linha)
  - `run(cmd, cb)`: executa uma linha de shell local em segundo plano → cb(ok, stdout, stderr)
  - `script_cmd(script, admin)`: Scripts locais (terminal): sh/bash no Unix, PowerShell no Windows
  - `random_hex(n)`: Aleatório e rede
  - `interfaces()`: interfaces IPv4 ativas: { {name, ip}, ... } (sem loopback e virtuais)
  - `lan_ip()`: IP deste PC na rede local (e o nome da interface)
  - `default_route_cmd()`: comando (lista) que mostra a rota padrão: por onde a internet sai
  - `dns_cmd()`: comando (lista) que mostra os servidores DNS em uso
  - `exposure(addr)`: Portas abertas: {proto, port, addrs, exp, proc, pid}
  - `hex(text)`: hexadecimal → número, dígito a dígito: tonumber(x, 16) usa o `long` do C, que no
  - `parse_ss(text)`: Linux: `ss -tulpnH`
  - `parse_lsof(text)`: macOS: `lsof -nP +c 0 -iTCP -sTCP:LISTEN`
  - `parse_netstat(text, tasklist)`: Windows: `netstat -ano -p TCP` (+ IPv6) com nomes do `tasklist /FO CSV /NH`.
  - `listening_ports(cb)`: portas escutando neste PC → cb(lista, erro?)
  - `parse_etime(s)`: Idade dos processos (segundos desde que começaram)
  - `process_ages(pids, cb)`
  - `firewall_allow_lan(port)`: Firewall deste PC

## `lua/custom/base/repetidos.lua`

REPETIDOS: junta arquivos idênticos de pastas que trazem o mesmo conteúdo (hardlink: o arquivo continua em cada pasta, mas ocupa o disco uma vez só).

- **Quem usa:** `lua/plugins/web.lua`
- **Depende de:** nenhum módulo da config
- **Testes que citam:** `tests/base.lua`
- **Funções públicas:**
  - `same_content(a, b)`: conteúdo igual? (lê aos pedaços: arquivo grande não vai inteiro para a memória)
  - `link_same(ref, other)`: Troca cada arquivo de `other` que é igual ao de mesmo caminho em `ref` por um
  - `run(dirs)`: junta as pastas `dirs[2..]` com a `dirs[1]` (as que não existem são ignoradas)
  - `mason(name)`: Chamado quando o Mason instala/atualiza `name`: se ele faz parte de um grupo,

## `lua/custom/base/setup.lua`

Setup antecipado (chamado de lua/config/options.lua, antes dos plugins).

- **Quem usa:** `lua/config/options.lua`
- **Depende de:** `lua/custom/base/os.lua`, `lua/custom/codigo/aprender.lua`, `lua/custom/codigo/esp.lua`, `lua/custom/codigo/painel.lua`, `lua/custom/interface/guias.lua`, `lua/custom/interface/links.lua`, `lua/custom/interface/searchcount.lua`, `lua/custom/interface/tabelas.lua`, `lua/custom/manutencao/devcheck.lua`, `lua/custom/manutencao/espaco.lua`, `lua/custom/projetos/snippets.lua`, `lua/custom/projetos/templates.lua`, `lua/custom/rede/init.lua`, `lua/custom/reverso/init.lua`, `lua/custom/servidores/init.lua`, `lua/custom/servidores/seguranca/vigia.lua`, `lua/custom/web/liveserver.lua`, `lua/custom/web/requests.lua`
- **Testes que citam:** nenhum pelo nome

## `lua/custom/base/ui.lua`

UI: peças de tela usadas por vários módulos (avisos, perguntas, janela flutuante). Sem plugins: com o snacks.nvim, vim.ui.input/select já ficam iguais aos outros menus.

- **Quem usa:** `lua/custom/codigo/aprender.lua`, `lua/custom/codigo/banco.lua`, `lua/custom/codigo/cmake.lua`, `lua/custom/codigo/docker.lua`, `lua/custom/codigo/esp.lua`, `lua/custom/interface/links.lua`, `lua/custom/manutencao/espaco.lua`, `lua/custom/projetos/snippets.lua`, `lua/custom/projetos/uteis.lua`, `lua/custom/rede/chisel.lua`, `lua/custom/rede/hotspot.lua`, `lua/custom/rede/proxy.lua`, `lua/custom/rede/publicar_livre.lua`, `lua/custom/rede/saida.lua`, `lua/custom/rede/tor.lua`, `lua/custom/rede/vpn.lua`, `lua/custom/reverso/alvo.lua`, `lua/custom/reverso/descompilar.lua`, `lua/custom/reverso/estatico.lua`, `lua/custom/reverso/hex.lua`, `lua/custom/reverso/lab.lua`, `lua/custom/reverso/processo.lua`, `lua/custom/servidores/compartilhar/init.lua`, `lua/custom/servidores/dados.lua`, `lua/custom/servidores/este_pc/acesso_remoto.lua`, `lua/custom/servidores/este_pc/chaves.lua`, `lua/custom/servidores/este_pc/init.lua`, `lua/custom/servidores/este_pc/receber_chave.lua`, `lua/custom/servidores/executar.lua`, `lua/custom/servidores/monitor.lua`, `lua/custom/servidores/painel.lua`, `lua/custom/servidores/publicar/init.lua`, `lua/custom/servidores/publicar/oracle.lua`, `lua/custom/servidores/publicar/preparar.lua`, `lua/custom/servidores/publicar/stack.lua`, `lua/custom/servidores/rede.lua`, `lua/custom/servidores/remotos.lua`, `lua/custom/servidores/seguranca/init.lua`, `lua/custom/servidores/seguranca/registro.lua`, `lua/custom/servidores/seguranca/vigia.lua`, `lua/custom/servidores/servicos.lua`, `lua/custom/servidores/ssh.lua`, `lua/custom/servidores/tuneis.lua`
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
  - `float(title, lines, ft, footer)`: janela flutuante centralizada (q/Esc fecham) → buf, close
