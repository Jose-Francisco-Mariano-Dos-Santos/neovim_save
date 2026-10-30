# IA e estudo

[← Índice](00-indice.md)

## Claude no código

Selecione um trecho (ou deixe o cursor na linha) e:

| Atalho | Faz |
|---|---|
| `<leader>ae` | explica o código |
| `<leader>ax` | **corrige os erros** (manda os diagnósticos da linha/seleção) |
| `<leader>aR` | revisa: bugs, riscos, melhorias |
| `<leader>aT` | gera testes |
| `<leader>aD` | documenta |
| `<leader>ap` | pedido livre sobre o trecho |
| `<leader>aa` / `<leader>ad` | aceita / recusa a mudança proposta |
| `<leader>ac` | abre/fecha a conversa |

## Receitas

**Entender um código que não é seu:** abra o arquivo principal, `<leader>ae` na
função de entrada; siga com `gd` para dentro e `<leader>ae` de novo nas partes difíceis.

**Erro que você não entende:** cursor na linha sublinhada, `<leader>ax`. Leia a
explicação **antes** de aceitar com `<leader>aa`: a ideia é aprender o porquê.

**Antes de publicar:** selecione os arquivos de rotas e `<leader>aR`. Peça
atenção a validação de entrada e segredos no código.

**Testes que faltam:** `<leader>aT` na função, `<leader>rt` para rodar. Teste que
passa de primeira merece desconfiança: quebre o código de propósito e veja se ele falha.

## Aprender um assunto do zero: `<leader>aL`

`<leader>aL` (ou `:Aprender C++`) abre um **curso completo** com o Claude como
professor, numa pasta em `Área de trabalho/aprender/<assunto>/`:

| Arquivo | O que é |
|---|---|
| `PLANO.md` | módulos e aulas, com checkboxes |
| `PROGRESSO.md` | onde parou, dificuldades, próximos passos |
| `aulas/NN-tema.md` | uma aula longa por arquivo, com tabelas e links |
| `exercicios/NN-tema/` | exemplos que compilam e exercícios sem resposta |

Na conversa: `próxima aula`, `corrigir 3`, `explica de novo X`, `mais exercícios`,
`prova do módulo`, `onde parei?`.

As aulas abrem **desenhadas** (tabelas com borda, títulos) e os links entre aulas
funcionam com `<CR>`. Tabelas nos comentários dos exercícios também aparecem desenhadas.

## Combinando com os outros guias

| Estudando | Pratique com |
|---|---|
| C/C++, memória, ponteiros | `<leader>rx` e o `<leader>B` ([Analisar programas](04-analisar-programas.md)) |
| Assembly, compiladores | `<leader>rA` com perfis diferentes ([C e C++](03-cpp.md#receita-ver-o-que-o-compilador-faz-com-seu-código)) |
| Redes, Linux, servidores | uma VPS grátis e o `<leader>ks` ([Publicar](06-publicar.md)) |
| Web, APIs | `<leader>Ra` e o Live Server ([Web e APIs](05-web-e-apis.md)) |

## Ideias para mostrar

- A pasta do curso num repositório público: `PLANO.md` com os checkboxes marcados
  e os exercícios resolvidos mostram a evolução, aula a aula.
- Ao fim de cada módulo, um projeto pequeno que usa só o que foi aprendido (veja
  [Ideias de projetos](09-ideias-de-projetos.md)).
