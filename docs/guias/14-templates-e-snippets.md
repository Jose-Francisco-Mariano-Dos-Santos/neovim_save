# Templates e snippets

[← Índice](00-indice.md)

> [!NOTE]
> **Você vai precisar:** nada além da config; cada template diz o que precisa (o
> `:DevCheck` instala o compilador/runtime).
> **No fim você sabe:** escolher entre os mais de 60 templates, criar o seu (de um
> arquivo ou de uma pasta inteira, com perguntas e escolhas) e criar snippets.

## Os atalhos

| Atalho / comando | Faz |
|---|---|
| `<leader>Tn` ou `:Template` (ou `t` na tela inicial) | **novo a partir de template**: escolhe o template e onde criar |
| `<leader>Ta` ou `:TemplateApply` | aplica um template de arquivo no arquivo atual (com conteúdo, pergunta antes de trocar) |
| `<leader>Te` ou `:TemplateExport [pasta]` | **exporta pastas/arquivos existentes como template**. Senhas e chaves (`.env`, `*.pem`, `id_*`…) e a `.venv` ficam de fora; o `.env.example` vai |
| `T` no explorador | marque pastas/arquivos com `<Tab>` e aperte `T` para exportar |
| `<leader>To` | abre a pasta de templates |
| `<leader>Ts` ou `:SnippetNew` | cria um snippet (no modo visual, a seleção vira o corpo) |
| `<leader>Tl` ou `:Snippets` | lista e insere (`<C-e>` edita, `<C-x>` remove) |
| `<leader>TS` | abre a pasta de snippets |

## Dois tipos de template

- **Arquivo comum** (ex.: `templates/cpp/classe.hpp`): vira um arquivo novo. Se o
  arquivo atual é novo e vazio, é aplicado nele.
- **`.tree` (estrutura):** cria pastas e arquivos, confere dependências e roda
  comandos (ex.: `npm install`). Os de Node rodam `npm install` e os de Go, `go mod tidy`, no fim.

## Templates de projeto

