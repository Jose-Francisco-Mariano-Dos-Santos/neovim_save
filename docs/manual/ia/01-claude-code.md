# Claude Code

[← Manual](../00-indice.md) · Guia: [IA e estudo](../../guias/08-ia-e-estudo.md)

> [!NOTE]
> Os atalhos `<leader>a` mandam trechos do editor. O painel que eles abrem
> (`<leader>ac`) é o Claude Code completo: tudo desta página se digita nele.

## No painel

| Tecla ou símbolo | Faz |
|---|---|
| `@arquivo` | aponta um arquivo ou pasta |
| `!comando` | roda no shell; a saída entra na conversa |
| `/` | lista os comandos |
| `Shift+Tab` | muda o modo de permissão (inclui o de **plano**) |
| `Esc` | interrompe · `Esc` `Esc` volta a um ponto anterior |
| `Ctrl+R` | procura no que você já digitou |

Dentro do Neovim, `Esc` `Esc` também sai do modo terminal. Se a tecla ficar com o
editor, use `/rewind`.

| Comando | Faz |
|---|---|
| `/clear` | conversa nova: use **a cada assunto** |
| `/compact o que manter` | resume e libera espaço |
| `/context` | o que ocupa o contexto |
| `/resume` | volta a uma conversa |
| `/model` | troca o modelo |
| `/memory` | edita as instruções |
| `/permissions` | o que roda sem perguntar |
| `/init` | cria um `CLAUDE.md` inicial |
| `/mcp` | conexões com outros serviços |

## Pedir bem

| Inclua | Exemplo |
|---|---|
| **o objetivo** | "o carrinho perde itens ao recarregar a página" |
| **onde** | "`@src/carrinho.ts`, a função `salvar`" |
| **como conferir** | "`npm test carrinho` tem de passar" |
| **o limite** | "não mude a API pública" |

> [!TIP]
> O que mais melhora o resultado é dar um jeito de **verificar**: um teste, um comando,
> uma saída esperada. Com isso ele corrige os próprios erros antes de responder.

**Tarefa grande, em quatro passos:**

1. **Explorar:** "leia `@src/pagamento` e explique o fluxo; não mude nada".
2. **Planejar:** modo de plano (`Shift+Tab`); corrija o plano, que é mais barato que corrigir código.
3. **Fazer:** uma etapa por vez, com teste.
4. **Conferir:** leia o diff em `<leader>gg` antes do commit.

## `CLAUDE.md`: o que ele precisa saber sempre

| Arquivo | Vale para |
|---|---|
| `~/.claude/CLAUDE.md` | todos os seus projetos |
| `CLAUDE.md` na raiz | o projeto; vai para o git |
| `CLAUDE.local.md` | só você, neste projeto |
| `CLAUDE.md` numa subpasta | quando ele mexe naquela pasta |

Bom conteúdo: como rodar e testar, onde fica cada coisa, regras que ele **não** teria
como adivinhar. É lido em toda conversa, então mantenha curto. O desta config é um exemplo.

## Automatizar

**Comando próprio:** `.claude/skills/revisar/SKILL.md` vira `/revisar`:

```markdown
---
name: revisar
description: Revisa as mudanças ainda sem commit
---
Leia `git diff`. Aponte só bugs e riscos de segurança, com arquivo e linha.
```

**Fora do painel**, em scripts:

```sh
git diff | claude -p 'escreva a mensagem do commit'
claude -p 'liste as rotas sem teste' --output-format json
claude -c            # continua a última conversa
```

**Regras que sempre rodam** (formatar depois de cada edição, por exemplo) são os
*hooks* do `.claude/settings.json`. O `CLAUDE.md` é um pedido; o hook é garantia.

## Permissões

```json
{
  "permissions": {
    "allow": ["Bash(npm test:*)", "Bash(git diff:*)"],
    "deny": ["Read(./.env)", "Bash(git push:*)"]
  }
}
```

> [!WARNING]
> Evite liberar tudo. Texto de um site ou de um arquivo baixado pode conter instruções
> maliciosas; a pergunta antes de cada comando é a sua proteção.

## Quando a conversa desanda

| Sinal | Faça |
|---|---|
| repete o mesmo erro pela segunda vez | `/clear` e um pedido novo, contando o que já falhou |
| mudou coisa demais | volte com `/rewind` ou descarte no lazygit |
| esqueceu uma regra | ponha no `CLAUDE.md` |
| responde sobre código que não existe | peça para ler o arquivo antes: `@arquivo` |

## Pratique

- [ ] Refaça um pedido vago com objetivo, lugar e como conferir
- [ ] Escreva um `CLAUDE.md` de dez linhas
- [ ] Use o modo de plano e corrija o plano antes do código

---

[← Maven, Gradle e JVM](../java/01-maven-e-gradle.md) · [Manual](../00-indice.md) · [Auditar e endurecer →](../blue-team/01-auditar-e-endurecer.md)
