# Mapa: servidores

<!-- Gerado por scripts/mapa.lua. Não edite: mude o código e gere de novo. -->

[Índice](00-indice.md)

## `lua/custom/servidores/compartilhar/init.lua`

COMPARTILHAR (\<leader>kie): mostrar uma PASTA ou uma APP deste PC para outras pessoas, na rede local (http://\<IP>:\<porta>/\<código>/) ou na internet (link temporário da Cloudflare), sempre com prazo. Tudo entra na tela de Segurança (\<leader>kz).

- **Quem usa:** `lua/custom/rede/init.lua`, `lua/custom/rede/publicar_de_qualquer_rede.lua`, `lua/custom/servidores/init.lua`, `lua/custom/servidores/painel_geral.lua`, `lua/custom/servidores/seguranca/init.lua`, `lua/custom/web/live_server.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/sistema_operacional.lua`, `lua/custom/rede/chisel.lua`, `lua/custom/servidores/compartilhar/link_cloudflare.lua`, `lua/custom/servidores/compartilhar/link_pinggy.lua`, `lua/custom/servidores/compartilhar/servidor_pasta.lua`, `lua/custom/servidores/executar_com_previa.lua`, `lua/custom/servidores/monitor.lua`, `lua/custom/servidores/seguranca/acessos_abertos.lua`, `lua/custom/servidores/seguranca/init.lua`, `lua/custom/servidores/seguranca/porta_temporaria.lua`
- **Testes que citam:** `tests/celular.lua`, `tests/compartilhar.lua`
- **Funções públicas:**
  - `folder()`: Compartilhar uma pasta (somente leitura)
  - `app()`: Compartilhar uma app que já está rodando neste PC (pela internet)
  - `open()`: \<leader>kie

## `lua/custom/servidores/compartilhar/link_cloudflare.lua`

COMPARTILHAR · LINK DA INTERNET: cloudflared "quick tunnel" (https://\<aleatório>.trycloudflare.com) — sem conta e sem abrir portas no roteador. Instala o cloudflared se faltar (~/.local/bin, Homebrew, winget).

- **Quem usa:** `lua/custom/servidores/compartilhar/init.lua`
- **Depende de:** `lua/custom/base/sistema_operacional.lua`, `lua/custom/servidores/executar_com_previa.lua`, `lua/custom/servidores/seguranca/acessos_abertos.lua`
- **Testes que citam:** `tests/compartilhar.lua`, `tests/escola.lua`, `tests/helpers.lua`
- **Funções públicas:**
  - `bin()`
  - `quick_tunnel(port, cb, host, on_stop)`: abre o túnel para \<host>:port (padrão 127.0.0.1) → cb(url) só quando o
  - `ensure(cb)`: garante o cloudflared (oferece instalar) → cb() quando existir

## `lua/custom/servidores/compartilhar/link_pinggy.lua`

COMPARTILHAR · LINK RESERVA PELA PORTA 443: pinggy.io (sem conta) Para redes que bloqueiam a porta 7844 da Cloudflare (escolas, empresas, Wi-Fi público) mas deixam sair HTTPS. Usa só o ssh do sistema: ssh -p 443 -R0:\<host>:\<porta> a.pinggy.io → https://….pinggy… ssh -p 443 -R0:\<host>:\<porta> tls@a.…

- **Quem usa:** `lua/custom/servidores/compartilhar/init.lua`, `lua/custom/servidores/este_pc/acesso_remoto.lua`
- **Depende de:** `lua/custom/servidores/seguranca/acessos_abertos.lua`
- **Testes que citam:** `tests/compartilhar.lua`
- **Funções públicas:**
  - `ssh_command(user, host, port)`: comando para o OUTRO computador entrar neste PC: tls://host (só 443, via
  - `tunnel(port, mode, cb, host, on_stop)`: abre o túnel para \<host>:port (padrão 127.0.0.1)

## `lua/custom/servidores/compartilhar/servidor_pasta.lua`

COMPARTILHAR · SERVIDOR DE PASTA: HTTP próprio, SÓ LEITURA, que serve apenas a pasta escolhida: * caminho com ".." ou link simbólico que saia da pasta → 404 * arquivos/pastas ocultos (.env, .git, .ssh...) → nunca servidos, nem por link simbólico nem por nome curto do Windows (GIT~1) * endereço com…

- **Quem usa:** `lua/custom/servidores/compartilhar/init.lua`, `lua/custom/web/live_server.lua`
- **Depende de:** `lua/custom/base/sistema_operacional.lua`
- **Testes que citam:** `tests/compartilhar.lua`
- **Funções públicas:**
  - `inside(root, path)`: `path` é a própria `root` ou está dentro dela?
  - `forbidden(real)`: pastas que nunca podem ser compartilhadas inteiras (nem nada dentro das ocultas/sistema)
  - `resolve(root, rel)`: resolve o pedido para um caminho real DENTRO da pasta (ou nil)
  - `parse_range(header, size)`: cabeçalho Range → início, fim (contados de 0) | nil (mandar inteiro) | false (fora do arquivo).
  - `serve(root, host, key, name)`: inicia o servidor da pasta; retorna {port, close, stats}

## `lua/custom/servidores/dados_salvos.lua`

SERVIDORES · DADOS: a lista de servidores, checagens, túneis e apps.

- **Quem usa:** `lua/custom/servidores/gerenciar_servidores.lua`, `lua/custom/servidores/init.lua`, `lua/custom/servidores/monitor.lua`, `lua/custom/servidores/painel_geral.lua`, `lua/custom/servidores/publicar/dados_de_publicacao.lua`, `lua/custom/servidores/publicar/init.lua`, `lua/custom/servidores/publicar/oracle_cloud.lua`, `lua/custom/servidores/publicar/preparar_servidor.lua`, `lua/custom/servidores/ssh.lua`, `lua/custom/servidores/tuneis_ssh.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`
- **Testes que citam:** `tests/bancos.lua`, `tests/escola.lua`, `tests/helpers.lua`, `tests/preparar.lua`, `tests/remoto.lua`, `tests/servidores.lua`
- **Funções públicas:**
  - `setup(opts)`
  - `load()`: Dados do servers.json. Com erro no arquivo: avisa uma vez, devolve listas
  - `save(data)`: Grava por troca de arquivo (uma queda no meio não deixa metade) e guarda a
  - `parse_host(text)`: Separa o que o usuário digitou em Host/IP: tira "http://", "usuário@",
  - `check_host(text)`: Confere o endereço digitado (para ui.input_valid) → ok, motivo
  - `is_private(host)`: IP de rede local (não é alcançável pela internet)
  - `is_this_pc(host)`: o host é este próprio PC?
  - `servers(data)`: lista de servidores (servers.json + hosts do ~/.ssh/config). Aceita um
  - `sem_enderecos(data)`: Cópia dos dados sem o que identifica os servidores: IPv4, IPv6, domínios
  - `export()`: Exporta servers.json para um arquivo (com ou sem os IPs)
  - `import()`: Importa um arquivo exportado, somando ao que já existe (não sobrescreve nada)

## `lua/custom/servidores/este_pc/acesso_onion.lua`

ESTE PC · ACESSO POR SERVIÇO OCULTO TOR (.onion) O jeito que passa em MAIS bloqueio: o acesso inteiro vai por dentro do Tor, então a rede só vê tráfego Tor (e, se o Tor for bloqueado, há as pontes obfs4). Não precisa de porta 443 livre, de conta, nem de VPS.

- **Quem usa:** `lua/custom/rede/tor.lua`, `lua/custom/servidores/este_pc/acesso_remoto.lua`
- **Depende de:** `lua/custom/base/sistema_operacional.lua`, `lua/custom/servidores/seguranca/acessos_abertos.lua`
- **Testes que citam:** `tests/este_pc.lua`
- **Funções públicas:**
  - `parse_bridges(text)`: linhas "Bridge obfs4 …" (ou sem o "Bridge") de um texto → só as do primeiro tipo achado
  - `bridges(files)`: pontes para usar: as coladas aqui (kio → b); senão as que a Central já escolheu
  - `edit_bridges()`: abre o arquivo das pontes para colar as linhas
  - `torrc(dir, ssh_port, bridges)`: conteúdo do torrc do nosso Tor (função pura: testável)
  - `ssh_command(user, onion)`: comando que o OUTRO computador roda para entrar (precisa de Tor + torsocks lá)
  - `ssh_command_browser(user, onion)`: variante para quem só tem o Tor Browser aberto (SOCKS na 9150, não na 9050)
  - `bootstrap_percent(data)`: "Bootstrapped NN%" na saída do tor → NN (número) ou nil. Um pedaço pode trazer várias
  - `read_hostname()`: lê o endereço .onion já gerado, ou nil
  - `start(cb, opts)`: sobe o serviço oculto. cb(onion, proc) ou cb(nil, erro).

## `lua/custom/servidores/este_pc/acesso_remoto.lua`

ESTE PC · ACESSO DE OUTRA REDE (\<leader>kh → "Acesso de outra rede") Vários caminhos para entrar neste PC por SSH de FORA, ordenados por quanto bloqueio de firewall cada um atravessa. A rede da faculdade/empresa costuma: • bloquear portas de saída (só deixa 80/443), • isolar os aparelhos entre si (…

- **Quem usa:** `lua/custom/servidores/este_pc/init.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/sistema_operacional.lua`, `lua/custom/rede/chisel.lua`, `lua/custom/rede/vpn.lua`, `lua/custom/servidores/compartilhar/link_pinggy.lua`, `lua/custom/servidores/este_pc/acesso_onion.lua`, `lua/custom/servidores/este_pc/ponte_tls.lua`, `lua/custom/servidores/este_pc/servidor_ssh.lua`, `lua/custom/servidores/executar_com_previa.lua`, `lua/custom/servidores/seguranca/acessos_abertos.lua`
- **Testes que citam:** `tests/este_pc.lua`, `tests/telas.lua`
- **Funções públicas:**
  - `methods(cb)`: descrição de cada método e se dá para usar AGORA neste PC (cb, porque
  - `help_text()`: texto que explica a escada de bloqueios (tecla ? / opção "Como escolher")
  - `open(ssh_info)`: menu principal
  - `tailscale()`: Método 1: Tailscale
  - `pinggy()`: Método 2: link pela porta 443 (pinggy + ponte TLS)
  - `sshd_port(cb)`: Método 3: serviço oculto Tor (.onion)
  - `onion()`
  - `chisel_command(server, rp)`: Método 4: chisel pelo seu servidor
  - `chisel()`

## `lua/custom/servidores/este_pc/chaves_ssh.lua`

CHAVES SSH AUTORIZADAS: quem pode entrar neste PC (ou num servidor).

- **Quem usa:** `lua/custom/servidores/este_pc/init.lua`, `lua/custom/servidores/gerenciar_servidores.lua`, `lua/custom/servidores/init.lua`, `lua/plugins/servidores.lua`
- **Depende de:** `lua/custom/base/acao_segura.lua`, `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/janela_de_lista.lua`, `lua/custom/base/sistema_operacional.lua`, `lua/custom/servidores/este_pc/receber_chave.lua`, `lua/custom/servidores/este_pc/servidor_ssh.lua`, `lua/custom/servidores/executar_com_previa.lua`, `lua/custom/servidores/ssh.lua`
- **Testes que citam:** `tests/este_pc.lua`, `tests/telas.lua`
- **Funções públicas:**
  - `parse(lines)`: Linhas do authorized_keys → entradas (chave válida, quebrada ou outra coisa)
  - `split(text)`: Texto do arquivo → linhas (aceita \r\n e arquivo sem \n no fim)
  - `join(lines)`
  - `renamed(e, comment)`: Linha nova de uma chave com outro nome (comentário), mantendo as restrições
  - `my_keys()`: Chaves públicas DESTE PC (~/.ssh/*.pub): key (base64) → nome do arquivo
  - `remote_script(old, new)`: Script (bash, no servidor): confere o conteúdo antigo, guarda cópia e troca de uma vez
  - `open(server)`: Tela de chaves de `server` (nil = este PC)

## `lua/custom/servidores/este_pc/init.lua`

ESTE PC (\<leader>kh): deixar outro aparelho da REDE LOCAL entrar neste PC por SSH — só com chave, sem root, com prazo. Ligar/desligar/endurecer. De outra rede: link temporário pela porta 443 (../compartilhar/link_pinggy.lua).

- **Quem usa:** `lua/custom/servidores/init.lua`, `lua/custom/servidores/seguranca/init.lua`, `lua/custom/servidores/seguranca/verificacao_automatica.lua`, `lua/plugins/servidores.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/sistema_operacional.lua`, `lua/custom/servidores/este_pc/acesso_remoto.lua`, `lua/custom/servidores/este_pc/chaves_ssh.lua`, `lua/custom/servidores/este_pc/receber_chave.lua`, `lua/custom/servidores/este_pc/servidor_ssh.lua`, `lua/custom/servidores/executar_com_previa.lua`, `lua/custom/servidores/seguranca/acessos_abertos.lua`
- **Testes que citam:** `tests/este_pc.lua`
- **Funções públicas:**
  - `ask_key(cb)`: Pede a chave do outro aparelho → cb(key) ou cb(nil) = nenhuma nova.
  - `ssh_disable(after)`
  - `remote_ssh(ssh_info)`: SSH deste PC a partir de OUTRA rede: um menu de caminhos ordenados por quanto
  - `local_ssh()`: \<leader>kh: ligar/desligar o acesso SSH a este PC

## `lua/custom/servidores/este_pc/ponte_tls.lua`

ESTE PC · PONTE TLS → SSH (para o túnel tls@ do pinggy.io, só porta 443) O pinggy só REPASSA o TLS (não decifra). Sem esta ponte o sshd recebe o TLS do `openssl s_client` e derruba a conexão ("write:errno=104"). Sobe ponte_tls.py (Python 3 do sistema, sem pacote extra) em 127.0.0.1:\<porta livre> co…

- **Quem usa:** `lua/custom/servidores/este_pc/acesso_remoto.lua`
- **Depende de:** `lua/custom/base/sistema_operacional.lua`, `lua/custom/servidores/seguranca/acessos_abertos.lua`
- **Testes que citam:** `tests/este_pc.lua`
- **Funções públicas:**
  - `start(cb, ssh_port, on_stop)`: sobe a ponte para o sshd (porta 22). cb(porta_local, proc) ou cb(nil, erro)

## `lua/custom/servidores/este_pc/receber_chave.lua`

ESTE PC · RECEBER CHAVE: o outro aparelho manda a chave pública com `curl -T ~/.ssh/id_ed25519.pub http://<IP>:<porta>/<código>` (nada de digitar: um caractere trocado = acesso negado). A chave é conferida, a impressão digital aparece para confirmar e só então é gravada no ~/.ssh/authorized_keys. S…

- **Quem usa:** `lua/custom/servidores/este_pc/chaves_ssh.lua`, `lua/custom/servidores/este_pc/init.lua`
- **Depende de:** `lua/custom/base/acao_segura.lua`, `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/sistema_operacional.lua`, `lua/custom/servidores/este_pc/servidor_ssh.lua`, `lua/custom/servidores/seguranca/porta_temporaria.lua`
- **Testes que citam:** `tests/celular.lua`, `tests/este_pc.lua`
- **Funções públicas:**
  - `plan(key, cb)`: O que muda no authorized_keys ao autorizar `key`, SEM gravar nada. Outra chave
  - `authorize_key(key, manter)`: Grava `key` (de Sistema.parse_pubkey) no ~/.ssh/authorized_keys deste PC, com cópia
  - `confirm_key(key, from, cb, where)`: Mostra a impressão digital e pergunta → cb(key) só se confirmar
  - `receive_key(cb, where)`: Recebe a chave pública do outro aparelho por HTTP, só na rede local, com
  - `paste_key(cb, where)`: Colar a chave (conteúdo do .pub). Chave quebrada: explica o motivo e

## `lua/custom/servidores/este_pc/servidor_ssh.lua`

ESTE PC · SISTEMA: o servidor SSH deste PC em cada sistema.

- **Quem usa:** `lua/custom/servidores/este_pc/acesso_remoto.lua`, `lua/custom/servidores/este_pc/chaves_ssh.lua`, `lua/custom/servidores/este_pc/init.lua`, `lua/custom/servidores/este_pc/receber_chave.lua`, `lua/custom/servidores/seguranca/procurar_portas_abertas.lua`
- **Depende de:** `lua/custom/base/sistema_operacional.lua`
- **Testes que citam:** `tests/base.lua`, `tests/este_pc.lua`, `tests/preparar.lua`, `tests/seguranca.lua`, `tests/servidores.lua`
- **Funções públicas:**
  - `sshd_config_files()`: arquivo(s) de configuração do servidor SSH deste PC
  - `parse_sshd_port(text)`: "Port 2222" no texto de um sshd_config → 2222 (a 1ª ocorrência vale), ou nil
  - `sshd_config_port()`: porta configurada no sshd deste PC, ou nil (não configurada = padrão 22)
  - `parse_auth_methods(text)`: "Permission denied (publickey,password)." → o servidor aceita senha? nil = não respondeu isso
  - `ssh_server_status(cb)`: SSH deste PC → cb({on, port, ports, password, err}). password = nil: não deu para saber.
  - `parse_pubkey(text)`: Chave pública (conteúdo do .pub) → {line, type, key, comment, fingerprint} ou nil, motivo.
  - `authorized_keys_update(lines, key, manter)`: Linhas do authorized_keys depois de autorizar `key` (de M.parse_pubkey):
  - `ssh_enable_script(pubkey, user, ip, opts)`: script para LIGAR o SSH deste PC (só chave, sem root, só rede local).
  - `ssh_disable_script()`: script para DESLIGAR o SSH deste PC → script, admin

## `lua/custom/servidores/executar_com_previa.lua`

SERVIDORES · EXECUTAR: todo script que mexe num servidor ou neste PC aparece numa PRÉVIA editável (\<CR> executa, q cancela) e roda num terminal que avisa ao terminar. Usado por publicar/, este_pc/, compartilhar/ e pelo painel.

- **Quem usa:** `lua/custom/arsenal/init.lua`, `lua/custom/arsenal/relatorio.lua`, `lua/custom/codigo/docker.lua`, `lua/custom/rede/chisel.lua`, `lua/custom/rede/conexao_atual.lua`, `lua/custom/rede/hotspot.lua`, `lua/custom/rede/proxy.lua`, `lua/custom/rede/publicar_de_qualquer_rede.lua`, `lua/custom/rede/tor.lua`, `lua/custom/rede/vpn.lua`, `lua/custom/reverso/laboratorio_linux.lua`, `lua/custom/reverso/programa_em_execucao.lua`, `lua/custom/servidores/compartilhar/init.lua`, `lua/custom/servidores/compartilhar/link_cloudflare.lua`, `lua/custom/servidores/este_pc/acesso_remoto.lua`, `lua/custom/servidores/este_pc/chaves_ssh.lua`, `lua/custom/servidores/este_pc/init.lua`, `lua/custom/servidores/painel_geral.lua`, `lua/custom/servidores/publicar/containers_do_servidor.lua`, `lua/custom/servidores/publicar/init.lua`, `lua/custom/servidores/publicar/oracle_cloud.lua`, `lua/custom/servidores/publicar/preparar_servidor.lua`, `lua/custom/servidores/seguranca/init.lua`, `lua/custom/servidores/seguranca/porta_temporaria.lua`, `lua/custom/servidores/servicos.lua`, `lua/custom/servidores/ssh.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/sistema_operacional.lua`, `lua/custom/servidores/publicar/dados_de_publicacao.lua`, `lua/custom/servidores/ssh.lua`
- **Testes que citam:** `tests/este_pc.lua`, `tests/publicar.lua`, `tests/rede.lua`, `tests/seguranca.lua`, `tests/servidores.lua`
- **Funções públicas:**
  - `preview(opts)`: Mostra `script` antes de rodar. O texto pode ser editado; \<CR> executa o
  - `explain(title, lines)`: Texto explicativo (markdown), para o que precisa ser feito no painel/site
  - `remote_cmd(script)`: Execução: terminal com aviso ao terminar
  - `terminal(cmd, title, on_exit)`: Abre um terminal com `cmd` (lista) e chama on_exit(código) ao terminar
  - `run_script(server, script, title, on_exit, admin)`: Roda um script no servidor (bash, via ssh) ou local (server=nil) num terminal.
  - `confirm_run(server, title, script, on_exit, note, opts)`: Prévia → terminal → on_exit(código). opts.admin: local no Windows como administrador
  - `finished(title, after)`

## `lua/custom/servidores/gerenciar_servidores.lua`

SERVIDORES · REMOTOS: cadastrar, escolher e remover servidores, o menu de cada servidor e "executar comando" com histórico.

- **Quem usa:** `lua/custom/servidores/init.lua`, `lua/custom/servidores/painel_geral.lua`, `lua/custom/servidores/publicar/dados_de_publicacao.lua`, `lua/custom/servidores/publicar/init.lua`, `lua/custom/servidores/tuneis_ssh.lua`, `lua/plugins/servidores.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/janela_de_lista.lua`, `lua/custom/base/sistema_operacional.lua`, `lua/custom/servidores/dados_salvos.lua`, `lua/custom/servidores/este_pc/chaves_ssh.lua`, `lua/custom/servidores/monitor.lua`, `lua/custom/servidores/portas_e_rede_local.lua`, `lua/custom/servidores/publicar/containers_do_servidor.lua`, `lua/custom/servidores/publicar/oracle_cloud.lua`, `lua/custom/servidores/publicar/preparar_servidor.lua`, `lua/custom/servidores/servicos.lua`, `lua/custom/servidores/ssh.lua`, `lua/custom/servidores/tuneis_ssh.lua`
- **Testes que citam:** `tests/servidores.lua`
- **Funções públicas:**
  - `status(server)`
  - `add_server(cb)`
  - `remove_server(server, done)`: Remove um servidor da lista (e as apps, túneis e o stack ligados a ele).
  - `hidden_menu()`: Volta a mostrar hosts do ~/.ssh/config que foram ocultados
  - `pick_server(cb)`
  - `run_command_checked(server)`: \<leader>ko: confere a conexão antes (o menu do servidor já faz isso)
  - `run_command(server)`
  - `server_menu(server)`
  - `remote()`

## `lua/custom/servidores/init.lua`

SERVIDORES E ACESSO REMOTO — menu :Servers e índice da pasta.

- **Quem usa:** `lua/custom/base/inicializacao.lua`, `lua/custom/servidores/painel_geral.lua`, `lua/plugins/servidores.lua`
- **Depende de:** `lua/custom/servidores/compartilhar/init.lua`, `lua/custom/servidores/dados_salvos.lua`, `lua/custom/servidores/este_pc/chaves_ssh.lua`, `lua/custom/servidores/este_pc/init.lua`, `lua/custom/servidores/gerenciar_servidores.lua`, `lua/custom/servidores/monitor.lua`, `lua/custom/servidores/painel_geral.lua`, `lua/custom/servidores/portas_e_rede_local.lua`, `lua/custom/servidores/publicar/containers_do_servidor.lua`, `lua/custom/servidores/publicar/init.lua`, `lua/custom/servidores/publicar/oracle_cloud.lua`, `lua/custom/servidores/publicar/preparar_servidor.lua`, `lua/custom/servidores/seguranca/init.lua`, `lua/custom/servidores/servicos.lua`, `lua/custom/servidores/tuneis_ssh.lua`
- **Testes que citam:** `tests/telas.lua`
- **Funções públicas:**
  - `open(section)`

## `lua/custom/servidores/monitor.lua`

SERVIDORES · MONITOR: checagens (host:porta ou URL), monitor em segundo plano e o aviso "󰒍 2 fora" da barra de status (plugins/web.lua).

- **Quem usa:** `lua/custom/servidores/compartilhar/init.lua`, `lua/custom/servidores/gerenciar_servidores.lua`, `lua/custom/servidores/init.lua`, `lua/custom/servidores/painel_geral.lua`, `lua/custom/servidores/portas_e_rede_local.lua`, `lua/custom/servidores/ssh.lua`, `lua/custom/servidores/tuneis_ssh.lua`, `lua/plugins/web.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/janela_de_lista.lua`, `lua/custom/base/sistema_operacional.lua`, `lua/custom/servidores/dados_salvos.lua`
- **Testes que citam:** `tests/escola.lua`, `tests/remoto.lua`, `tests/servidores.lua`
- **Funções públicas:**
  - `check(target, cb)`: Checagens (TCP host:porta ou URL http[s]) e monitor
  - `suggest_name(target, checks)`: nome sugerido para um alvo; se já houver um igual, a porta ou o caminho o distingue
  - `check_all(cb, quiet)`: Checa todos; avisa quando algum muda de estado. cb() ao terminar.
  - `monitor_toggle()`
  - `monitor_running()`
  - `status()`: Para a statusline: "󰒍 2 fora" quando o monitor achou algo fora do ar
  - `check_target(t)`: Confere o alvo de uma checagem → ok, motivo
  - `add_check(cb)`: Pergunta e salva uma checagem nova → cb()
  - `checks_view()`

## `lua/custom/servidores/painel_geral.lua`

PAINEL (\<leader>ks): uma tela com tudo o que está no ar.

- **Quem usa:** `lua/custom/servidores/init.lua`, `lua/plugins/servidores.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/janela_de_lista.lua`, `lua/custom/base/sistema_operacional.lua`, `lua/custom/servidores/compartilhar/init.lua`, `lua/custom/servidores/dados_salvos.lua`, `lua/custom/servidores/executar_com_previa.lua`, `lua/custom/servidores/gerenciar_servidores.lua`, `lua/custom/servidores/init.lua`, `lua/custom/servidores/monitor.lua`, `lua/custom/servidores/publicar/containers_do_servidor.lua`, `lua/custom/servidores/publicar/init.lua`, `lua/custom/servidores/publicar/oracle_cloud.lua`, `lua/custom/servidores/seguranca/acessos_abertos.lua`, `lua/custom/servidores/seguranca/init.lua`, `lua/custom/servidores/ssh.lua`, `lua/custom/servidores/tuneis_ssh.lua`
- **Testes que citam:** `tests/servidores.lua`, `tests/telas.lua`
- **Funções públicas:**
  - `is_app_container(container, app)`: o container é desta app? ("stack-api-1" é da api; "stack-minha-api-1" não)
  - `ssh_problem(server, err, port_ok)`: por que o SSH falhou → "off" (nem a porta atende) | "nokey" | "error", motivo
  - `open()`: Tela

## `lua/custom/servidores/portas_e_rede_local.lua`

SERVIDORES · REDE: portas escutando (neste PC ou num servidor) e a rede local deste PC (IPs, gateway, DNS, IP público).

- **Quem usa:** `lua/custom/rede/init.lua`, `lua/custom/servidores/gerenciar_servidores.lua`, `lua/custom/servidores/init.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/janela_de_lista.lua`, `lua/custom/base/sistema_operacional.lua`, `lua/custom/servidores/monitor.lua`, `lua/custom/servidores/ssh.lua`, `lua/custom/servidores/tuneis_ssh.lua`
- **Testes que citam:** nenhum pelo nome
- **Funções públicas:**
  - `local_ports()`: Portas escutando nesta máquina
  - `network()`
  - `remote_ports(server)`: Portas de um servidor

## `lua/custom/servidores/publicar/bancos_do_servidor.lua`

PUBLICAR · BANCOS DA STACK: o que cada banco põe no compose do servidor, o que as apps recebem e como nasce o banco de cada app.

- **Quem usa:** `lua/custom/servidores/publicar/containers_do_servidor.lua`, `lua/custom/servidores/publicar/init.lua`, `lua/custom/servidores/tuneis_ssh.lua`
- **Depende de:** nenhum módulo da config
- **Testes que citam:** `tests/bancos.lua`, `tests/publicar.lua`
- **Funções públicas:**
  - `ligados(st)`: bancos ligados neste servidor, na ordem do menu
  - `resumo(st)`: "Postgres 16, Redis 7" (ou "nenhum")
  - `nome_do_banco(d)`: nome do banco da app: "app" (compartilhado) nos deploys antigos; senão o
  - `da_app(st, d)`: bancos que a app usa, entre os ligados (deploy antigo = todos os ligados)
  - `env(st, d)`: variáveis de ambiente e depends_on de uma app → env, deps
  - `a_criar(st, apps)`: nomes de banco que precisam existir em cada banco ligado → { [id] = { "app", "loja" } }
  - `linhas_antes(st)`: linhas do script do servidor: senhas novas e o que impede um banco de rodar lá
  - `linhas_criar(st, apps, sh)`: linhas do script: sobe os bancos, espera cada um e cria o banco de cada app

## `lua/custom/servidores/publicar/containers_do_servidor.lua`

PUBLICAR · 2) STACK DE CONTAINERS (~/stack/compose.yaml no servidor): bancos (bancos_do_servidor.lua), proxy com HTTPS (Caddy ou Nginx+certbot), Cloudflare Tunnel e as apps. Bancos e apps só escutam em 127.0.0.1; só o proxy (80/443) fica exposto.

- **Quem usa:** `lua/custom/servidores/gerenciar_servidores.lua`, `lua/custom/servidores/init.lua`, `lua/custom/servidores/painel_geral.lua`, `lua/custom/servidores/publicar/init.lua`, `lua/custom/servidores/publicar/preparar_servidor.lua`, `lua/plugins/servidores.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/codigo/banco_de_dados.lua`, `lua/custom/servidores/executar_com_previa.lua`, `lua/custom/servidores/publicar/bancos_do_servidor.lua`, `lua/custom/servidores/publicar/dados_de_publicacao.lua`, `lua/custom/servidores/publicar/init.lua`, `lua/custom/servidores/ssh.lua`, `lua/custom/servidores/tuneis_ssh.lua`
- **Testes que citam:** `tests/bancos.lua`, `tests/codigo.lua`, `tests/publicar.lua`
- **Funções públicas:**
  - `url(d, server)`: 2) STACK DE CONTAINERS (~/stack/compose.yaml)
  - `proxied_sites(apps)`: sites publicados pelo proxy: { domain, port }
  - `stack_files(st, apps, extra)`: Gera os arquivos do stack de um servidor → { [caminho relativo a ~/stack] = conteúdo }
  - `ports_to_close(apps, extra)`: portas públicas antigas (de quando a app era IP:porta) que já podem fechar:
  - `applied(server_name, sent_token)`: depois de um Aplicar/deploy que deu certo: o que estava pendente foi feito
  - `cf_missing(st)`: falta o token? (digitado antes, mas o Aplicar/deploy não chegou a rodar)
  - `ask_cf_token(st, cb)`: pede o token do túnel → cb(). Fica "pendente" até um Aplicar/deploy dar certo.
  - `stack_script(st, apps, opts)`: Script que grava os arquivos em ~/stack e sobe tudo.
  - `local_port(d)`: porta em que a app responde DENTRO do servidor (127.0.0.1)
  - `check_lines(d, st)`: Fim do deploy: espera a app responder de verdade (até 60 s). Se não
  - `parse_compose(text)`: O que já está no servidor × a lista deste PC. O "up --remove-orphans" remove
  - `parse_sites(text)`: sites nas configs do proxy (Caddyfile, ou os .http.conf do Nginx) → { {domain, port} }
  - `leftovers(snapshot, st, apps, removed)`: O que o próximo Aplicar tiraria do servidor → itens para o ui.marcar
  - `keep(items, volumes, st)`: transforma os itens marcados em mudanças na stack (o que este PC sabe gerar)
  - `compare(server, st, apps, opts, cb)`: Compara com o servidor antes de aplicar e pergunta o que fazer com o que
  - `apply_stack(server, opts, after)`: aplica o stack do servidor (compara → prévia → terminal).
  - `choose_proxy(st, cb)`
  - `bancos_menu(srv)`: Lista de marcar os bancos do servidor. Marcar só grava a escolha neste PC:
  - `bancos_abriveis(st, apps)`: bancos que dá para abrir: cada banco ligado × cada banco de app dentro dele
  - `registrar_no_editor(nome, url)`: Guarda a conexão na lista do \<leader>Dd e abre na tela do banco (lazysql,
  - `abrir_banco(srv)`: Abre um banco do servidor no editor: túnel SSH + senha lida no servidor + \<leader>D
  - `stack_menu(server)`: Menu do stack de um servidor

## `lua/custom/servidores/publicar/dados_de_publicacao.lua`

PUBLICAR · COMUM: dados de stack/deploy no servers.json e peças usadas por preparar, stack, deploy e oracle.

- **Quem usa:** `lua/custom/servidores/executar_com_previa.lua`, `lua/custom/servidores/publicar/containers_do_servidor.lua`, `lua/custom/servidores/publicar/init.lua`, `lua/custom/servidores/publicar/oracle_cloud.lua`, `lua/custom/servidores/publicar/preparar_servidor.lua`, `lua/custom/servidores/tuneis_ssh.lua`
- **Depende de:** `lua/custom/servidores/dados_salvos.lua`, `lua/custom/servidores/gerenciar_servidores.lua`
- **Testes que citam:** `tests/publicar.lua`
- **Funções públicas:**
  - `sh(s)`: aspas POSIX para o que roda no SERVIDOR (sempre bash, qualquer que seja o seu PC)
  - `where(server)`: " · servidor" para títulos
  - `stack_of(name)`: Dados (servers.json)
  - `save_stack(st)`
  - `deploys_of(server_name)`
  - `save_deploy(d)`
  - `remove_deploy(d)`
  - `stack_toggle(st, id, on)`: liga/desliga um banco ou o cloudflared na stack, lembrando que foi escolha
  - `with_server(server, cb)`: servidor escolhido (ou já passado)

## `lua/custom/servidores/publicar/init.lua`

PUBLICAR (\<leader>kw): levar o projeto atual para um servidor e deixá-lo no ar — por IP:porta, domínio (sslip.io ou seu), ou Cloudflare Tunnel. Envia o código (~/apps/\<nome>), sobe no Docker (ou systemd) e confere se responde de verdade.

- **Quem usa:** `lua/custom/servidores/init.lua`, `lua/custom/servidores/painel_geral.lua`, `lua/custom/servidores/publicar/containers_do_servidor.lua`, `lua/plugins/servidores.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/sistema_operacional.lua`, `lua/custom/servidores/dados_salvos.lua`, `lua/custom/servidores/executar_com_previa.lua`, `lua/custom/servidores/gerenciar_servidores.lua`, `lua/custom/servidores/publicar/bancos_do_servidor.lua`, `lua/custom/servidores/publicar/containers_do_servidor.lua`, `lua/custom/servidores/publicar/dados_de_publicacao.lua`, `lua/custom/servidores/publicar/preparar_servidor.lua`, `lua/custom/servidores/ssh.lua`
- **Testes que citam:** `tests/bancos.lua`, `tests/publicar.lua`, `tests/remoto.lua`, `tests/servidores.lua`
- **Funções públicas:**
  - `project_root()`: 3) PUBLICAR / DEPLOY do projeto atual
  - `project_kind(dir)`
  - `go_package(dir, name)`: pasta com o "package main" do Go: "." ou "./cmd/\<nome>" (a do nome da app, se houver várias)
  - `python_cmd(dir, port)`: CMD do Dockerfile Python pelo framework das dependências → texto JSON
  - `sslip(name, server)`: nome.1-2-3-4.sslip.io: HTTPS sem domínio próprio (precisa do IPv4 do servidor)
  - `check_domain(text)`: domínio digitado (aceita colar com https:// ou /caminho) → ok, motivo
  - `port_owner(d, server_name, port)`: quem já usa a porta `port` DENTRO do servidor (127.0.0.1): outra app ou um
  - `tracked_sources(dir)`: arquivos dentro de target/build/dist que estão no git (código, não resultado de compilação)
  - `project_files(dir, keep)`: arquivos (e links) que o deploy enviaria → { "src/a.js", ... } em ordem, e o que
  - `env_files(dir)`: .env.production, .env.local… do projeto (o .env nunca vai; exemplos não têm senha)
  - `group_remote_only(remote, sent)`: Arquivos que só existem no servidor, agrupados para mostrar: pasta que o
  - `swap_script(name, deletions)`: Troca o código de ~/apps/\<nome> pelo que chegou em ~/apps/.\<nome>.novo, um
  - `upload(d, server, cb, opts)`: Envia o projeto para ~/apps/\<nome> no servidor → cb(ok, erro).
  - `find_jar(dir)`: o .jar que roda (nem fontes, nem documentação, nem o "-plain" do Gradle), o mais novo → caminho
  - `build_command(dir)`: comando que compila o projeto neste PC (modo systemd), ou nil se não precisa
  - `build_here(d, cb)`: Modo systemd: compila NESTE PC (numa VPS de 1 GB, compilar trava o servidor)
  - `systemd_script(d, built)`
  - `public_hint(d, server, curl_rc)`: Dica quando o servidor responde por dentro, mas o endereço público não
  - `same_answer(code, body, inside_code, inside_body)`: as duas respostas são da mesma app? true | false | nil (não dá para dizer).
  - `compare_answer(d, server, body, code, cb)`: pergunta à app DENTRO do servidor e compara com o que chegou aqui → cb(true|false|nil).
  - `check_public(d, server, cb)`: Depois do deploy: confere DESTE PC se o endereço público responde (tenta
  - `deploy(d)`: Faz o deploy: envia o código (rsync) e reconstrói/reinicia
  - `app_name(dir)`: nome de app válido a partir da pasta ("Área de Trabalho" → "area-de-trabalho")
  - `guess_dbs(dir)`: bancos que o projeto parece usar, pelo compose.yaml dele (as imagens dos serviços)
  - `choose_dbs(d, marcados, cb)`: Lista de marcar: os bancos da stack que ESTA app usa → cb(lista de ids).
  - `set_dbs(d, ids)`: grava os bancos da app e liga na stack do servidor os que faltavam
  - `check_new_name(name)`: nome para uma app NOVA → ok, motivo (as já cadastradas não passam por aqui)
  - `_new_deploy_rest(dir, kind, port, name, server)`: resto do assistente (depois de nome e servidor)
  - `remove_script(d, wipe)`: script que desliga uma app no servidor (container ou serviço systemd),
  - `remove(d, done)`: Remover uma app: só da lista, ou desligando no servidor também
  - `deploy_menu(d)`: Menu de um deploy salvo
  - `project()`: \<leader>kw: deploy do projeto atual (cria a configuração na 1ª vez)

## `lua/custom/servidores/publicar/oracle_cloud.lua`

PUBLICAR · ORACLE CLOUD (Free Tier): criar VPS e abrir portas na Security List — pelo oci CLI quando configurado; senão, passo a passo.

- **Quem usa:** `lua/custom/servidores/gerenciar_servidores.lua`, `lua/custom/servidores/init.lua`, `lua/custom/servidores/painel_geral.lua`, `lua/custom/servidores/publicar/preparar_servidor.lua`, `lua/plugins/servidores.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/sistema_operacional.lua`, `lua/custom/servidores/dados_salvos.lua`, `lua/custom/servidores/executar_com_previa.lua`, `lua/custom/servidores/publicar/dados_de_publicacao.lua`
- **Testes que citam:** `tests/servidores.lua`
- **Funções públicas:**
  - `oci_status(cb)`: Verifica o oci CLI → cb(ok, tenancy|motivo)
  - `check_vps_name(name)`: nome para uma VPS nova → ok, motivo
  - `oci_create()`: Assistente: criar VPS na Oracle (CLI) ou explicar o painel
  - `oci_ports(server, ports)`: Abre portas TCP na Security List da subnet da VPS (CLI) ou explica o painel

## `lua/custom/servidores/publicar/preparar_servidor.lua`

PUBLICAR · 1) PREPARAR SERVIDOR (no host, uma vez): usuário com sudo + chave, SSH sem senha/root, firewall (ufw), fail2ban e Docker.

- **Quem usa:** `lua/custom/servidores/gerenciar_servidores.lua`, `lua/custom/servidores/init.lua`, `lua/custom/servidores/publicar/init.lua`, `lua/custom/servidores/servicos.lua`, `lua/plugins/servidores.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/sistema_operacional.lua`, `lua/custom/servidores/dados_salvos.lua`, `lua/custom/servidores/executar_com_previa.lua`, `lua/custom/servidores/publicar/containers_do_servidor.lua`, `lua/custom/servidores/publicar/dados_de_publicacao.lua`, `lua/custom/servidores/publicar/oracle_cloud.lua`, `lua/custom/servidores/ssh.lua`
- **Testes que citam:** `tests/preparar.lua`, `tests/publicar.lua`
- **Funções públicas:**
  - `facts(server, cb)`: Coleta informações do servidor (SO, sudo, firewall, docker...) → cb(facts)
  - `ssh_port(server)`
  - `closing_ports(listening, ports)`: portas abertas para fora que o firewall fecharia ao ser ligado, fora as de
  - `firewall_script(f, ports)`: Script de firewall conforme o sistema (ufw, firewalld ou iptables da Oracle)
  - `user_script(f, name)`
  - `fail2ban_script(f, port)`
  - `docker_script(f, restart)`: restart = pode reiniciar o Docker mesmo com containers rodando
  - `ssh443_script(f)`: SSH também na 443: redes de escola/empresa/Wi-Fi público costumam deixar
  - `proxy_wants_443(server_name)`: a 443 já é (ou será, no próximo Aplicar) do proxy com HTTPS deste servidor?
  - `prepare(server)`: Menu "Preparar servidor": cada passo mostra ✓ quando já está feito

## `lua/custom/servidores/seguranca/acessos_abertos.lua`

SEGURANÇA · REGISTRO: o que o Neovim abriu (compartilhamentos, SSH deste PC), com risco e PRAZO. Prazo vencido → pergunta; sem resposta em 2 min, fecha sozinho. Ao sair do Neovim fecha tudo (menos o SSH, serviço do sistema, lembrado em stdpath("state")/seguranca.json).

- **Quem usa:** `lua/custom/rede/chisel.lua`, `lua/custom/rede/proxy.lua`, `lua/custom/servidores/compartilhar/init.lua`, `lua/custom/servidores/compartilhar/link_cloudflare.lua`, `lua/custom/servidores/compartilhar/link_pinggy.lua`, `lua/custom/servidores/este_pc/acesso_onion.lua`, `lua/custom/servidores/este_pc/acesso_remoto.lua`, `lua/custom/servidores/este_pc/init.lua`, `lua/custom/servidores/este_pc/ponte_tls.lua`, `lua/custom/servidores/painel_geral.lua`, `lua/custom/servidores/seguranca/init.lua`, `lua/custom/servidores/seguranca/porta_temporaria.lua`, `lua/custom/servidores/seguranca/verificacao_automatica.lua`, `lua/custom/web/live_server.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/sistema_operacional.lua`, `lua/custom/servidores/seguranca/verificacao_automatica.lua`
- **Testes que citam:** `tests/celular.lua`, `tests/compartilhar.lua`, `tests/este_pc.lua`, `tests/helpers.lua`, `tests/seguranca.lua`, `tests/web.lua`
- **Funções públicas:**
  - `read_state()`
  - `write_state(data)`
  - `human(secs)`: "3h 12min", "42 min", "2 dias"
  - `register(e)`
  - `unregister(id)`
  - `remaining(e)`
  - `close(id, why)`: fecha um item do Neovim (chama o close dele)
  - `close_all()`
  - `ask_expired(e)`: prazo vencido: pergunta; sem resposta no tempo, fecha
  - `track(proc, nome)`: anota um processo do vim.system que põe algo no ar → o próprio processo
  - `orphans(cb)`: Programas que continuam rodando sem o Neovim que os abriu
  - `check_orphans()`: avisa (uma vez por abertura) do que ficou no ar; só encerra se a pessoa escolher
  - `summary()`: resumo para o Painel: {alto, medio, baixo} só do que o Neovim abriu

## `lua/custom/servidores/seguranca/init.lua`

SEGURANÇA (\<leader>kz): tela com tudo o que este PC está expondo, com risco.

- **Quem usa:** `lua/custom/servidores/compartilhar/init.lua`, `lua/custom/servidores/init.lua`, `lua/custom/servidores/painel_geral.lua`, `lua/plugins/servidores.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/janela_de_lista.lua`, `lua/custom/base/sistema_operacional.lua`, `lua/custom/servidores/compartilhar/init.lua`, `lua/custom/servidores/este_pc/init.lua`, `lua/custom/servidores/executar_com_previa.lua`, `lua/custom/servidores/seguranca/acessos_abertos.lua`, `lua/custom/servidores/seguranca/procurar_portas_abertas.lua`, `lua/custom/servidores/seguranca/verificacao_automatica.lua`, `lua/custom/servidores/tuneis_ssh.lua`, `lua/custom/web/live_server.lua`
- **Testes que citam:** `tests/seguranca.lua`, `tests/telas.lua`
- **Funções públicas:**
  - `open()`

## `lua/custom/servidores/seguranca/porta_temporaria.lua`

SEGURANÇA · PORTA TEMPORÁRIA: com o ufw ligado, uma porta aberta pelo Neovim na rede local (receber chave, pasta, Live Server) fica bloqueada para os outros aparelhos. Aqui ela é liberada SÓ para a rede local deste PC, com prévia e sudo, e a regra é apagada ao fechar. Ao sair do Neovim não dá para…

- **Quem usa:** `lua/custom/servidores/compartilhar/init.lua`, `lua/custom/servidores/este_pc/receber_chave.lua`, `lua/custom/servidores/seguranca/verificacao_automatica.lua`, `lua/custom/web/live_server.lua`
- **Depende de:** `lua/custom/base/sistema_operacional.lua`, `lua/custom/servidores/executar_com_previa.lua`, `lua/custom/servidores/seguranca/acessos_abertos.lua`
- **Testes que citam:** `tests/helpers.lua`, `tests/seguranca.lua`
- **Funções públicas:**
  - `ufw_on()`: /etc/ufw/ufw.conf dá para ler sem sudo (ufw status não)
  - `rule(port, ip)`: regra do ufw para `port` só a partir da rede de `ip`
  - `leftover()`: regras que ficaram de um Neovim que já fechou → { {path, rules} }
  - `check_leftover()`: na abertura: avisa da liberação que ficou e oferece apagar
  - `open(port, ip, why)`: Libera `port` na rede local se o ufw estiver ligado → { close = fn }

## `lua/custom/servidores/seguranca/procurar_portas_abertas.lua`

SEGURANÇA · VARREDURA: o que está aberto neste PC POR FORA do Neovim (apps em 0.0.0.0, containers publicados, SSH do sistema), com a idade.

- **Quem usa:** `lua/custom/servidores/seguranca/init.lua`, `lua/custom/servidores/seguranca/verificacao_automatica.lua`
- **Depende de:** `lua/custom/base/sistema_operacional.lua`, `lua/custom/servidores/este_pc/servidor_ssh.lua`
- **Testes que citam:** `tests/seguranca.lua`
- **Funções públicas:**
  - `port_label(e)`: como chamar o que está numa porta
  - `scan(cb)`: cb({ports, containers, ssh, err}) — tudo assíncrono; err = não deu para ver as portas
  - `risk_of_ssh(ssh)`: nível de risco de cada coisa encontrada

## `lua/custom/servidores/seguranca/verificacao_automatica.lua`

SEGURANÇA · VIGIA: timers em segundo plano (ligados 1 min depois de abrir o Neovim, em base/inicializacao.lua): prazos vencidos (a cada 30 s) e coisas abertas na rede há muito tempo (a cada 15 min, avisa uma vez por item).

- **Quem usa:** `lua/custom/base/inicializacao.lua`, `lua/custom/servidores/seguranca/acessos_abertos.lua`, `lua/custom/servidores/seguranca/init.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/servidores/este_pc/init.lua`, `lua/custom/servidores/seguranca/acessos_abertos.lua`, `lua/custom/servidores/seguranca/porta_temporaria.lua`, `lua/custom/servidores/seguranca/procurar_portas_abertas.lua`
- **Testes que citam:** `tests/seguranca.lua`
- **Funções públicas:**
  - `check_long_running()`: varredura de segundo plano (pública para os testes)
  - `watch()`: liga o vigia (idempotente)

## `lua/custom/servidores/servicos.lua`

SERVIDORES · SERVIÇOS: systemd, Docker e firewall (ufw), neste PC ou num servidor. macOS (launchd, firewall de apps) e Windows (Get-Service, Firewall do Windows) têm versões próprias no fim do arquivo.

- **Quem usa:** `lua/custom/rede/init.lua`, `lua/custom/servidores/gerenciar_servidores.lua`, `lua/custom/servidores/init.lua`, `lua/plugins/kubernetes.lua`
- **Depende de:** `lua/custom/base/ajustes_salvos.lua`, `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/janela_de_lista.lua`, `lua/custom/base/sistema_operacional.lua`, `lua/custom/servidores/executar_com_previa.lua`, `lua/custom/servidores/publicar/preparar_servidor.lua`, `lua/custom/servidores/ssh.lua`
- **Testes que citam:** `tests/helpers.lua`, `tests/remoto.lua`, `tests/servidores.lua`
- **Funções públicas:**
  - `firewall_on_script(port)`: liga o ufw liberando antes as portas em que o sshd escuta DE VERDADE (com
  - `firewall_delete_script(port)`: remove uma regra do ufw pelo número; a do SSH só com confirmação por extenso
  - `risk(unit, server, act)`: o que acontece se este serviço parar ou reiniciar → aviso|nil, proibido
  - `risk_other(name)`: o mesmo para os serviços do Windows e do macOS → aviso|nil, proibido
  - `restart_command(unit, server)`: reiniciar: o ssh só com a configuração válida (com erro, ele não voltaria)
  - `parse_services(out)`: saída do comando de M.services → { {unit, desc, state = "rodando"|"falhou"|"parado"} }
  - `services(server)`
  - `docker(server)`
  - `check_ufw_port(p)`: porta para o ufw: 8080, 8080/tcp, 8080/udp → ok, motivo
  - `check_ip(ip)`: IPv4/IPv6 com /máscara opcional (vai para um comando de shell) → ok, motivo
  - `firewall(server)`
  - `local_services_other()`: Serviços deste PC no macOS (launchctl) e no Windows (Get-Service)
  - `local_firewall_other()`: Firewall deste PC no Windows (Firewall do Windows) e no macOS (firewall de apps)

## `lua/custom/servidores/ssh.lua`

SERVIDORES · SSH: montar o comando ssh, rodar algo no servidor (ou local), abrir um terminal, testar a conexão antes de agir e explicar em português por que o SSH falhou.

- **Quem usa:** `lua/custom/rede/proxy.lua`, `lua/custom/servidores/este_pc/chaves_ssh.lua`, `lua/custom/servidores/executar_com_previa.lua`, `lua/custom/servidores/gerenciar_servidores.lua`, `lua/custom/servidores/painel_geral.lua`, `lua/custom/servidores/portas_e_rede_local.lua`, `lua/custom/servidores/publicar/containers_do_servidor.lua`, `lua/custom/servidores/publicar/init.lua`, `lua/custom/servidores/publicar/preparar_servidor.lua`, `lua/custom/servidores/servicos.lua`, `lua/custom/servidores/tuneis_ssh.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/sistema_operacional.lua`, `lua/custom/servidores/dados_salvos.lua`, `lua/custom/servidores/executar_com_previa.lua`, `lua/custom/servidores/monitor.lua`
- **Testes que citam:** `tests/bancos.lua`, `tests/escola.lua`, `tests/preparar.lua`, `tests/publicar.lua`, `tests/remoto.lua`, `tests/servidores.lua`
- **Funções públicas:**
  - `parse_route(text)`: saída do `ssh -G` → { host, port, proxy? } (proxy = o salto ou comando usado)
  - `route(server, cb)`: por onde o ssh vai até o servidor, segundo o ~/.ssh/config. Só lê a configuração, sem
  - `tunnel_bin()`: túnel da Central (~/.local/bin/tunel) que sabe levar o SSH de um servidor → caminho ou nil
  - `looks_blocked(stderr)`: a falha tem cara de rede que bloqueia SSH?
  - `ssh_error_hint(server, stderr, quick)`: Explica uma falha do ssh. `quick`: sem a checagem de rede (≈3 s), para
  - `edit_server(server, cb)`: Corrige o endereço/porta/usuário de um servidor salvo → cb(servidor atualizado)
  - `ensure_reachable(server, action, opts)`: Testa se o servidor responde na porta SSH antes de uma ação.
  - `use_tunnel(server, done)`: põe o servidor na lista do túnel da Central e liga o Tor; o comando mostra o que muda
  - `run(server, sh, cb)`: Roda `sh` (string de shell) local (server=nil) ou via ssh, sem interação.
  - `term(server, sh, title)`: Abre um terminal (interativo: senha do sudo, logs ao vivo, shell).

## `lua/custom/servidores/tuneis_ssh.lua`

SERVIDORES · TÚNEIS SSH: acessar uma porta do servidor como se fosse deste PC (ssh -L). Os túneis fecham ao sair do Neovim.

- **Quem usa:** `lua/custom/codigo/banco_de_dados.lua`, `lua/custom/rede/init.lua`, `lua/custom/servidores/gerenciar_servidores.lua`, `lua/custom/servidores/init.lua`, `lua/custom/servidores/painel_geral.lua`, `lua/custom/servidores/portas_e_rede_local.lua`, `lua/custom/servidores/publicar/containers_do_servidor.lua`, `lua/custom/servidores/seguranca/init.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/janela_de_lista.lua`, `lua/custom/servidores/dados_salvos.lua`, `lua/custom/servidores/gerenciar_servidores.lua`, `lua/custom/servidores/monitor.lua`, `lua/custom/servidores/publicar/bancos_do_servidor.lua`, `lua/custom/servidores/publicar/dados_de_publicacao.lua`, `lua/custom/servidores/ssh.lua`
- **Testes que citam:** `tests/codigo.lua`, `tests/escola.lua`, `tests/remoto.lua`, `tests/servidores.lua`
- **Funções públicas:**
  - `find(server_name, remote)`: túnel já aberto deste servidor para esta porta de lá → tunnel | nil
  - `free_port(port)`: 1ª porta livre deste PC a partir de `port` (dois servidores com o mesmo banco)
  - `tunnel_start(t, cb)`: Abre o túnel → cb(true) quando a porta local atende; cb(false) se ele não subiu
  - `tunnel_stop(t)`
  - `remote_port_hint(server_name)`: dica da porta remota: os bancos ligados na stack deste servidor
  - `tunnel_new(server, remote_port, cb)`: Pergunta os dados de um túnel novo (porta remota já conhecida é opcional)
  - `tunnels_view()`