| Categoria | Template | O que cria |
|---|---|---|
| C++ | `projeto-cmake` | CMake + GoogleTest + compile_commands |
| C++ | `projeto-biblioteca` | biblioteca + executável + testes + **CMakePresets** (debug/release/asan) |
| C++ | `jogo-raylib` | jogo 2D com raylib 6.0 (baixada pelo CMake) |
| C++ | `jogo-raylib-raygui` | raylib + raygui: menu com botões, slider e caixa de seleção |
| C++ | `opengl-glfw` | OpenGL 3.3 core: GLFW + glad + glm; shaders em arquivos |
| C++ | `vulkan-triangulo` | Vulkan 1.3 com *dynamic rendering*, validação em Debug, shaders pelo `glslc` |
| Java | `projeto-maven` / `projeto-gradle` | Java 21 + JUnit 5 |
| Java | `projeto-spring-boot` | Spring Boot 3 + JPA + H2 + testes |
| Java | `projeto-spring-postgres` | Postgres + Flyway + DTOs + erros RFC 9457 + Actuator + Compose + Testcontainers |
| Go | `api-http` / `api-gin` | API só com a biblioteca padrão / com Gin |
| Go | `api-postgres` | chi + pgx + migrations embutidas + desligamento limpo + Compose |
| Node | `api-express-ts` / `api-fastify-ts` / `api-nestjs` | APIs em TypeScript |
| Node | `api-express-prisma` | Express + Prisma + Postgres + zod; testes sem banco |
| Full-stack | `monorepo` | `apps/web` (React) + `apps/api` (Express+Prisma) + Postgres; `npm run dev` sobe os dois |
| React | `projeto-vite-react-ts` / `projeto-next` | Vite+React+TS / Next.js App Router |
| Vue | `projeto-vue` | Vue 3 + Router + TS + testes |
| Svelte | `projeto-sveltekit` | SvelteKit 2 + Svelte 5 + rota de API + testes |
| Angular | `projeto-angular` | Angular 19 (standalone, signals, rotas, lazy loading) |
| PHP | `projeto-laravel` | `composer create-project laravel/laravel` |
| HTML | `site-basico` | HTML/CSS/JS para o Live Server |
| Rust | `projeto-cli` | Cargo + clap + anyhow + testes de unidade e de ponta a ponta |
| Zig | `projeto-zig` | `build.zig` + executável + módulo com testes (Zig 0.17+) |
| Julia | `projeto-julia` / `simulacao-edo` | módulo com testes / presa-predador com RK4, gráfico no terminal e CSV |
| Assembly | `hello-nasm` / `asm-com-c` | x86-64 Linux com NASM, sem libc / funções em assembly chamadas de C |
| R | `analise-estatistica` | só R base: descritiva, teste t, regressão e gráfico em PNG |
| Terraform | `modulo` | variables/main/outputs/versions + exemplo |
| K8s | `app.yaml`, `ingress.yaml` | Deployment+Service, Ingress |
| Docker | `Dockerfile.{node,spring,go,python,cpp,estatico,vite,laravel}`, `dockerignore`, `compose.yaml` | multi-stage, sem root, com `HEALTHCHECK` ([Docker](13-docker-e-kubernetes.md#modelos-prontos)) |
| Formato | `.clang-format`, `.editorconfig`, `rustfmt.toml`, `ruff.toml` | estilos de formatação prontos |

**Templates de arquivo:** Java (Classe, Controller, Entity, Repository, Service), PHP
(Controller, Model), C++ (`classe.hpp`, `main_hello.cpp`), componentes React, Angular e Svelte.

### Servidores prontos (`servidor/`)

Cada um sobe inteiro com `docker compose up --build` e traz Dockerfile,
`compose.yaml` com o banco (healthcheck e volume), rota `/health`, um **`.env` com
senha aleatória** (fora do git e da imagem) e porta aberta **só neste PC**.

**O banco é escolhido na criação:** antes do nome, o template pergunta "Banco de
dados" (número, ou Enter para o primeiro) e gera só o código daquele banco. As rotas
são as mesmas em qualquer banco. Para publicar, `<leader>kw` e marque o mesmo banco.

| Template | O que cria | Bancos |
|---|---|---|
| `python-api` | FastAPI; documentação em `/docs` | Postgres, MySQL, MongoDB, Cassandra, Oracle, SQL Server |
| `go-api` | Go `net/http`, desligamento limpo | os mesmos, menos Oracle |
| `node-api-redis` | Express 5 + TypeScript + Redis 8 (contador em `/api/visitas`) | os seis do `python-api` |
| `spring-api` | Spring Boot 4.1 (Java 25) + Actuator | os seis do `python-api` |
| `rust-api` | axum + tokio; imagem final só com o executável | Postgres, MySQL, MongoDB |
| `next` | Next.js 16 + React 19, página com *server action* | Postgres, MySQL, MongoDB |
| `django` | Django 6 + gunicorn + WhiteNoise; admin pronto | Postgres, MySQL, Oracle |
| `laravel` | Laravel (PHP 8.4-FPM + Caddy); sem PHP no PC, usa o Composer do Docker | MySQL, Postgres |
| `ia-api-modelo` | FastAPI servindo um classificador de texto treinado no build | Postgres |
| `site-estatico-caddy` | HTML/CSS/JS pelo Caddy com compressão, cache e cabeçalhos de segurança | nenhum |

Versões: PostgreSQL 18, MySQL 8.4, MongoDB 8, Cassandra 5, Oracle Free 23ai, SQL
Server 2022 Express. Cassandra, Oracle e SQL Server levam 1–2 minutos para subir na
primeira vez e pedem ~2 GB de RAM cada. MongoDB 5+ exige CPU com AVX.

### IA, dados e simulação (Python)

Cada um traz um `Makefile`: o primeiro `<leader>rr` (`make run`) cria o `.venv` e
instala as bibliotecas; `<leader>rt` (`make test`) roda os testes. Todos vêm com
dados de exemplo e dizem no próprio README onde trocar pelos seus.

| Categoria | Template | O que cria |
|---|---|---|
| IA | `classificador-sklearn` | do CSV ao modelo salvo: pipeline, validação cruzada, métricas, `prever.py` |
| IA | `rede-neural-pytorch` | PyTorch em CPU: dados, modelo, treino, validação, checkpoint |
| IA | `reforco-gymnasium` | aprendizado por reforço num ambiente próprio + Q-learning |
| Dados | `previsao-series` | série temporal: Holt-Winters, backtest e previsão com gráfico |
| Dados | `analise-estatistica` | pandas + scipy: descritiva, testes, intervalos, regressão |
| Dados | `limpeza-dados` | CSV bagunçado → Parquet limpo; cada linha recusada sai com o motivo |
| Dados | `teste-ab` | tamanho da amostra antes, análise depois (z, bootstrap, Bayes) |
| Dados | `painel-streamlit` | painel no navegador com filtros, gráficos e download |
| Simulação | `monte-carlo` | modelo com incerteza → distribuição, percentis, convergência |
| Simulação | `eventos-discretos` | filas com SimPy, conferidas com a fórmula M/M/1 |
| Simulação | `manim-cenas` / `manim-simulacao` | animações matemáticas com Manim; vídeo em `media/videos/` |

Os de Manim não precisam de LaTeX; no Linux/macOS precisam do Cairo de
desenvolvimento (`:DevCheck`, grupo "Ciência e linguagens novas").

## Criar o seu template

### O jeito rápido: exportar

1. Monte um projeto do jeito que você gosta (pastas, configs, um `README`).
2. `<leader>Te` → escolha a pasta (ou marque arquivos no explorador com `<Tab>` e `T`).
3. Dê um nome e uma categoria. Pronto: aparece no `<leader>Tn`.

Depois, abra o `.tree` gerado (`<leader>To`) e troque o nome fixo do projeto por
`{{_ask:Projeto_}}` para ele perguntar o nome a cada uso.

### Variáveis

| Variável | Vira |
|---|---|
| `{{_date_}}` `{{_author_}}` `{{_email_}}` | data, autor, e-mail |
| `{{_file_name_}}` `{{_upper_file_}}` `{{_camel_file_}}` | nome do arquivo (normal / MAIÚSCULO / CamelCase) |
| `{{_cursor_}}` | onde o cursor fica no final |
| `{{_variable_}}` | pergunta **toda vez** que aparece |
| `{{_ask:Nome_}}` | pergunta **uma vez** por nome (vários `{{_ask:Projeto_}}` = uma pergunta) |
| `{{_lua:expressão_}}` | resultado de uma expressão Lua (ex.: `{{_lua:os.date("%Y")_}}`) |

Autor e e-mail vêm do seu `git config` (`user.name`, `user.email`) ou, se existir, de `lua/uteis.lua` (`return { author = "...", email = "..." }`). Sem nenhum dos dois, o arquivo sai sem cabeçalho.

**Exemplo de template de arquivo** (`templates/cpp/classe.hpp`):

```cpp
#pragma once
// {{_file_name_}} — {{_author_}}, {{_date_}}

class {{_camel_file_}} {
public:
  {{_camel_file_}}();
  {{_cursor_}}
};
```

### Sintaxe do `.tree`

```text
# Descrição que aparece na lista (1ª linha)
# @no-header               ← (opcional) sem cabeçalho de autor nos arquivos
{{_ask:Projeto_}}(
  README.md,                ← arquivo vazio
  src(                      ← pasta
    main.c: <<<EOF
#include <stdio.h>
int main(void) { puts("{{_ask:Projeto_}}"); }
EOF
  ),
  ?bin:gcc,                 ← confere dependência (bin:, npm:, pip:, cargo:, apt:, plugin:)
  !make                     ← roda um comando nessa pasta (em segundo plano)
)
```

**Regras:**
- Nomes sem espaço, vírgula, parênteses ou dois-pontos.
- O conteúdo entre `<<<TAG` e `TAG` é literal; use outra tag (`<<<CODE … CODE`) se o texto tiver uma linha `EOF`.
- Linhas com `#` fora de um bloco são comentários.
- Os comandos `!` rodam **ao mesmo tempo**: não dependa da ordem entre eles.

### Escolhas (perguntas de múltipla escolha)

| No `.tree` | Efeito |
|---|---|
| `# @escolha banco "Banco de dados": postgres=PostgreSQL 18 \| mysql=MySQL 8.4` | pergunta uma vez; a primeira opção é o padrão |
| `{{_banco_}}` · `{{_banco_nome_}}` | a opção escolhida (`mysql`) e o nome dela (`MySQL 8.4`) |
| `#@se banco=mysql,oracle` … `#@fim` | as linhas entre os dois só entram nessas opções (`banco!=mysql` inverte; pode aninhar) |
| `#@incluir servidor/_bancos/{{_banco_}}.frag servico` | cola a parte `#@parte servico` daquele arquivo |

Pastas que começam com `_` (como `templates/servidor/_bancos/`) guardam esses pedaços e não aparecem na lista.

**Exemplo:** um template com escolha de linguagem de teste.

```text
# API mínima com escolha de testes
# @escolha teste "Testes": vitest=Vitest | jest=Jest
{{_ask:Projeto_}}(
  package.json: <<<EOF
{ "name": "{{_ask:Projeto_}}", "scripts": { "test": "{{_teste_}}" } }
EOF,
#@se teste=jest
  jest.config.js: <<<EOF
module.exports = {};
EOF,
#@fim
  !npm install -D {{_teste_}}
)
```

## Snippets

Ficam em `snippets/<tipo-de-arquivo>.json`, no formato do VS Code (`snippets/all.json`
vale em qualquer arquivo). **Digite o prefixo** e o snippet aparece no autocompletar.
Se um arquivo editado à mão ficar com erro (vírgula sobrando, por exemplo), o Neovim avisa
e não grava nada nele até você corrigir.

**Criar um:** selecione um trecho que você repete, `<leader>Ts`, dê o prefixo e a
descrição. No corpo:
- `$1`, `${2:padrão}` e `${3|a,b,c|}` são os campos (Tab pula de um para o outro);
- `$0` é onde o cursor termina;
- variáveis como `$TM_FILENAME` e `$CURRENT_YEAR`.

**Exemplo** (`snippets/python.json`):

```json
{
  "Teste pytest": {
    "prefix": "ptest",
    "body": ["def test_${1:nome}():", "    ${2:resultado} = ${3:funcao}()", "    assert $2 == ${4:esperado}$0"],
    "description": "função de teste do pytest"
  }
}
```

### Os snippets que já existem

| Linguagem | Prefixo — descrição |
|---|---|
| C++ | `cpmain` esqueleto de competição · `fastio` E/S rápida · `forr` for por range · `cpvec` lê n e um vector · `cpbfs` BFS · `cpdfs` DFS com lambda · `cpgraph` lê grafo |
| raylib (C++) | `rlmain` janela e laço · `rlmove` mover com setas/WASD · `rltex` textura · `rlcam` câmera 2D · `rlsom` som |
| OpenGL/Vulkan (C++) | `glwin` janela GLFW · `glshader` compilar shader · `glvao` VAO/VBO · `glmmvp` matrizes · `vkcheck` VK_CHECK · `vkbarrier` barreira de imagem |
| GLSL (`.vert`/`.frag`) | `glvert` · `glfrag` (OpenGL 3.3) · `vkvert` · `vkfrag` (Vulkan) |
| Dockerfile | `dkmulti` multi-stage · `dkuser` sem root · `dkhealth` HEALTHCHECK · `dkcache` cache do BuildKit · `dkpy` Python · `dkgo` Go |
| compose (YAML) | `dcpg` · `dcmysql` · `dcmongo` · `dccassandra` · `dcoracle` · `dcmssql` · `dcredis` · `dcapp` app que espera o banco · `dccaddy` Caddy com HTTPS |
| Python | `fapi` app FastAPI · `fget` rota GET · `fpost` POST com validação |
| TypeScript | `exapp` app Express 5 · `exroute` rota |
| Java | `restcontroller` · `dto` (record com validação) · `test` · `testclass` · `webmvctest` |
| Go | `handler` (responde JSON) · `writejson` · `ttest` (table-driven) · `errw` (`fmt.Errorf(...: %w)`) |
| React (JSX/TSX) | `rcomp` componente · `ust` useState · `uef` useEffect · `ufetch` hook de fetch |

## Ideias para mostrar

- Um repositório "meus templates" com os `.tree` que você usa: mostra que você
  padroniza projetos, coisa que equipes valorizam.
- Template com `# @escolha`: o mesmo esqueleto para duas stacks, gerado sob medida.

## Pratique

- [ ] Transforme um trecho que você repete em snippet com `<leader>Ts` e use-o noutro arquivo
- [ ] Dê a ele dois campos (`$1` e `$2`) e pule de um para o outro com `Tab`
- [ ] Exporte uma pasta sua com `<leader>Te` e crie um projeto novo a partir dela
- [ ] Troque o nome fixo do `.tree` por `{{_ask:Projeto_}}`

> [!TIP]
> **A fundo, no manual:** [Registros e macros](../manual/editor/02-registros-e-macros.md)

---

[← Anterior: Docker e Kubernetes](13-docker-e-kubernetes.md) · [Índice](00-indice.md) · [Próximo: Instalação e manutenção →](15-instalacao-e-manutencao.md)
