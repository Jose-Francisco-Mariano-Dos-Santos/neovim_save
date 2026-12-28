# Handoff para o Opus 5.6 — Red Team + estado da config

> Escrito pelo Opus 4.8 em 2026-12-28. **Propósito:** você (5.6) vai assumir a
> parte de **embelezar, organizar e categorizar**. Eu fiz a parte de *criar*
> (ferramentas, lógica, testes). Aqui está o que mexi e o que cada coisa faz,
> para você refinar sem reler tudo. Nada aqui é regra nova: é um mapa.

## 1. O que está pronto e testado (não quebrar)

Tudo passa em `tests/run.lua` (todas as áreas, Linux) e `stylua --check`. O painel
de red team abre, instala e roda. **Antes de refatorar, rode os testes** e, se
mexer no modelo de dados, veja `M.lint()` (abaixo).

## 2. O recurso novo: painel Red Team

Pedido do usuário: um "campo novo" com ferramentas de hacking para red team,
podendo puxar TUIs do GitHub, **desde que sem código malicioso que comprometa
o usuário**. Minha interpretação de segurança (mantê-la): **só projetos
conhecidos, instalados de fonte oficial** (gerenciador do sistema,
`go`/`cargo`/`pipx`/`npm` do endereço oficial, ou o instalador do próprio
projeto). Nada de clonar repositório aleatório. A tecla `g` abre o repositório
no GitHub para o usuário conferir o código. Isso NÃO é auditoria linha a linha —
deixei isso claro ao usuário.

### Arquivos novos
| Arquivo | O que é |
|---|---|
| `lua/custom/red_team/init.lua` | O módulo inteiro: dados + lógica + painel. ~56 ferramentas. |
| `lua/plugins/red_team.lua` | Atalho `<leader>H` (anexado ao snacks, como `plugins/rede.lua`). |
| `tests/red_team.lua` | 34 checagens; área `red_team` em `tests/run.lua`. |
| `docs/guias/19-red-team.md` | Guia do usuário (no índice `00-indice.md`). |

### Arquivos tocados
| Arquivo | Mudança |
|---|---|
| `lua/custom/base/inicializacao.lua` | Comando `:RedTeam [report]`. |
| `lua/custom/interface/atalhos/grupos.lua` | `H` entrou na seção "Projeto" de `M.sections["<leader>"]`. |
| `README.md` | Linha `<leader>H` na cola de atalhos. |
| `docs/ARQUITETURA.md` | Seção "Red Team" antes de "Engenharia reversa". |
| `tests/run.lua` | Área `red_team`. |

## 3. Como o módulo `red_team/init.lua` está organizado

Ordem no arquivo, de cima para baixo:

1. **`M.tools`** — mapa `id → spec`. Cada spec: `bin` (executável que diz se
   está instalado), `name`, `desc`, `repo` (`dono/projeto` no GitHub), `run`
   (como abrir: console interativo quando tem, senão `--help`), e métodos de
   instalação: `apt`/`brew`/`choco`/`go`/`cargo`/`pipx`/`npm`/`script`
   (instalador do projeto, `{linux=,mac=}`). Opcionais: `note`, e para pacote de
   dados `data=true`+`paths` (SecLists; detectado por pasta, não por executável).
2. **`M.sections`** — `{ título, { ids... } }`, **a ordem e as categorias da
   tela**. Toda ferramenta aparece em exatamente uma seção (o lint cobra).
3. **`METHODS` / `ORDER`** — como cada método vira comando e a preferência por
   sistema (win / mac / linux_apt / linux). `install_cmd` percorre `ORDER` e
   devolve `(cmd, needs)` — `needs` é a dependência (go, pipx...) para o painel
   avisar se faltar.
4. **`M.status(t)`** → `installed` | `missing` | `unsupported` (este = sem
   caminho de instalação no sistema atual; no Windows, "via WSL").
