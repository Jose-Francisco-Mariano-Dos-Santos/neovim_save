# Manual: cada ferramenta a fundo

[← Guias](../guias/00-indice.md)

Os [guias](../guias/00-indice.md) respondem "**como faço** isto?". Este manual responde
"**o que mais** esta ferramenta sabe fazer?". Cobre as que os painéis usam por baixo, com
os comandos, as receitas avançadas e o jeito de ler cada erro.

> [!TIP]
> Abra com `:Manual` ou `<leader>Um`. `:Manual gdb` + `Tab` completa a página, `<CR>`
> segue um link e `<C-o>` volta.

## Por onde começar

| Nível | Leia | Por quê |
|---|---|---|
| **1. Todo dia** | [Mover e editar](editor/01-mover-e-editar.md) → [Buscar](editor/03-buscar-e-trocar.md) → [Git](editor/04-git.md) → [Ler código](editor/05-ler-codigo.md) | rende em qualquer linguagem |
| **2. Quando algo falha** | [Depurador](codigo/01-depurador.md) → [Terminal](editor/06-terminal.md) → [Diagnóstico de rede](rede/01-diagnostico.md) → [systemd e logs](servidores/02-systemd-e-logs.md) | achar a causa em vez de tentar |
| **3. Pôr no ar** | [SSH](servidores/01-ssh.md) → [Docker](servidores/03-docker.md) → [Compose](servidores/04-compose.md) → [Caddy](servidores/06-caddy-e-https.md) → [Actions](servidores/07-github-actions.md) | do seu PC ao domínio com HTTPS |
| **4. Por baixo de tudo** | [Binário parado](reverso/01-binario-parado.md) → [gdb](reverso/02-gdb-e-gef.md) → [strace](reverso/03-strace-e-ltrace.md) → [Desempenho](codigo/03-desempenho.md) | entender a máquina |

## Como cada página é feita

| Parte | O que traz |
|---|---|
| nota azul no topo | para que serve e qual atalho do editor usa a ferramenta |
| tabelas de comandos | do uso diário para o avançado |
| receitas | um caso real, passo a passo |
| dica verde · aviso amarelo | o atalho que poupa tempo · o que pode dar prejuízo |
| tabela de erros | mensagem → causa |
| **Pratique** | exercícios curtos para marcar |

## As pastas

### Editor

| Página | Você aprende a |
|---|---|
| [Mover e editar](editor/01-mover-e-editar.md) | combinar verbo + objeto, andar por função, editar em coluna |
| [Registros, macros e repetição](editor/02-registros-e-macros.md) | repetir qualquer edição, `:g`, filtros do sistema |
| [Buscar e trocar](editor/03-buscar-e-trocar.md) | filtros da busca, ripgrep, mudar 20 arquivos de uma vez |
| [Git](editor/04-git.md) | commits por trecho, lazygit, `bisect`, recuperar o perdido |
| [Ler código](editor/05-ler-codigo.md) | definição, usos, tipos, um roteiro para projeto desconhecido |
| [Terminal e shell](editor/06-terminal.md) | juntar comandos, contar e somar, script que falha direito |

### Código

| Página | Você aprende a |
|---|---|
| [Depurador](codigo/01-depurador.md) | parar com condição, logpoint, *watchpoint*, subir na pilha |
| [CMake e testes](codigo/02-cmake-e-testes.md) | alvos, presets, dependências, CTest |
| [Desempenho](codigo/03-desempenho.md) | medir, `perf`, onde o ganho está |
| [Python](codigo/04-python.md) | ambientes, ruff, `pdb`, pytest |
| [Go e Rust](codigo/05-go-e-rust.md) | testes, corridas, erros do compilador |

### Reverso

| Página | Você aprende a |
|---|---|
| [Binário parado](reverso/01-binario-parado.md) | `readelf`, `nm`, `objdump`, `strings`, `patchelf` |
| [gdb e GEF](reverso/02-gdb-e-gef.md) | memória, condições, voltar no tempo, core dump |
| [strace e ltrace](reverso/03-strace-e-ltrace.md) | ver o que o programa pede, simular falhas |
| [valgrind](reverso/04-valgrind.md) | vazamentos, pico de memória, tempo, threads |
| [radare2 e Ghidra](reverso/05-radare2-e-ghidra.md) | navegar, renomear, alterar |

### Web

| Página | Você aprende a |
|---|---|
| [Requisições HTTP](web/01-http.md) | ambientes, login encadeado, curl, códigos de erro |
| [Navegador e npm](web/02-navegador-e-npm.md) | F12, depurar o Node, dependências |

### Bancos

