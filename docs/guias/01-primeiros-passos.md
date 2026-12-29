# Primeiros passos

[← Índice](00-indice.md)

> [!NOTE]
> **Você vai precisar:** a config instalada e aberta uma vez ([Instalação](15-instalacao-e-manutencao.md)).
> **No fim você sabe:** achar qualquer atalho sem decorar, usar a tela inicial, andar
> pelos arquivos, ler e mudar código, e o que cada parte da tela está mostrando.

## A tecla líder

Quase todo atalho desta config começa com a **tecla líder**, que é o **Espaço**.
Nos guias ela aparece como `<leader>`:

| Escrito | Você aperta |
|---|---|
| `<leader>rr` | Espaço, `r`, `r` (um de cada vez, sem segurar) |
| `<leader>kw` | Espaço, `k`, `w` |
| `<C-o>` | Ctrl + `o` (junto) |
| `<CR>` | Enter |
| `]d` | `]` e depois `d` |

## Descobrir atalhos sem decorar

1. Aperte **Espaço** e espere meio segundo: aparece o painel de atalhos com os grupos.
2. Aperte a letra do grupo (ex.: `k`) e espere de novo: aparecem as ações.
3. Procurar por nome: `<leader>sk` lista **todos** os atalhos; digite parte do
   que quer fazer ("deploy", "porta", "assembly").
4. `<leader>?` mostra só os atalhos que valem **no arquivo atual** (ex.: os de Java
   num `.java`).
5. Num painel (`<leader>r`, `<leader>B`, `<leader>ks`…), o rodapé mostra as teclas
   daquela tela. `?` costuma abrir a ajuda.

**Como o painel de atalhos é desenhado:** painel largo embaixo, várias colunas; os
**grupos vêm primeiro** (com `+` e ícone colorido) e depois os atalhos soltos. O
título mostra o caminho já digitado (`󱁐 » +Código`). Os rótulos estão em português;
o texto original continua valendo na busca do `<leader>sk`. Atalhos de liga/desliga
aparecem como "Ligar …" / "Desligar …" (ex.: `<leader>uw` = Ligar Quebra de Linha).

### Os grupos

| Tecla | Grupo | Tecla | Grupo |
|---|---|---|---|
| `<leader>a` | IA (Claude) | `<leader>m` | CMake |
| `<leader>b` | buffers (arquivos abertos) | `<leader>q` | sair / sessão |
| `<leader>B` | engenharia reversa | `<leader>r` | painel do projeto (executar, compilar, testar) |
| `<leader>c` | código (LSP, C++) | `<leader>R` | requisições HTTP |
| `<leader>cx` | refatorar | `<leader>s` | pesquisar |
| `<leader>d` | depurar | `<leader>t` | testes |
| `<leader>D` | bancos de dados | `<leader>T` | templates e snippets |
| `<leader>E` | placas (ESP32, Arduino…) | `<leader>u` | interface (liga/desliga) |
| `<leader>f` | arquivos | `<leader>U` | úteis (compactar, enviar, guias) |
| `<leader>g` | git | `<leader>w` | janelas |
| `<leader>j` | Java (só em `.java`) | `<leader>W` | web (Live Server) |
| `<leader>k` | servidores, rede, publicar, cloud | `<leader>x` | erros e avisos (diagnósticos) |
| `<leader><tab>` | abas | `<leader>i` | painéis de IDE (executar, git, terminal…) |
| `<leader>H` | Red Team (abre direto) | `<leader>A` | Blue Team (abre direto) |

Alguns grupos só aparecem quando fazem sentido: `<leader>m` com `cmake` instalado,
`<leader>j` em arquivos `.java` com `java` instalado.

O `<leader>k` tem **subgrupos**: `<leader>ki` (internet livre: proxy, VPN, Tor,
hotspot — [Independência de rede](18-independencia-de-rede.md)), `<leader>kk`
(Kubernetes) e `<leader>kd` (Docker). Como sempre, aperte o prefixo e espere para
ver o que há dentro.

## Tela inicial

Aparece ao abrir o Neovim sem arquivo (`nvim`). Mostra a situação do projeto e da
máquina em dois painéis lado a lado (em janela estreita, um embaixo do outro):

