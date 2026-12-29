# Docker e Kubernetes no seu PC

[← Índice](00-indice.md)

> [!NOTE]
> **Você vai precisar:** `:DevCheck` grupo **Cloud native** (docker ou podman,
> lazydocker; para Kubernetes: kubectl, k9s, helm). Os atalhos só aparecem com a ferramenta instalada.
> **No fim você sabe:** escrever um Dockerfile e um `compose.yaml` bons a partir de
> modelos, ver e controlar containers sem decorar comandos, aplicar manifests num
> cluster e liberar espaço em disco com segurança.

Containers **num servidor** (deploy, stack) estão em [Publicar](06-publicar.md) e
[Gerenciar](07-gerenciar.md). Este guia é sobre o **seu PC**.

## Os atalhos

Containers deste PC ficam em dois subgrupos irmãos dentro de `<leader>k`:
**`<leader>kd` = Docker** e **`<leader>kk` = Kubernetes**. Aperte o prefixo e
**espere**: o painel mostra o resto.

**Docker (`<leader>kd*`)**

| Atalho | Precisa de | Faz |
|---|---|---|
| `<leader>kdd` | docker | **painel de containers** (nosso): logs, shell dentro do container, iniciar/parar/reiniciar/remover, CPU/memória — **sem depender do lazydocker** |
| `<leader>kdl` | lazydocker | painel completo (containers, imagens, volumes, redes) numa TUI |
| `<leader>kdc` | docker | **Compose**: `up -d`, `up --build`, `down`, `logs`, `ps`, `restart`, `build` do `compose.yaml` acima do arquivo |
| `<leader>kdb` | docker | **build** de um `Dockerfile` (pergunta o `nome:tag`) |
| `<leader>kdi` | docker | **imagens**: listar, copiar o ID, remover (`rmi`) |
| `<leader>kdx` | docker | **limpar** (`prune`) em 3 níveis; mostra quanto dá para recuperar e a pergunta diz o que some (volumes = dados) |

**Kubernetes (`<leader>kk*`)**

| Atalho | Precisa de | Faz |
|---|---|---|
| `<leader>kk9` | k9s | painel do cluster em tela cheia |
| `<leader>kkp` | kubectl.nvim | pods, logs, describe e **edit** dentro do Neovim |
| `<leader>kka` / `<leader>kkd` | kubectl | `kubectl apply -f` / `delete -f` do arquivo atual; confirma mostrando o arquivo e o contexto (cluster) |
| `<leader>kkx` / `<leader>kkn` | kubectl | trocar de **contexto** (cluster) / de **namespace** |

Também: `:Kubectl`, `:Kubectx`, `:Kubens`. Nos YAML dentro de `k8s/`, `kube/`,
`manifests/` e `deploy/`, o editor valida com o schema do Kubernetes (erro de campo
aparece sublinhado, e `K` mostra a documentação do campo).

> [!NOTE]
> Ligar containers numa rede que bloqueia tudo? Veja
> [Independência de rede](18-independencia-de-rede.md) (túnel, proxy, chisel).

## O painel de containers

Dois caminhos para o mesmo fim. Sem instalar nada além do Docker, **`<leader>kdd`**
abre o nosso painel (uma lista de containers; `Enter` abre as ações: logs ao vivo,
shell dentro, iniciar/parar/reiniciar/remover, uso de CPU/memória). Com o
lazydocker instalado, **`<leader>kdl`** dá a TUI completa:

### lazydocker (`<leader>kdl`)

| Tecla (lazydocker) | Faz |
|---|---|
| `[` / `]` ou setas | trocar de aba (Containers, Images, Volumes…) |
| `Enter` | detalhes / logs do item |
| `s` / `r` | parar / reiniciar o container |
| `d` | remover (pergunta) |
| `E` | abrir um shell dentro do container |
| `?` | todas as teclas |
| `q` | sair |

## Modelos prontos

**Dockerfiles** (`<leader>Tn` → `docker/`), todos multi-stage, **sem root** e com `HEALTHCHECK`:

| Arquivo | Para |
|---|---|
| `Dockerfile.node` / `Dockerfile.vite` | API Node / front-end Vite servido estático |
| `Dockerfile.spring` | Spring Boot (Maven ou Gradle) |
| `Dockerfile.go` | binário Go numa imagem mínima |
| `Dockerfile.python` | FastAPI/Flask |
| `Dockerfile.cpp` | programa C++ com CMake |
| `Dockerfile.estatico` | site estático |
| `Dockerfile.laravel` | Laravel (PHP-FPM) |
| `dockerignore`, `compose.yaml` | o `.dockerignore` e um compose de partida |

**Snippets** (digite e complete):

| Em | Prefixos |
|---|---|
| `Dockerfile` | `dkmulti` multi-stage · `dkuser` sem root · `dkhealth` HEALTHCHECK · `dkcache` cache do BuildKit · `dkpy` Python · `dkgo` Go |
| `compose.yaml` | `dcpg` Postgres · `dcmysql` · `dcmongo` · `dccassandra` · `dcoracle` · `dcmssql` · `dcredis` · `dcapp` app que espera o banco · `dccaddy` Caddy com HTTPS |

**Kubernetes:** `k8s/app.yaml` (Deployment + Service) e `k8s/ingress.yaml`.

## Receita: containerizar um projeto