| Página | Você aprende a |
|---|---|
| [PostgreSQL](bancos/01-postgresql.md) | `psql`, `EXPLAIN`, índices, travas, cópia |
| [MySQL e SQLite](bancos/02-mysql-e-sqlite.md) | as diferenças, SQL em cima de um CSV |
| [MongoDB e Redis](bancos/03-mongodb-e-redis.md) | agregação, filas, ranking, cache |

### Servidores

| Página | Você aprende a |
|---|---|
| [SSH](servidores/01-ssh.md) | `~/.ssh/config`, chaves, `rsync`, endurecer |
| [systemd e logs](servidores/02-systemd-e-logs.md) | criar serviço, agendar, ler o `journalctl` |
| [Docker](servidores/03-docker.md) | imagens pequenas, rede, por que ele morre |
| [Compose](servidores/04-compose.md) | saúde, perfis, produção |
| [Kubernetes](servidores/05-kubernetes.md) | `kubectl`, k9s, Helm, diagnóstico por estado |
| [Caddy e HTTPS](servidores/06-caddy-e-https.md) | domínio, certificado, front e API juntos |
| [GitHub Actions](servidores/07-github-actions.md) | testar a cada push, segredos, matriz |

### Rede

| Página | Você aprende a |
|---|---|
| [Diagnóstico](rede/01-diagnostico.md) | achar a camada que falha: `ss`, `ip`, `dig`, TLS |
| [Túneis](rede/02-tuneis.md) | `ssh -L/-R/-D`, cloudflared, chisel |
| [VPN, Tor e proxy](rede/03-vpn-e-tor.md) | WireGuard próprio, o que cada um esconde |

### Placas, Java e IA

| Página | Você aprende a |
|---|---|
| [PlatformIO](placas/01-platformio.md) | `platformio.ini`, ler um travamento do ESP32 |
| [Maven, Gradle e a JVM](java/01-maven-e-gradle.md) | conflito de versões, JVM travada |
| [Claude Code](ia/01-claude-code.md) | pedir bem, `CLAUDE.md`, automatizar |

### Blue Team

| Página | Você aprende a |
|---|---|
| [Auditar e endurecer](blue-team/01-auditar-e-endurecer.md) | medir e corrigir o PC, o SSH, o HTTPS e os binários |
| [Detectar invasão](blue-team/02-detectar-invasao.md) | achar arquivo alterado, malware e quem insiste na senha |
| [Vigiar a rede](blue-team/03-vigiar-a-rede.md) | ver quem usa a banda e escrever um alerta |
| [Logs e caça a ameaças](blue-team/04-logs-e-caca.md) | investigar com SQL, painel e regras Sigma |
| [Forense](blue-team/05-forense.md) | recuperar apagados, provar integridade, linha do tempo |
| [Análise de malware](blue-team/06-analise-de-malware.md) | olhar um arquivo suspeito sem executá-lo |
| [Código e dependências](blue-team/07-codigo-e-dependencias.md) | achar a falha no código, nas bibliotecas, na imagem e no CI |
| [Proteger segredos](blue-team/08-proteger-segredos.md) | cifrar, guardar `.env` no git, assinar, cofre de senhas |
| [Laboratório: casos completos](blue-team/09-laboratorio.md) | juntar as ferramentas: do problema à decisão, em seis casos |

### Red Team

Só contra o que é seu ou com autorização por escrito.

| Página | Você aprende a |
|---|---|
| [Portas e DNS](red-team/01-portas-e-dns.md) | listar máquinas, portas e nomes que existem |
| [Mapear um site](red-team/02-mapear-web.md) | ver quem responde, com que tecnologia e que páginas |
| [Descobrir conteúdo](red-team/03-descobrir-conteudo.md) | achar pastas, arquivos e parâmetros sem link |
| [Vulnerabilidades web](red-team/04-vulnerabilidades-web.md) | achar uma falha, confirmar e corrigir o código |
| [OSINT, segredos e nuvem](red-team/05-osint-segredos-e-nuvem.md) | procurar as suas chaves vazadas e buckets abertos |
| [Proxy e pacotes](red-team/06-proxy-e-pacotes.md) | ver o que um programa seu manda pela rede |
| [Wi-Fi](red-team/07-wifi.md) | por que a sua rede sem fio aguenta, ou não (só defesa) |
| [Senhas e wordlists](red-team/08-senhas-e-wordlists.md) | o que torna uma senha cara de quebrar |
| [Active Directory](red-team/09-active-directory.md) | o caminho até o administrador numa rede Windows (só defesa) |
| [Exploração](red-team/10-exploracao.md) | o papel no pentest, a detecção e o relatório (só defesa) |

## Tenho um problema

