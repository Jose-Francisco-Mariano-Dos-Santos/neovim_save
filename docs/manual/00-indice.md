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
| não conecta | [A escada](rede/01-diagnostico.md#a-escada) |
| a API devolve erro | [Ler o código da resposta](web/01-http.md#ler-o-código-da-resposta) |
| a placa reinicia sozinha | [Travamento do ESP32](placas/01-platformio.md#ler-um-travamento-do-esp32) |

As ferramentas de [Red Team](../guias/19-red-team.md) e
[Blue Team](../guias/20-blue-team.md) ainda não têm páginas aqui: por enquanto, veja os guias.
