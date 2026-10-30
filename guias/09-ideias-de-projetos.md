# Ideias de projetos

[← Índice](00-indice.md)

Projetos que juntam várias partes desta config e terminam em algo **que dá para
mostrar**: um link, um relatório, um vídeo. Cada um diz quais guias usar.

## API com banco, publicada com HTTPS

**Mostra:** back-end completo e operação.

| Etapa | Como | Guia |
|---|---|---|
| Criar | `<leader>Tn` → `go/api-postgres` ou `java/projeto-spring-postgres` | [Projetos](02-projetos.md#receita-api-com-banco-do-zero) |
| Testar | `<leader>Ra` gera o `.http`; `<leader>rt` nos testes | [Web e APIs](05-web-e-apis.md#apis-testar-sem-sair-do-editor) |
| Publicar | `<leader>kb` + `<leader>kw` (sslip.io) | [Publicar](06-publicar.md#receita-vps-do-zero-até-https) |
| Vigiar | `<leader>km` na rota `/health` | [Gerenciar](07-gerenciar.md#saber-quando-cai) |

**Entregável:** link HTTPS + `.http` com o roteiro da demo + README com a tabela de rotas.

## Site pessoal com domínio

**Mostra:** front-end e publicação de verdade.

1. `html/site-basico` ou `react/projeto-vite-react-ts`, com Live Server/`<leader>rr` ([Web e APIs](05-web-e-apis.md)).
2. Teste no celular antes ([Mostrar no celular](05-web-e-apis.md#mostrar-no-celular)).
3. Registro **A** no domínio e `<leader>kw` → Domínio próprio ([Publicar](06-publicar.md#receita-domínio-próprio)).

**Entregável:** `https://seunome.com.br`, com as outras ideias desta página linkadas nele.

## Relatórios de engenharia reversa

**Mostra:** raciocínio de baixo nível; muito valorizado em segurança e sistemas.

Três relatórios curtos, um por receita de [Analisar programas](04-analisar-programas.md):
o crackme (strings, ltrace, gdb, patch no hex), o vazamento (valgrind × sanitizer) e
"o que o programa X faz no sistema" (strace).

**Entregável:** repositório com os `.c`, os relatórios em markdown (tabela de
achados) e os registros do strace/valgrind como anexo.

## Página de status dos seus serviços

**Mostra:** observabilidade, o que equipes de verdade usam.

1. Publique 2 ou 3 apps (mesmo pequenas) na mesma VPS ([Publicar](06-publicar.md)).
2. Cadastre o `/health` de cada uma no monitor (`<leader>km`).
3. Escreva uma app mínima que lê esses endereços e mostra `●`/`○` numa página.
4. Publique a própria página de status em **outra** forma (ex.: Cloudflare Tunnel).

**Entregável:** a página no ar + um "runbook" em markdown ([Gerenciar](07-gerenciar.md#ideias-para-mostrar)).

## Jogo em C++

**Mostra:** C++ de verdade, com janela e laço de jogo.

1. `<leader>Tn` → `cpp/jogo-raylib-raygui` ([C e C++](03-cpp.md#receita-um-jogo)).
2. Rode com `<leader>rx` de vez em quando: jogo sem vazamento é jogo que roda horas.
3. Compare o assembly do laço principal com `-O0` e `-O2` (`<leader>rA`) e escreva o que mudou.
4. Compartilhe o executável por link temporário (`<leader>ke` → Pasta).

**Entregável:** vídeo/GIF de 20 s + link do executável + a nota sobre otimização.

## Ferramenta de linha de comando

**Mostra:** código limpo, testes, distribuição.

1. `<leader>Tn` → `rust/projeto-cli` (ou Go): argumentos, erros e testes prontos.
2. `<leader>ra` para testar argumentos diferentes sem sair do editor; `<leader>rt` sempre verde.
3. `<leader>B` → `i` no binário final: quais proteções ele tem? Ponha no README.

**Entregável:** repositório com testes, README com exemplos de uso e o resumo das proteções.

## Curso documentado

**Mostra:** constância e profundidade.

1. `<leader>aL` → um assunto (C++, redes, Docker) ([IA e estudo](08-ia-e-estudo.md)).
2. Uma aula por semana, exercícios resolvidos commitados.
3. No fim de cada módulo, um mini-projeto desta página usando só o que aprendeu.

**Entregável:** o repositório do curso, com o `PLANO.md` marcando o caminho.