1. Abra o projeto, `<leader>Tn` → `docker/Dockerfile.go` (ou o da sua linguagem) na raiz.
2. `<leader>Tn` → `docker/dockerignore` (salve como `.dockerignore`).
3. Num `compose.yaml` novo, `dcapp` e `dcpg`: a app e o Postgres, com a app esperando o banco ficar saudável.
4. `<leader>rs` → `docker compose up --build`.
5. `<leader>kdl`: veja o healthcheck virar `healthy` e os logs.

**Por que esses detalhes importam:**

| Detalhe | Por quê |
|---|---|
| multi-stage | o compilador fica na primeira etapa; a imagem final só leva o executável (menor e com menos falhas) |
| sem root | se a app for invadida, o invasor não é root no container |
| `HEALTHCHECK` | o Docker (e o compose) sabem se a app está respondendo, não só se o processo existe |
| porta em `127.0.0.1:` | o Docker ignora o firewall ao publicar portas; assim só este PC alcança |

## Receita: uma app num Kubernetes local

1. Instale um cluster local: `kind` ou `minikube` (o `kubectl` e o `k9s` vêm do `:DevCheck`).
2. Construa a imagem e carregue no cluster (`kind load docker-image minha-api:1`).
3. `<leader>Tn` → `k8s/app.yaml` em `k8s/`; troque o nome e a imagem.
4. Com o arquivo aberto, `<leader>kka` aplica.
5. `<leader>kkp`: veja os pods subindo; `Enter` num pod mostra os logs.
6. Mude `replicas: 3`, `<leader>kka` de novo. No `<leader>kk9`, mate um pod (`Ctrl-D`) e veja outro nascer.
7. Terminou: `<leader>kkd` remove o que o arquivo criou.

`<leader>kkx` troca entre clusters (o local e um da nuvem, por exemplo): confira
sempre o contexto antes de um `apply`.

## Liberar espaço em disco: `:Espaco`

Mostra quanto cada parte do ambiente ocupa, do maior para o menor, e deixa remover
item a item. **Nada é apagado sem confirmar.**

| Grupo | O que lista | `d` remove | `u` atualiza |
|---|---|---|---|
| **Ferramentas do Neovim (Mason)** | cada LSP, linter, formatador, depurador | desinstala | instala a versão nova |
| **Caches** | npm, pnpm, yarn, pip, uv, Go, Cargo, Maven, Gradle, PlatformIO, Julia, Neovim | apaga a pasta (a ferramenta baixa de novo quando precisar) | |
| **Docker: imagens** | cada imagem; `●` = em uso | `docker rmi` (nunca força) | `docker pull` |
| **Docker: cache de build** | camadas de builds antigos | `docker builder prune` | |
| **Docker: volumes** | cada volume; `●` = em uso | apaga o volume (são **dados**: a pergunta avisa que não tem volta) | |

- `m` abre o `:Mason`, `D` abre o `:DevCheck`.
- **Neovim (cache)** não inclui o que você gerou: os core dumps, cópias de memória e
  resultados do Ghidra (`<leader>B`) e o perfil do Chrome de depuração têm linha própria,
  porque **não voltam** depois de apagados.
- **`↻` ao lado de um pacote do Mason:** um extra do LazyVim pede aquele pacote, então
  ele volta ao abrir o Neovim. Para não voltar, desligue o extra em `:LazyExtras` antes.
- **Cópias repetidas no Mason:** `eslint-lsp`, `css-lsp`, `json-lsp` e `html-lsp`
  trazem a mesma cópia de um pacote npm (~95 MB cada). Depois de instalar ou atualizar,
  os arquivos iguais viram **hardlink** em segundo plano: ~280 MB a menos, e cada um
  continua funcionando sozinho.
- **Imagens de banco** não precisam ficar neste PC: o servidor baixa as dele. Aqui
  elas só servem para o `docker compose up` local, e o Docker baixa de novo na hora.

## Problemas comuns

| Sintoma | O que fazer |
|---|---|
| `<leader>kdl`/`<leader>kk9` não aparecem | falta lazydocker/k9s: `:DevCheck` → Cloud native |
| "permission denied … docker.sock" (Linux) | seu usuário fora do grupo `docker`: `sudo usermod -aG docker $USER` e entre na sessão de novo |
| Container reinicia sem parar | `<leader>kdl` → logs; em geral a app não acha o banco ou a porta está errada |
| `ImagePullBackOff` no Kubernetes | o cluster não acha a imagem: carregue com `kind load docker-image` ou publique num registro |
| Disco cheio | `:Espaco` → imagens e cache de build primeiro (volumes por último: são dados) |

## Ideias para mostrar

- Um projeto com `Dockerfile` multi-stage e uma tabela "imagem antes × depois" (tamanho).
- App em Kubernetes local com o GIF do pod morrendo e voltando ([Ideias de projetos](09-ideias-de-projetos.md#app-em-kubernetes-local)).

## Pratique

- [ ] Ponha um projeto seu num container com um dos modelos de `docker/` e veja o `healthy`
- [ ] Mude uma linha do código e reconstrua: o que veio do cache?
- [ ] Pare o banco pelo `<leader>kdd` e leia o que a app diz nos logs
- [ ] Num cluster local, mate um pod no `<leader>kk9` e veja outro nascer

> [!TIP]
> **A fundo, no manual:** [Docker](../manual/servidores/03-docker.md) · [Compose](../manual/servidores/04-compose.md) · [Kubernetes](../manual/servidores/05-kubernetes.md)

---

[← Anterior: Java e Spring](12-java-spring.md) · [Índice](00-indice.md) · [Próximo: Templates e snippets →](14-templates-e-snippets.md)