| Sintoma | Vá para |
|---|---|
| o programa cai | [gdb: programa que cai](reverso/02-gdb-e-gef.md#receita-programa-que-cai) |
| o programa trava sem erro | [strace: perguntas e respostas](reverso/03-strace-e-ltrace.md#perguntas-e-respostas) |
| usa memória demais | [massif](reverso/04-valgrind.md#massif-quem-usa-a-memória) |
| funcionava semana passada | [`git bisect`](editor/04-git.md#achar-o-commit-que-quebrou-git-bisect) |
| perdi um commit | [Consertos no git](editor/04-git.md#consertos-no-terminal) |
| a consulta está lenta | [`EXPLAIN`](bancos/01-postgresql.md#consulta-lenta-explain) |
| o SSH não entra | [Descobrir por quê](servidores/01-ssh.md#não-conecta-descobrir-por-quê) |
| o serviço não sobe | [Serviço não sobe](servidores/02-systemd-e-logs.md#serviço-não-sobe) |
| o container morre | [Docker: por onde ir](servidores/03-docker.md#não-funciona-por-onde-ir) |
| o pod não fica pronto | [Diagnóstico pelo estado](servidores/05-kubernetes.md#diagnóstico-pelo-estado) |
| o programa está lento | [Desempenho](codigo/03-desempenho.md#que-ferramenta-usar) |
| o certificado não sai | [Caddy: não funciona](servidores/06-caddy-e-https.md#não-funciona) |
| o CI falha e aqui passa | [GitHub Actions](servidores/07-github-actions.md#falhou-lá-e-passa-aqui) |
| o navegador recusa o certificado | [Certificado ou protocolo?](blue-team/01-auditar-e-endurecer.md#receita-certificado-ruim-ou-protocolo-ruim) |
| o ssh-audit acusa algoritmo fraco | [Corrigir sem se trancar](blue-team/01-auditar-e-endurecer.md#corrigir-sem-se-trancar-do-lado-de-fora) |
| apareceu um arquivo estranho | [AIDE e ClamAV](blue-team/02-detectar-invasao.md#receita-apareceu-um-arquivo-estranho) |
| a internet está lenta | [Quem usa a banda](blue-team/03-vigiar-a-rede.md#receita-quem-está-usando-a-minha-banda) |
| alguém insiste na tela de login | [Achar pelo log](blue-team/04-logs-e-caca.md#receita-achar-quem-tentou-adivinhar-a-senha) |
| apaguei um arquivo do pendrive | [Recuperar pela imagem](blue-team/05-forense.md#receita-o-contrato-que-sumiu-do-pendrive) |
| o meu site foi alterado | [O site amanheceu diferente](blue-team/09-laboratorio.md#caso-1-o-site-amanheceu-diferente) |
| o disco aparece vazio e pede para formatar | [A partição que sumiu](blue-team/09-laboratorio.md#caso-4-a-partição-que-sumiu) |
| recebi um documento com macro | [oletools](blue-team/06-analise-de-malware.md#oletools) |
| uma dependência tem falha conhecida | [OSV-Scanner](blue-team/07-codigo-e-dependencias.md#osv-scanner) |
| alguém saiu da equipe e conhece os segredos | [Trocar a chave](blue-team/08-proteger-segredos.md#receita-a-bia-saiu-da-equipe) |
| não sei o que está aberto na minha rede | [O servidor esquecido](red-team/01-portas-e-dns.md#receita-o-servidor-que-ninguém-lembrava) |
| a varredura diz que tudo existe | [A página de erro que mente](red-team/03-descobrir-conteudo.md#receita-a-página-de-erro-que-mente) |
| pus uma senha ou chave no git | [Achei um segredo: e agora?](red-team/05-osint-segredos-e-nuvem.md#achei-um-segredo-e-agora) |
| quero ver o que um programa envia | [Proxy e pacotes](red-team/06-proxy-e-pacotes.md#mitmproxy) |
| a senha fica guardada em MD5 | [Por que bcrypt vence o MD5](red-team/08-senhas-e-wordlists.md#receita-por-que-bcrypt-vence-o-md5) |
| a minha rede Wi-Fi é segura? | [Revisar o seu roteador](red-team/07-wifi.md#receita-de-defesa-revisar-o-seu-roteador) |
| vou autorizar um teste de intrusão | [Escopo e autorização](red-team/10-exploracao.md#antes-de-qualquer-teste-escopo-e-autorização) |
| não conecta | [A escada](rede/01-diagnostico.md#a-escada) |
| a API devolve erro | [Ler o código da resposta](web/01-http.md#ler-o-código-da-resposta) |
| a placa reinicia sozinha | [Travamento do ESP32](placas/01-platformio.md#ler-um-travamento-do-esp32) |
