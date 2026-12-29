# Git: do trecho ao histórico

[← Manual](../00-indice.md) · Guia: [Primeiros passos](../../guias/01-primeiros-passos.md)

> [!NOTE]
> Três ferramentas, três tamanhos: **gitsigns** (o trecho que você está editando),
> **lazygit** (commits e ramos) e o **git** no terminal (consertos e investigação).

## No código: trechos alterados

| Atalho | Faz |
|---|---|
| `]h` / `[h` | próximo / anterior trecho |
| `<leader>ghp` | vê o antes ali mesmo |
| `<leader>ghs` | prepara (*stage*) só este trecho (ou a seleção) |
| `<leader>ghr` | **desfaz** o trecho, volta ao que está no git |
| `<leader>ghS` / `<leader>ghR` | prepara / desfaz o arquivo todo |
| `<leader>ghb` | quem escreveu esta linha, com a mensagem do commit |
| `<leader>ghd` | o arquivo lado a lado com a versão do git |
| `ih` | o trecho como objeto: `vih` seleciona, `yih` copia |

> [!TIP]
> Fez duas coisas no mesmo arquivo? Prepare os trechos de uma (`<leader>ghs`), faça o
> commit, depois os da outra. Dois commits limpos sem refazer nada.

## Investigar

| Atalho | Mostra |
|---|---|
| `<leader>gl` | histórico do projeto |
| `<leader>gf` | histórico **deste arquivo** |
| `<leader>gb` | histórico **desta linha** |
| `<leader>gs` | arquivos modificados |
| `<leader>gd` | todos os trechos alterados |
| `<leader>gB` | abre este ponto no GitHub · `<leader>gY` copia o endereço |

## lazygit: `<leader>gg`

| Tecla | Faz |
|---|---|
| `1` … `5` | vai para o painel: status, arquivos, ramos, commits, stash |
| `espaço` | prepara / tira o arquivo · num ramo, muda para ele |
| `Enter` | entra no arquivo para preparar **linha por linha** |
| `a` | prepara tudo |
| `c` | commit · `A` acrescenta ao último commit |
| `P` / `p` | envia / recebe |
| `d` | descarta (pergunta) |
| `s` | guarda no stash |
| `z` | **desfaz** a última ação do git |
| `?` | teclas do painel atual · `q` sai |

**No painel de commits (`4`):**

| Tecla | Faz |
|---|---|
| `r` | reescreve a mensagem |
| `s` | junta com o de baixo (*squash*) · `f` junta e joga a mensagem fora |
| `<C-j>` / `<C-k>` | move o commit |
| `C` / `V` | copia / cola commits (cherry-pick) |
| `t` | cria um commit que desfaz este (*revert*) |
| `g` | volta o ramo para este ponto (*reset*) |

> [!WARNING]
> `r`, `s`, `f` e mover commits **reescrevem o histórico**. Só faça no que ainda não
> foi enviado, ou num ramo que é só seu.

## Consertos no terminal

| Aconteceu | Comando |
|---|---|
| errei a mensagem do último commit | `git commit --amend` |
| esqueci um arquivo no último commit | `git add arq && git commit --amend --no-edit` |
| desfazer o commit e manter as mudanças | `git reset --soft HEAD~1` |
| tirar um arquivo do preparo | `git restore --staged arq` |
| trazer um arquivo de outro ramo | `git restore --source=main -- arq` |
| fiz o commit no ramo errado | `git switch certo && git cherry-pick <hash>`, depois tire do errado |
| apaguei um ramo ou fiz um reset ruim | `git reflog` acha o hash; `git switch -c salvo <hash>` |
| desfazer algo já enviado | `git revert <hash>` |

O `reflog` guarda por onde o `HEAD` passou: por padrão 90 dias, ou 30 para commits que
não estão mais em nenhum ramo. Quase nada que recebeu commit se perde na hora.

## Investigação avançada

| Pergunta | Comando |
|---|---|
| quando este texto entrou ou saiu? | `git log -S 'textoExato' --oneline` |
| como esta função mudou? | `git log -L :nomeDaFuncao:arquivo.c` |
| o que há no meu ramo e não na main? | `git log --oneline main..HEAD` |
| o que o ramo mudou desde que saiu da main? | `git diff main...HEAD` |
| quem mexeu aqui, ignorando espaço? | `git blame -w -C arquivo` |

### Achar o commit que quebrou: `git bisect`

```sh
git bisect start
git bisect bad                  # aqui está quebrado
git bisect good v1.2            # aqui funcionava
git bisect run ./testa.sh       # o git testa sozinho, dividindo ao meio
git bisect reset                # volta para onde estava
```

O script deve sair com `0` quando está bom e `1` quando está ruim (`125` pula o
commit). Em 1000 commits são cerca de 10 testes.

### Duas pastas, dois ramos: `git worktree`

```sh
git worktree add ../projeto-conserto main   # outra pasta, mesmo repositório
git worktree remove ../projeto-conserto
```

Serve para corrigir algo urgente sem guardar o que está pela metade.

## Configurações que valem a pena

```sh
git config --global pull.rebase true           # sem commits de merge a cada pull
git config --global rebase.autoStash true      # guarda e devolve o que não tem commit
git config --global rerere.enabled true        # lembra como você resolveu um conflito
git config --global merge.conflictStyle zdiff3 # mostra também a versão original
```

## Pratique

- [ ] Faça dois commits com trechos diferentes do mesmo arquivo
- [ ] Num repositório de teste, apague um commit com `reset --hard` e recupere pelo `reflog`
- [ ] Ache, com `git log -S`, quando uma função nasceu

---

[← Buscar e trocar](03-buscar-e-trocar.md) · [Manual](../00-indice.md) · [Ler código →](05-ler-codigo.md)