| Seção | Mostra |
|---|---|
| **Projeto** | pasta e tipo (CMake, Node, Python, Rust, Docker…); ramo do git com arquivos modificados, novos e preparados; último commit (hash, idade, mensagem); se o remoto está em dia ou quantos commits há a receber/enviar |
| **Menu** | as teclas da tabela abaixo |
| **Recentes** | últimos 5 arquivos (`1`–`5`) |
| **Projetos** | últimos 4 projetos (`6`–`9`) |
| **Máquina** | memória e disco com barra; IP local; portas que **outros aparelhos alcançam**; containers Docker rodando |

Amarelo só aparece no que pede atenção: memória abaixo de 15% livre, disco abaixo
de 10%, commits a receber. **Bateria** só aparece fora da tomada. O estado do
remoto é o do último `fetch`/`pull` (a tela não acessa a rede).

| Tecla | Faz | Tecla | Faz |
|---|---|---|---|
| `f` | buscar arquivo | `g` | buscar texto |
| `r` | arquivos recentes | `p` | projetos |
| `n` | arquivo novo | `t` | novo a partir de template |
| `s` | servidores e rede | `d` | DevCheck (dependências) |
| `c` | arquivos da configuração | `h` | estes guias |
| `x` | extras do LazyVim | `l` | Lazy (plugins) |
| `q` | sair | `1`…`9` | abrir um recente / projeto |

## Andar pelos arquivos

| Atalho | Faz |
|---|---|
| `<leader><space>` ou `<leader>ff` | achar arquivo pelo nome |
| `<leader>/` | achar texto em todo o projeto |
| `<leader>e` | explorador de arquivos (lateral) |
| `<leader>,` | trocar entre arquivos abertos |
| `<leader>fc` | arquivos desta configuração |
| `<leader>sr` | buscar e substituir no projeto |
| `<C-o>` / `<C-i>` | voltar / avançar no histórico de saltos |

**Buscar e substituir no projeto (`<leader>sr`):** você digita o texto e o
substituto; a busca (ripgrep) junta os lugares numa lista e cada troca é
**confirmada uma a uma** (`y` troca, `n` pula, `a` troca todas, `q` para). No texto novo, `&` e `~` são
texto comum; `\1`, `\2` são os grupos da busca.

**Busca dentro do arquivo:** `/texto` e `Enter`; `n`/`N` vão para o próximo/anterior
e `*` busca a palavra sob o cursor. Uma etiqueta `3/10` aparece **em cima do
resultado** dizendo qual é. `Esc` limpa o realce.

## Janelas, abas e terminal

| Atalho | Faz |
|---|---|
| `<C-h>` `<C-j>` `<C-k>` `<C-l>` | ir para a janela da esquerda, de baixo, de cima, da direita |
| `<leader>w` | grupo de janelas: dividir, fechar, igualar |
| `<leader><tab>` | grupo de abas (os guias, por exemplo, abrem numa aba) |
| `<leader>b` | grupo de buffers: fechar o atual, fechar os outros |
| `Esc` `Esc` | **sair do modo terminal** e voltar a usar os atalhos |
| `<leader>n` | histórico de avisos (o que apareceu no canto e sumiu) |

> [!TIP]
> **Atalhos pararam de funcionar depois de rodar um programa?** O terminal de baixo
> ficou com o teclado, porque o programa ainda está rodando (talvez esperando você
> digitar algo). `Esc` `Esc` devolve o teclado para o editor. Quando o programa
> termina, o foco volta sozinho.

## Ler e mudar código

| Atalho | Faz |
|---|---|
| `gd` | ir para a definição |
| `gr` | onde é usado |
| `K` | documentação do que está sob o cursor |
| `<leader>ca` | ações de código (importar, corrigir, gerar) |
| `<leader>cr` | renomear em todo o projeto |
| `<leader>cf` | formatar (também acontece ao salvar) |
| `<leader>cs` | símbolos do arquivo (funções, classes) numa lista |
| `]d` / `[d` | próximo / anterior erro ou aviso |
| `<leader>xx` / `<leader>xX` | lista de erros do arquivo / do projeto |

### Que linguagens ligam sozinhas

Sempre ligados: C/C++ (clangd), CMake, JavaScript/TypeScript, HTML, CSS, Angular, Svelte,
Tailwind, JSON, YAML, TOML, SQL, Lua, Shell, depurador, testes e o Claude.

