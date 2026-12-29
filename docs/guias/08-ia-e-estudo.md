# IA e estudo

[← Índice](00-indice.md)

> [!NOTE]
> **Você vai precisar:** o Claude Code instalado e com login (`claude` no terminal).
> **No fim você sabe:** pedir ao Claude para explicar, corrigir, revisar, testar e
> documentar um trecho, aceitar ou recusar o que ele propõe, e montar um curso
> completo de um assunto com o Claude como professor.

## Como funciona

O Claude Code roda num painel ao lado e **vê o seu arquivo, a seleção e os erros**
apontados pelo editor. Quando propõe uma mudança, ela aparece como um **diff**
(antes × depois) que você aceita ou recusa. Se o Claude não estiver aberto, os
pedidos abaixo abrem o painel, esperam conectar e então enviam.

## Claude no código

Selecione um trecho (ou deixe o cursor na linha; sem seleção, vale o arquivo) e:

| Atalho | Faz |
|---|---|
| `<leader>ae` | explica o código |
| `<leader>ax` | **corrige os erros** (manda os diagnósticos da linha/seleção) |
| `<leader>aR` | revisa: bugs, riscos, melhorias |
| `<leader>aT` | gera testes |
| `<leader>aD` | documenta |
| `<leader>ap` | pedido livre sobre o trecho |
| `<leader>am` | escolhe o modelo |
| `<leader>aq` | fecha os diffs pendentes |

Com o arquivo não salvo, os pedidos perguntam: o Claude lê o que está no disco.

**Controlar a conversa:**

| Atalho | Faz |
|---|---|
| `<leader>ac` | abre/fecha o painel do Claude |
| `<leader>af` | põe o cursor no painel |
| `<leader>ar` / `<leader>aC` | retoma uma conversa antiga / continua a última |
| `<leader>ab` | adiciona o arquivo atual ao contexto |
| `<leader>as` | envia a seleção (no explorador: adiciona os arquivos marcados) |
| `<leader>aa` / `<leader>ad` | aceita / recusa a mudança proposta |

## Receitas

**Entender um código que não é seu:** abra o arquivo principal, `<leader>ae` na
função de entrada; siga com `gd` para dentro e `<leader>ae` de novo nas partes difíceis.

**Erro que você não entende:** cursor na linha sublinhada, `<leader>ax`. Leia a
explicação **antes** de aceitar com `<leader>aa`: a ideia é aprender o porquê.

**Antes de publicar:** selecione os arquivos de rotas e `<leader>aR`. Peça
atenção a validação de entrada e segredos no código.

**Testes que faltam:** `<leader>aT` na função, `<leader>rt` para rodar. Teste que
passa de primeira merece desconfiança: quebre o código de propósito e veja se ele falha.

**Pedido livre bem feito (`<leader>ap`):** quanto mais concreto, melhor.

| Fraco | Melhor |
|---|---|
| "melhora isso" | "troque o laço por um `map` e mantenha a ordem dos itens" |
| "tá lento" | "esta função roda 10 mil vezes por requisição; reduza as alocações" |
| "faz um teste" | "teste lista vazia, um item e itens com preço negativo" |

**Vários arquivos:** `<leader>ab` em cada arquivo relevante (ou marque no explorador e
`<leader>as`), depois o pedido no painel: "o controller e o service estão
inconsistentes no tratamento de erro; alinhe os dois".

## Aprender um assunto do zero

`<leader>aL` (ou `:Aprender C++`) abre um **curso completo** com o Claude como
professor, numa **aba própria**: a aula em cima, o professor embaixo. `<leader>aL`
sem nome lista os cursos começados e oferece um novo.

**Como o curso é montado:**
- **Primeira sessão:** um diagnóstico do que você já sabe e depois o `PLANO.md`. O
  plano começa do zero e **não pula tópico**; o diagnóstico muda a profundidade e o
  nível dos exercícios.
- **Ordem de dependência.** Exemplo com C++: como o computador funciona e o binário,
  compilador e árvore de sintaxe, tipos, operadores, memória, pré-processador,
  orientação a objetos, estruturas de dados, C++ moderno, arquivos, threads e
  otimização lendo o assembly.
- **Toda aula tem a mesma estrutura:** por que o conceito existe; o conceito completo;
  o que a máquina faz por dentro (algo que você observa: assembly, endereços, bytes);
  exemplos que compilam; erros comuns com a mensagem real; exercícios **sem
  resposta** e perguntas de fixação; referências primárias.