5. **`M.each(fn)`** — fonte única de iteração (fn recebe `section, tool, id`).
   `counts`, `report`, `render` e `lint` usam isto. **Se for reorganizar
   categorias, mexa só em `M.sections`** — o resto segue.
6. **`M.report()`** — relatório markdown (checklist por seção). `show_report()`
   mostra numa janela; `:RedTeam report` também.
7. **Painel `M.open()`** — usa `custom.base.janela_de_lista`. Teclas:
   `<CR>` abre/instala · `i` instala · `y` copia o comando · `g` repositório ·
   `R` relatório · `t` terminal · `r` atualiza · `?` ajuda.
8. **`M.lint()`** — valida o modelo (ids soltos, campos faltando, repo fora do
   formato). Devolve lista de problemas (vazia = ok). Use antes/depois de mexer.

## 4. Categorias atuais (ponto de partida para você reorganizar)

Reconhecimento · Web (varredura e crawling) · OSINT e vazamentos ·
Interceptação (proxy e pacotes) · Payloads e fuzzing · Senhas e cripto · Wi‑Fi ·
Exploração e Active Directory · Alvos e listas.

**Ideias que deixei para você (organizar/categorizar/embelezar):**
- As categorias cresceram desiguais ("Web" tem 14, "Payloads" tem 2). Talvez
  fundir/rebalancear, ou ordenar por fluxo de ataque (recon → acesso → pós).
- O painel é texto puro com sinais `✓ ○ ◌`. Combina com o visual JetBrains que
  você vai aplicar (cores em `interface/tema_jetbrains.lua`): os grupos
  `PainelSecao`, `DiagnosticOk/Warn` e `Comment` já pintam as linhas.
- Campos opcionais que eu **não** criei mas que ajudariam a categorizar/filtrar:
  `tags` (ex.: `root`, `gpu`, `wifi`, `ad`, `intrusivo`), nível de risco, e
  filtro por `/` no painel. O `janela_de_lista` não tem busca embutida ainda.
- `install_cmd` escolhe UM método; poderia oferecer alternativas (ex.: Kali tem
  metapacotes `kali-tools-*`). Hoje detecto `apt-get`, não "é Kali".

## 5. Pendências de contexto (fora do red team)

- **Commit/push:** a parte de red team + a **correção do CI** (ver abaixo) estão
  **sem commit** no ramo `docs-mapa`. O usuário manda commitar; sempre **sem
  `plugin/tunel.lua`** (fica fora do git).
- **Correção do CI (já feita, sem commit):** `tests/config_completa.lua` forçava
  carregar *todos* os plugins; num PC frio o `nvim-dap`/mason começava a instalar
  e **travava** → o job "Config completa" falhou no CI (Linux/macOS) da push
  anterior. Corrigi: agora carrega só os plugins próprios (`lua/plugins/*`),
  pulando dap/mason/lspconfig. Validado em instalação do zero.
- **A parte de aparência/otimização é sua.** O usuário disse explicitamente:
  "a parte de embelezar e organizar fica para o opus 5.6". Base já no repo:
  `tema_jetbrains.lua`, `paineis_ide.lua`, `abertura_rapida.lua`.

## 6. Convenções que segui (de `CLAUDE.md` e `docs/ARQUITETURA.md`)

- Módulo novo começa com comentário dizendo o que faz (o mapa sai dele).
- `require` direto do arquivo dono; telas por `base/janela_de_lista.lua`;
  diferenças de sistema só em `base/sistema_operacional.lua`.
- Tem de funcionar em Linux, macOS e Windows (no Windows, ferramentas sem
  `choco`/`cargo`/`pipx`/`npm` ficam como "via WSL").
- Ao mudar atalho/comportamento: atualizar `docs/guias/` e o README.
- Ao terminar: `scripts/mapa.lua`, `tests/run.lua`, `stylua --check`.
- Decisões importantes vão em `~/Documentos/ObsidianVault/Memoria/nvim-config.md`
  (já registrei red team e a correção do CI lá).
