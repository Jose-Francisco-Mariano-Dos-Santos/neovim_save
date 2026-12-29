# Docker

[← Manual](../00-indice.md) · Guia: [Docker e Kubernetes](../../guias/13-docker-e-kubernetes.md)

> [!NOTE]
> `<leader>kdd` e `<leader>kdl` controlam os containers. Aqui está o que os painéis não
> ensinam: escrever imagens pequenas e descobrir por que um container não funciona.

## Containers

| Comando | Faz |
|---|---|
| `docker run --rm -it debian bash` | um Linux descartável |
| `docker run -d --name web -p 127.0.0.1:8080:80 nginx` | em segundo plano, só para este PC |
| `docker run --rm -v "$PWD:/app" -w /app node:22 npm test` | roda **seu código** com uma ferramenta que você não tem |
| `docker exec -it web sh` | entra num que já roda |
| `docker logs -f --tail 100 web` | ao vivo |
| `docker cp web:/etc/nginx/nginx.conf .` | copia para fora (ou para dentro) |
| `docker diff web` | arquivos que mudaram desde a imagem |
| `docker stats` | CPU e memória |
| `docker inspect -f '{{.State.ExitCode}}' web` | um campo só |

> [!WARNING]
> `-p 8080:80` abre para a **rede toda** e passa por cima do ufw. Escreva
> `127.0.0.1:8080:80` quando for só para você.

## Dockerfile: a ordem importa

Cada linha é uma camada em cache. Quando uma muda, **todas as de baixo** refazem.

```dockerfile
# syntax=docker/dockerfile:1
FROM node:22-slim AS build
WORKDIR /app
COPY package*.json ./
RUN --mount=type=cache,target=/root/.npm npm ci
COPY . .
RUN npm run build && npm prune --omit=dev

FROM node:22-slim
WORKDIR /app
ENV NODE_ENV=production
COPY --from=build --chown=node:node /app/package.json ./
COPY --from=build --chown=node:node /app/node_modules ./node_modules
COPY --from=build --chown=node:node /app/dist ./dist
USER node
CMD ["node", "dist/server.js"]
```

| Decisão | Motivo |
|---|---|
| copiar `package*.json` antes do resto | mudar o código não reinstala tudo |
| `--mount=type=cache` | o cache do npm sobrevive entre builds |
| duas etapas | o que serve só para compilar não vai para a imagem final |
| `CMD ["…"]` com colchetes | o programa recebe o aviso de parada; sem eles, quem recebe é o shell |
| `.dockerignore` com `node_modules`, `.git`, `.env` | build rápido e sem segredo dentro |

**Segredo durante o build:**

```dockerfile
RUN --mount=type=secret,id=npmrc,target=/root/.npmrc npm ci
```

```sh
docker build --secret id=npmrc,src=$HOME/.npmrc -t app .
```

`ARG` e `ENV` **ficam gravados** na imagem: qualquer um lê com `docker history`.

## Imagens

| Comando | Faz |
|---|---|
| `docker build -t app:1 .` | constrói |
| `docker build --target build -t app:dev .` | para numa etapa |
| `docker build --progress=plain --no-cache .` | mostra tudo, do zero |
| `docker history app:1` | tamanho de cada camada |
| `docker buildx build --platform linux/amd64,linux/arm64 -t eu/app --push .` | para PC e ARM (VPS da Oracle, Raspberry) |
| `docker save app:1 \| ssh vps docker load` | leva sem registro |

## Rede e dados

| Conceito | Regra |
|---|---|
| dentro do container, `localhost` | é **o próprio container** |
| falar com outro container | mesma rede, pelo **nome** dele |
| falar com o seu PC | `host.docker.internal` (no Linux: `--add-host host.docker.internal:host-gateway`) |
| a app escuta em `127.0.0.1` dentro do container | `-p` não alcança: escute em `0.0.0.0` |
| volume (`dados:/var/lib/…`) | dados que ficam depois de apagar o container |
| pasta (`./src:/app/src`) | seu código, ao vivo |

**Cópia de um volume:**

```sh
docker run --rm -v dados:/d:ro -v "$PWD:/b" alpine tar czf /b/dados.tgz -C /d .
```

## Não funciona: por onde ir

| Sintoma | Comando |
|---|---|
| morre na hora | `docker logs nome` e `docker inspect -f '{{.State.ExitCode}} {{.State.OOMKilled}}' nome` |
| quero olhar dentro de um que não sobe | `docker run --rm -it --entrypoint sh imagem` |
| imagem sem shell | `docker run --rm -it --network container:web nicolaka/netshoot` |
| a porta não responde | `docker port web` e confira o `0.0.0.0` da app |

| Código | Significa |
|---|---|
| `0` | terminou normalmente: o programa não fica rodando |
| `1` | erro da app |
| `126` / `127` | sem permissão de execução / comando não existe |
| `137` | morto à força: `docker kill`, ou faltou memória |
| `139` | falha de segmentação |
| `143` | parada normal (SIGTERM) |

**Limites:** `--memory 512m --cpus 1 --pids-limit 200`.
**Mais fechado:** `--read-only --tmpfs /tmp --cap-drop ALL --security-opt no-new-privileges`.

> [!WARNING]
> Montar `/var/run/docker.sock` num container dá a ele controle **total** da máquina.

## Pratique

- [ ] Reduza uma imagem sua com duas etapas e anote os tamanhos
- [ ] Mude uma linha do código e confira que o `npm ci` veio do cache
- [ ] Descubra por que um container saiu com código 127

---

[← systemd e logs](02-systemd-e-logs.md) · [Manual](../00-indice.md) · [Compose →](04-compose.md)