- **O professor não faz os exercícios por você:** dá dicas em níveis e corrige quando
  você pede. Os exemplos rodam com o `<leader>r`.
- **Dá para parar e voltar dias depois:** a sessão seguinte lê o `PROGRESSO.md` e continua.

**Onde fica:** `Área de trabalho/aprender/<assunto>/` (macOS: `~/Desktop/aprender/`;
Windows: a Área de Trabalho do sistema, inclusive no OneDrive).

| Arquivo | O que é |
|---|---|
| `PLANO.md` | módulos e aulas, com checkboxes |
| `PROGRESSO.md` | onde parou, dificuldades, próximos passos |
| `diagnostico.md` | as respostas do diagnóstico |
| `aulas/NN-tema.md` | uma aula longa por arquivo (a mais recente abre em cima) |
| `exercicios/NN-tema/` | exemplos que compilam, exercícios e a correção (`CORRECAO.md`) |
| `CLAUDE.md` | as regras do professor; edite para mudar o estilo |
| `.claude/settings.json` | deixa o professor escrever **só nesta pasta** sem pedir licença; compilar e rodar continuam pedindo |

**O que digitar na conversa:**

| Digite | Para |
|---|---|
| `próxima aula` | seguir o plano |
| `corrigir 3` | correção do exercício 3 |
| `explica de novo X` | outra explicação, por outro ângulo |
| `mais exercícios` | praticar mais o tema atual |
| `prova do módulo` | fechar um módulo |
| `onde parei?` | resumo do progresso |
| `refazer o plano` | mudou de objetivo |

**Detalhes que evitam surpresa:**
- Só uma conversa com o Claude fica aberta por vez; se houver outra, ele pergunta antes de fechar.
- Pedir um curso já aberto volta para a aba dele. `:Aprender cpp` e `:Aprender C++`
  abrem o mesmo curso (acha pelo título, pela pasta ou pelo nome original).
- Quando as regras do professor desta config mudam, o curso pergunta se quer
  **atualizar** (o antigo fica em `CLAUDE.md.bak`) ou **manter o seu**.

As aulas abrem **desenhadas** (tabelas com borda, títulos) e os links entre aulas
funcionam com `<CR>`. Tabelas nos comentários dos exercícios também aparecem desenhadas.

## Combinando com os outros guias

| Estudando | Pratique com |
|---|---|
| C/C++, memória, ponteiros | `<leader>rx` e o `<leader>B` ([Analisar programas](04-analisar-programas.md)) |
| Assembly, compiladores | `<leader>rA` com perfis diferentes ([C e C++](03-cpp.md#receita-ver-o-que-o-compilador-faz-com-seu-código)) |
| Redes, Linux, servidores | uma VPS grátis e o `<leader>ks` ([Publicar](06-publicar.md)); proxy, VPN, Tor e túneis em [Independência de rede](18-independencia-de-rede.md) |
| Web, APIs | `<leader>Ra` e o Live Server ([Web e APIs](05-web-e-apis.md)) |
| Bancos de dados | `<leader>Dr` num `.sql` ([Bancos de dados](10-bancos-de-dados.md)) |
| Eletrônica, IoT | uma placa ESP32 ([Placas](11-placas.md)) |
| IA, dados | os templates `ia/`, `dados/` ([Templates](14-templates-e-snippets.md)) |

## Ideias para mostrar

- A pasta do curso num repositório público: `PLANO.md` com os checkboxes marcados
  e os exercícios resolvidos mostram a evolução, aula a aula.
- Ao fim de cada módulo, um projeto pequeno que usa só o que foi aprendido (veja
  [Ideias de projetos](09-ideias-de-projetos.md)).

## Pratique

- [ ] Peça `<leader>ae` numa função e confira a explicação linha a linha no código
- [ ] Num erro, escreva a sua hipótese **antes** do `<leader>ax` e compare
- [ ] Gere testes com `<leader>aT` e quebre a função: algum teste falha? Se não, eles não testam nada
- [ ] Recuse uma mudança com `<leader>ad` e peça de novo, dizendo o que faltou

> [!TIP]
> **A fundo, no manual:** [Claude Code](../manual/ia/01-claude-code.md)

---

[← Anterior: Gerenciar](07-gerenciar.md) · [Índice](00-indice.md) · [Próximo: Ideias de projetos →](09-ideias-de-projetos.md)
