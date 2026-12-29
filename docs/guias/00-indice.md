# Guias: como fazer as coisas nesta config

Estes guias são **por objetivo** ("quero publicar um site", "quero entender um
binário"), não por atalho. Cada um traz o que você precisa instalado, o caminho
completo do zero ao resultado com exemplos, os problemas comuns e ideias para
transformar o resultado em algo que dá para **mostrar**.

Dá para ler aqui no GitHub antes de instalar, ou dentro do Neovim com `:Guias`,
`<leader>Ug` ou `h` na tela inicial. Para o uso completo de cada ferramenta (gdb, git, SSH,
Docker, PostgreSQL…), veja o **[Manual](../manual/00-indice.md)** (`:Manual`, `<leader>Um`).
A vitrine e a cola de atalhos ficam no [README](../../README.md).

## Como ler estes guias

| Tecla | O que faz |
|---|---|
| `<CR>` em cima de um link | abre o guia ou a seção |
| `<C-o>` | volta para onde estava |
| `<leader>um` | liga/desliga o markdown desenhado (tabelas, títulos) |
| `<leader>Ug` ou `h` na tela inicial | abre este índice |

> [!TIP]
> **Tecla líder = Espaço.** `<leader>rr` é: Espaço, `r`, `r`. Na dúvida, aperte
> Espaço e **espere**: o painel mostra o que existe a partir dali.

Quase todo guia tem a mesma forma: **Você vai precisar / No fim você sabe** → atalhos →
receitas passo a passo → problemas comuns → ideias para mostrar → as páginas do
manual sobre o assunto → links para o anterior e o próximo.

## Por onde começar

| Se você… | Leia nesta ordem |
|---|---|
| acabou de instalar | [Instalação](15-instalacao-e-manutencao.md) → [Primeiros passos](01-primeiros-passos.md) → [Projetos](02-projetos.md) |
| quer fazer back-end e pôr no ar | [Projetos](02-projetos.md) → [Bancos de dados](10-bancos-de-dados.md) → [Web e APIs](05-web-e-apis.md) → [Publicar](06-publicar.md) → [Gerenciar](07-gerenciar.md) |
| precisa publicar numa rede que bloqueia tudo | [Publicar](06-publicar.md) → [Independência de rede](18-independencia-de-rede.md) |
| quer entender a máquina por baixo | [C e C++](03-cpp.md) → [Analisar programas](04-analisar-programas.md) → [IA e estudo](08-ia-e-estudo.md) (curso de assembly ou C++) |
| quer front-end | [Web e APIs](05-web-e-apis.md) → [Templates](14-templates-e-snippets.md) → [Publicar](06-publicar.md) |
| gosta de hardware | [Placas](11-placas.md) → [Web e APIs](05-web-e-apis.md) → [Ideias de projetos](09-ideias-de-projetos.md#estação-de-sensores-com-painel) |
| trabalha com Java | [Java e Spring](12-java-spring.md) → [Bancos de dados](10-bancos-de-dados.md) → [Docker e Kubernetes](13-docker-e-kubernetes.md) |
| algo quebrou | [Quando algo dá errado](17-quando-algo-da-errado.md) |

## Quero…

| Objetivo | Guia |
|---|---|
| Me localizar: atalhos, tela inicial, janelas, o que a tela mostra | [Primeiros passos](01-primeiros-passos.md) |
| Criar um projeto, rodar, testar, depurar, refatorar | [Projetos: criar, rodar e testar](02-projetos.md) |
| Programar em C/C++, CMake, programação competitiva, jogos | [C e C++](03-cpp.md) |
| Entender o que um programa faz por dentro (binário, memória, chamadas) | [Analisar programas](04-analisar-programas.md) |
| Testar a segurança de um alvo que você pode atacar (recon, web, senhas, Wi‑Fi) | [Red Team](19-red-team.md) |
| Defender: auditar o PC, vigiar a rede, investigar, achar falhas no meu código | [Blue Team](20-blue-team.md) |
| Fazer um site ou uma API e ver no navegador/celular | [Web e APIs](05-web-e-apis.md) |
| Colocar algo na internet (link temporário ou servidor fixo) | [Publicar](06-publicar.md) |
| Cuidar do que já está no ar: logs, banco, monitor, segurança | [Gerenciar servidores e apps](07-gerenciar.md) |
| Pôr algo no ar de **qualquer** rede, trocar o IP (proxy, VPN, Tor, hotspot) | [Independência de rede](18-independencia-de-rede.md) |
| Usar o Claude no código e estudar um assunto do zero | [IA e estudo](08-ia-e-estudo.md) |
| Ideias de projetos para portfólio que juntam tudo isso | [Ideias de projetos](09-ideias-de-projetos.md) |
| Criar um banco, ligar ao projeto, criar as tabelas e rodar SQL | [Bancos de dados](10-bancos-de-dados.md) |
| Programar ESP32, Arduino, Raspberry Pi Pico | [Placas](11-placas.md) |
| Java, Maven, Gradle e Spring | [Java e Spring](12-java-spring.md) |
| Dockerfile, compose, Kubernetes local, liberar disco | [Docker e Kubernetes](13-docker-e-kubernetes.md) |
| Escolher um template, criar o meu, criar snippets | [Templates e snippets](14-templates-e-snippets.md) |
| Instalar numa máquina nova, DevCheck, levar meus dados | [Instalação e manutenção](15-instalacao-e-manutencao.md) |
| Mudar ou desfazer algo da config, testes, desempenho | [Personalizar e por dentro](16-personalizar-e-por-dentro.md) |
| Resolver um erro | [Quando algo dá errado](17-quando-algo-da-errado.md) |

## Os painéis que valem decorar

Quase tudo começa num destes. Cada painel mostra as próprias teclas.

| Atalho | Painel | Para quê |
|---|---|---|
| `<leader>r` | Projeto | rodar, compilar, testar, argumentos, entrada |
| `<leader>B` | Engenharia reversa | analisar um binário parado ou rodando |
| `<leader>H` / `<leader>A` | Red Team / Blue Team | ferramentas de ataque e de defesa: abrir e instalar |
| `<leader>ks` | Servidores | o que existe, o que está no ar, o que este PC mostra na rede |
| `<leader>kw` | Publicar | deploy do projeto atual num servidor |
| `<leader>kz` | Segurança | tudo que este PC está expondo, com prazo |
| `<leader>kis` | Saída | por onde esta máquina sai (IP, VPN/Tor/proxy) e teste de vazamento |
| `<leader>Dd` | Bancos do projeto | abrir um banco na tela dele, rodar SQL |
| `:DevCheck` | Dependências | o que falta instalar e como (instala sozinho) |
| `:Espaco` | Espaço em disco | o que ocupa mais, e remover com segurança |

## Os grupos de atalho

| Prefixo | Assunto | Guia |
|---|---|---|
| `<leader>r` | executar, compilar, testar | [Projetos](02-projetos.md) |
| `<leader>c` · `<leader>cx` | código (LSP, C++) · refatorar | [Primeiros passos](01-primeiros-passos.md#ler-e-mudar-código), [Projetos](02-projetos.md#refatorar-e-print-debug) |
| `<leader>m` | CMake | [C e C++](03-cpp.md#projetos-cmake) |
| `<leader>B` | engenharia reversa | [Analisar programas](04-analisar-programas.md) |
| `<leader>W` · `<leader>R` | web (Live Server) · requisições HTTP | [Web e APIs](05-web-e-apis.md) |
| `<leader>k` | servidores, rede, publicar, cloud | [Publicar](06-publicar.md), [Gerenciar](07-gerenciar.md), [Docker](13-docker-e-kubernetes.md) |
| `<leader>ki` | internet livre e anonimato (proxy, VPN, Tor, hotspot, chisel) | [Independência de rede](18-independencia-de-rede.md) |
| `<leader>kk` · `<leader>kd` | Kubernetes · Docker | [Docker e Kubernetes](13-docker-e-kubernetes.md) |
| `<leader>a` | IA (Claude) | [IA e estudo](08-ia-e-estudo.md) |
| `<leader>D` | bancos de dados | [Bancos de dados](10-bancos-de-dados.md) |
| `<leader>E` | placas (ESP32, Arduino) | [Placas](11-placas.md) |
| `<leader>j` | Java/Spring | [Java e Spring](12-java-spring.md) |
| `<leader>T` | templates e snippets | [Templates e snippets](14-templates-e-snippets.md) |
| `<leader>U` | úteis (compactar, enviar, guias) | [Primeiros passos](01-primeiros-passos.md#ferramentas-rápidas-o-grupo-úteis) |
| `<leader>H` · `<leader>A` | ferramentas de ataque · de defesa | [Red Team](19-red-team.md), [Blue Team](20-blue-team.md) |
| `<leader>i` | painéis de IDE | [Primeiros passos](01-primeiros-passos.md#o-que-a-tela-mostra) |
| `<leader>d` · `<leader>t` | depurar · testes | [Projetos](02-projetos.md#depurar) |
| `<leader>s` · `<leader>f` · `<leader>x` | pesquisar · arquivos · erros e avisos | [Primeiros passos](01-primeiros-passos.md#andar-pelos-arquivos) |
| `<leader>g` · `<leader>u` · `<leader>w` · `<leader><tab>` | git · liga/desliga · janelas · abas | [Primeiros passos](01-primeiros-passos.md#janelas-abas-e-terminal) |

## Os comandos

| Comando | Faz | Guia |
|---|---|---|
| `:Guias [arquivo]` | abre estes guias | |
| `:Manual [assunto/página]` | cada ferramenta a fundo (`<leader>Um`) | [Manual](../manual/00-indice.md) |
| `:DevCheck` | dependências do sistema | [Instalação](15-instalacao-e-manutencao.md#devcheck-o-que-falta-instalar) |
| `:Ferramentas` | servidor, formatador e linter de cada linguagem | [Instalação](15-instalacao-e-manutencao.md#servidores-formatadores-e-linters-ferramentas) |
| `:Espaco` | espaço em disco | [Docker](13-docker-e-kubernetes.md#liberar-espaço-em-disco-espaco) |
| `:Projeto` | painel do projeto (`<leader>r`) | [Projetos](02-projetos.md) |
| `:Reverso [arquivo]` | engenharia reversa (`<leader>B`) | [Analisar programas](04-analisar-programas.md) |
| `:RedTeam`, `:BlueTeam` | ferramentas de ataque (`<leader>H`) e de defesa (`<leader>A`) | [Red Team](19-red-team.md) · [Blue Team](20-blue-team.md) |
| `:Esp <subcomando>` | placas (`<leader>E`) | [Placas](11-placas.md#os-atalhos) |
| `:Template`, `:TemplateApply`, `:TemplateExport` | templates | [Templates](14-templates-e-snippets.md) |
| `:SnippetNew`, `:Snippets` | snippets | [Templates](14-templates-e-snippets.md#snippets) |
| `:Aprender [assunto]` | curso com o Claude como professor | [IA e estudo](08-ia-e-estudo.md#aprender-um-assunto-do-zero) |
| `:LiveServer`, `:LiveServerOpen`, `:LiveServerRede` | Live Server | [Web e APIs](05-web-e-apis.md) |
| `:Requests`, `:RequestsFromRoutes` | coleções `.http` | [Web e APIs](05-web-e-apis.md#apis-testar-sem-sair-do-editor) |
| `:Servers [seção]` | servidores e rede | [Gerenciar](07-gerenciar.md) |
| `:Rede [seção]` | internet livre: proxy, VPN, Tor, hotspot, chisel, publicar | [Independência de rede](18-independencia-de-rede.md) |
| `:Kubectl`, `:Kubectx`, `:Kubens` | Kubernetes | [Docker e Kubernetes](13-docker-e-kubernetes.md) |