Estes só ligam **se o programa existir no seu sistema** (assim o Neovim não carrega
o que você não usa). Python, Rust, Zig, R e Julia seguem a mesma ideia: a ferramenta é
instalada quando a linguagem existe no PC ou quando você abre um arquivo dela.

| Linguagem | Liga quando existe |
|---|---|
| Java (jdtls, Spring Boot tools) | `java` |
| Go (gopls, delve) | `go` |
| PHP / Laravel (Blade) | `php` |
| Docker | `docker` ou `podman` |
| Helm | `helm` |
| Terraform / OpenTofu | `terraform` ou `tofu` |

Exemplo: instalou o JDK hoje? Na próxima vez que abrir o Neovim, o suporte a Java aparece.

### Formatação

`<leader>cf` (e ao salvar) usa o formatador preferido de cada linguagem. O que não
estiver instalado é ignorado, sem erro. Se o projeto tiver o dele (`biome.json`, Pint do
Laravel), vale o do projeto.

`:Ferramentas` mostra, por linguagem, o servidor (LSP), o formatador e o linter em uso, as
reservas e o que falta ([detalhes](15-instalacao-e-manutencao.md#servidores-formatadores-e-linters-ferramentas)).

C e C++ seguem o `.clang-format` da pasta do projeto (sem ele, estilo LLVM).
Modelos prontos: `<leader>Tn` → categoria `formato/` (`.clang-format` LLVM, Allman
de 4 espaços ou Google; `.editorconfig`; `rustfmt.toml`; `ruff.toml`).

## O que a tela mostra

**Barra de status (embaixo)**, além de modo, ramo do git, erros, caminho e posição:

| Aparece | Significa |
|---|---|
| `󰒋 clangd, …` | servidores de linguagem ativos neste arquivo (some em janela estreita) |
| `󱌢 app · Debug` | alvo e tipo de build do CMake |
| `󰖟 5500` | Live Server ligado nessa porta |
| `󰒍 2 fora` | o monitor de servidores achou 2 endereços fora do ar |

**Aparência:** as cores da interface escura das IDEs da JetBrains, abas com traço
azul na ativa, barra de status plana com o caminho (`projeto › pasta › arquivo › função`)
e, à direita, posição, fim de linha, codificação e recuo. `<leader>uB` troca entre fundo
sólido e **transparente** (usa o fundo do terminal) e lembra a escolha; `<leader>uC`
experimenta outros temas.

**Painéis como numa IDE:** a mesma tecla abre e fecha.

| Tecla | Ou | Painel |
|---|---|---|
| `Alt+1` | `<leader>ip` | projeto (arquivos), à esquerda |
| `Alt+4` | `<leader>ir` | executar |
| `Alt+5` | `<leader>id` | depurar |
| `Alt+6` | `<leader>ix` | problemas, embaixo |
| `Alt+7` | `<leader>is` | estrutura do arquivo, à direita |
| `Alt+9` | `<leader>ig` | git (lazygit) |
| `Alt+F12` | `<leader>it` | terminal, embaixo |

Se `Alt+número` trocar a aba do **terminal** (o do XFCE faz isso), use `<leader>i` ou
desligue esse atalho nas preferências dele. No **macOS**, `Alt` é a tecla Option: ligue
"Option como Meta/Esc+" nas preferências do terminal (iTerm2, Terminal, Ghostty), ou use
`<leader>i`, que funciona em qualquer sistema.

**Markdown desenhado:** arquivos `.md` (como este) aparecem com tabelas de borda,
títulos destacados e checkboxes. A linha do cursor mostra o texto cru para editar.
`<leader>um` liga/desliga.

**Tabelas em comentários:** em qualquer linguagem, uma tabela markdown num
comentário aparece desenhada:

```c
// | Entrada | Saída |
// |---|---:|
// | 3 | 9 |
```

Precisa da linha `|---|` (`---:` alinha à direita, `:---:` centraliza). Com o cursor
dentro, volta ao texto cru.

**Links:** com o cursor num link, `<CR>` ou `gf` (em `.md`) e `gx` (em qualquer
arquivo, inclusive em comentários) seguem links para um título do mesmo arquivo
(`#secao`), para outro arquivo (`outro.md#secao`), para uma linha (`main.cpp#L42`
ou `main.cpp:42`), pastas e URLs. `<C-o>` volta.

## Ferramentas rápidas: o grupo Úteis

| Atalho | Faz | Exemplo |
|---|---|---|
| `<leader>Ux` | roda um comando de shell na pasta do arquivo, em segundo plano, e avisa quando termina | `npm audit`, `make clean` |
| `<leader>Uv` | confere se uma dependência existe | `bin:git`, `npm:axios`, `pip:requests`, `cargo:ripgrep`, `apt:curl`, `plugin:snacks.nvim` |
| `<leader>Ucz` | compacta o arquivo/pasta atual em `.zip` (sem `zip` instalado, usa o `tar`) | mandar um trabalho por e-mail |
| `<leader>Ucg` | compacta em `.tar.gz` | levar para um servidor Linux |
| `<leader>Ud` | descompacta | abrir um `.zip` baixado |
| `<leader>Ue` | envia para outro lugar: `usuario@host:/caminho/` usa `scp`; caminho local usa `cp` | `ubuntu@1.2.3.4:~/backup/` |
| `<leader>Ug` | abre estes guias | |
| `<leader>Um` | abre o [Manual](../manual/00-indice.md): cada ferramenta a fundo | |

## Plugins que esta config desligou (e o que usar no lugar)

| Desligado | Use |
|---|---|
| trouble.nvim | `<leader>xx` / `<leader>xX` (lista de erros) |
| grug-far.nvim | `<leader>sr` (buscar e substituir) |
| flash.nvim | busca normal `/` e `f`/`t` |
| cmake-tools.nvim | `<leader>m` (CMake próprio, em [C e C++](03-cpp.md#projetos-cmake)) |
| mini.ai | objetos de texto normais + tree-sitter |
| treesitter-context | o caminho (classe › função) na barra |
| vim-dadbod e companhia | `<leader>D` ([Bancos de dados](10-bancos-de-dados.md)) |
| todo-comments, persistence (sessões), catppuccin | nada (o tema é o tokyonight com as cores do JetBrains) |

Para religar qualquer um: [Personalizar](16-personalizar-e-por-dentro.md#desfazer-ou-mudar-cada-personalização).

## Quando falta um programa

Se um atalho reclamar que falta algo (`clangd`, `docker`, `strace`…), rode
`:DevCheck` (ou `d` na tela inicial). Ele mostra cada ferramenta com ✓/✗, para que
serve, e instala o que falta com `i` (Linux, macOS e Windows). Detalhes em
[Instalação e manutenção](15-instalacao-e-manutencao.md#devcheck-o-que-falta-instalar).

## Pratique: 10 minutos de reconhecimento

1. Abra `nvim` sem arquivo e leia a seção **Máquina** da tela inicial.
2. `h` → este guia. Siga o link [Projetos](02-projetos.md) com `<CR>` e volte com `<C-o>`.
3. Aperte Espaço e espere. Depois `k` e espere: leia o que existe em servidores.
4. `<leader>sk` e digite "assembly": descubra qual atalho mostra o assembly.
5. `<leader>ff`, abra um arquivo de código seu, ponha o cursor numa função e aperte `K` e depois `gd`.
6. `<leader>n`: veja os avisos que apareceram até agora.

## Uma rotina que funciona

1. `h` na tela inicial → escolha o guia do que vai fazer.
2. Abra o projeto (`p`) ou crie um (`t`) — veja [Projetos](02-projetos.md).
3. `<leader>r` para rodar e testar enquanto escreve.
4. `<leader>gg` para revisar e commitar (lazygit).
5. Quer mostrar? [Web e APIs](05-web-e-apis.md#mostrar-no-celular) (rede local)
   ou [Publicar](06-publicar.md) (internet).

> [!TIP]
> **A fundo, no manual:** [Mover e editar](../manual/editor/01-mover-e-editar.md) · [Registros e macros](../manual/editor/02-registros-e-macros.md) · [Buscar e trocar](../manual/editor/03-buscar-e-trocar.md) · [Ler código](../manual/editor/05-ler-codigo.md) · [Terminal e shell](../manual/editor/06-terminal.md)

---

[Índice](00-indice.md) · [Próximo: Projetos →](02-projetos.md)
