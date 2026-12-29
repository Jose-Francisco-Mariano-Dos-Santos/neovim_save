# Ideias de projetos

[← Índice](00-indice.md)

Projetos que juntam várias partes desta config e terminam em algo **que dá para
mostrar**: um link, um relatório, um vídeo. Cada um diz quais guias usar.

| Projeto | Nível | Tempo | Áreas |
|---|---|---|---|
| [API com banco, publicada com HTTPS](#api-com-banco-publicada-com-https) | intermediário | 1 fim de semana | back-end, banco, deploy |
| [Site pessoal com domínio](#site-pessoal-com-domínio) | iniciante | 1 tarde | front-end, deploy |
| [Relatórios de engenharia reversa](#relatórios-de-engenharia-reversa) | intermediário | 3 noites | C, binários |
| [Página de status dos seus serviços](#página-de-status-dos-seus-serviços) | intermediário | 1 fim de semana | operação |
| [Jogo em C++](#jogo-em-c) | iniciante a avançado | 1 semana | C++, otimização |
| [Ferramenta de linha de comando](#ferramenta-de-linha-de-comando) | iniciante | 2 noites | Rust/Go, testes |
| [Estação de sensores com painel](#estação-de-sensores-com-painel) | intermediário | 1 fim de semana | placas, API, banco |
| [Análise de dados publicada](#análise-de-dados-publicada) | iniciante | 2 noites | Python, dados |
| [Modelo de IA servido por API](#modelo-de-ia-servido-por-api) | intermediário | 1 fim de semana | IA, API, deploy |
| [App em Kubernetes local](#app-em-kubernetes-local) | avançado | 1 fim de semana | containers, k8s |
| [Curso documentado](#curso-documentado) | qualquer | meses | estudo |

**Como apresentar qualquer um deles:** um README com (1) o que é em uma frase, (2) um
print ou GIF, (3) como rodar em 3 comandos, (4) uma tabela "decisão → por quê". A
quarta parte é a que mais diferencia: mostra que você escolheu, não só copiou.

## API com banco, publicada com HTTPS

**Mostra:** back-end completo e operação.

| Etapa | Como | Guia |
|---|---|---|
| Criar | `<leader>Tn` → `go/api-postgres` ou `java/projeto-spring-postgres` | [Projetos](02-projetos.md#receita-api-com-banco-do-zero) |
| Testar | `<leader>Ra` gera o `.http`; `<leader>rt` nos testes | [Web e APIs](05-web-e-apis.md#apis-testar-sem-sair-do-editor) |
| Dados | migration nova + `<leader>Dd` para ver as tabelas | [Bancos de dados](10-bancos-de-dados.md#3-criar-a-estrutura-tabelas-do-banco) |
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
4. Compartilhe o executável por link temporário (`<leader>kie` → Pasta).

**Entregável:** vídeo/GIF de 20 s + link do executável + a nota sobre otimização.

## Ferramenta de linha de comando

**Mostra:** código limpo, testes, distribuição.

1. `<leader>Tn` → `rust/projeto-cli` (ou Go): argumentos, erros e testes prontos.
2. `<leader>ra` para testar argumentos diferentes sem sair do editor; `<leader>rt` sempre verde.
3. `<leader>B` → `i` no binário final: quais proteções ele tem? Ponha no README.

**Entregável:** repositório com testes, README com exemplos de uso e o resumo das proteções.

## Estação de sensores com painel

**Mostra:** hardware + software de ponta a ponta.

| Etapa | Como | Guia |
|---|---|---|
| Placa | `<leader>En` → ESP32; um sensor de temperatura (DHT22 ou o interno) | [Placas](11-placas.md#receita-sensor-mandando-dados-para-uma-api) |
| API | `<leader>Tn` → `servidor/python-api` com Postgres; rota `POST /leituras` | [Projetos](02-projetos.md) |
| Dados | migration da tabela `leitura`; `<leader>Dr` com um `GROUP BY` por hora | [Bancos de dados](10-bancos-de-dados.md) |
| Painel | uma página que desenha a série (ou o template `dados/painel-streamlit`) | [Web e APIs](05-web-e-apis.md) |
| Publicar | a API na VPS; a placa manda para o `https://…sslip.io` | [Publicar](06-publicar.md) |

**Entregável:** foto da montagem + link do painel com dados reais + o `platformio.ini` e o esquema de ligação no README.

## Análise de dados publicada

**Mostra:** raciocínio com dados, não só código.

1. `<leader>Tn` → `dados/analise-estatistica` (ou `dados/teste-ab`, `dados/previsao-series`).
2. Troque os dados de exemplo por um conjunto público que te interessa (o README do template diz onde).
3. `<leader>rr` gera as tabelas e os gráficos; `<leader>rt` confere os cálculos.
4. Escreva as conclusões num `.md` com as tabelas (ficam desenhadas no editor).
5. Opcional: `dados/painel-streamlit` com os mesmos dados, publicado com `<leader>kw`.

**Entregável:** relatório com pergunta, método, resultado e limitações + o painel no ar.

## Modelo de IA servido por API

**Mostra:** levar um modelo do notebook para produção.

1. `<leader>Tn` → `ia/classificador-sklearn`: treine, veja as métricas.
2. `<leader>Tn` → `servidor/ia-api-modelo`: FastAPI servindo um classificador, gravando cada previsão no banco.
3. `<leader>Ra` gera o `.http` com a rota de previsão; monte exemplos que acertam e que erram.
4. Publique com `<leader>kw` e cadastre o `/health` no monitor.

**Entregável:** link da API + `.http` com casos + uma tabela "exemplo → previsão → por quê errou".

## App em Kubernetes local

**Mostra:** conhecimento de orquestração sem pagar nuvem.

1. Uma API qualquer dos templates + `Dockerfile` (`<leader>Tn` → `docker/Dockerfile.go`, por exemplo).
2. Um cluster local (kind ou minikube) e os manifests `k8s/app.yaml` e `k8s/ingress.yaml` dos templates.
3. `<leader>kka` aplica, `<leader>kkp` mostra pods e logs, `<leader>kk9` dá a visão do cluster.
4. Escale para 3 réplicas, mate um pod e mostre que o serviço continua.

Passo a passo em [Docker e Kubernetes](13-docker-e-kubernetes.md#receita-uma-app-num-kubernetes-local).

**Entregável:** os manifests + um GIF do pod morrendo e voltando.

## Curso documentado

**Mostra:** constância e profundidade.

1. `<leader>aL` → um assunto (C++, redes, Docker) ([IA e estudo](08-ia-e-estudo.md)).
2. Uma aula por semana, exercícios resolvidos commitados.
3. No fim de cada módulo, um mini-projeto desta página usando só o que aprendeu.

**Entregável:** o repositório do curso, com o `PLANO.md` marcando o caminho.

> [!TIP]
> **A fundo, no manual:** [GitHub Actions](../manual/servidores/07-github-actions.md) · [Caddy e HTTPS](../manual/servidores/06-caddy-e-https.md) · [Git](../manual/editor/04-git.md)

---

[← Anterior: IA e estudo](08-ia-e-estudo.md) · [Índice](00-indice.md) · [Próximo: Bancos de dados →](10-bancos-de-dados.md)
