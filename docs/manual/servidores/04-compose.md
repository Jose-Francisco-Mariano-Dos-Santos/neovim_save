# Docker Compose

[← Manual](../00-indice.md) · Guia: [Docker e Kubernetes](../../guias/13-docker-e-kubernetes.md#receita-containerizar-um-projeto)

> [!NOTE]
> `<leader>kdc` roda `up`, `down`, `logs` e `build` do `compose.yaml` mais próximo. A
> stack do servidor (`<leader>kx`) também é um compose.

## Um arquivo que aguenta produção

```yaml
services:
  api:
    build: .
    restart: unless-stopped
    env_file: .env
    ports: ["127.0.0.1:8080:8080"]
    depends_on:
      db: { condition: service_healthy }
    healthcheck:
      test: ["CMD", "curl", "-fsS", "http://localhost:8080/health"]
      interval: 10s
      timeout: 3s
      retries: 5
      start_period: 20s
    logging:
      options: { max-size: 10m, max-file: "3" }

  db:
    image: postgres:16
    restart: unless-stopped
    environment:
      POSTGRES_PASSWORD: ${DB_PASSWORD:?defina no .env}
    volumes: ["dados:/var/lib/postgresql/data"]
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U postgres"]
      interval: 5s
      retries: 10

volumes:
  dados:
```

| Linha | Evita |
|---|---|
| `condition: service_healthy` | a app subir antes do banco aceitar conexão |
| `${VAR:?mensagem}` | subir sem a variável: para e avisa. `${VAR:-padrão}` usa um padrão |
| `max-size` | o log encher o disco |
| `127.0.0.1:` | expor a porta |
| sem `ports` no `db` | o banco só existe para a `api` |

O teste de saúde roda **dentro** do container: o `curl` precisa existir na imagem.

## Comandos

| Comando | Faz |
|---|---|
| `docker compose up -d --build` | constrói e sobe o que mudou |
| `docker compose up -d --wait` | só volta quando estiver saudável |
| `docker compose ps` · `logs -f api` | estado · log de um serviço |
| `docker compose exec api sh` | entra no que roda |
| `docker compose run --rm api npm test` | container novo para uma tarefa |
| `docker compose config` | o arquivo final, com as variáveis já trocadas (**mostra senhas**) |
| `docker compose restart api` | reinicia, mas **não** relê o `.env`: use `up -d` |
| `docker compose up -d --force-recreate api` | recria |
| `docker compose down` | remove containers e rede; os dados ficam |

> [!WARNING]
> `docker compose down -v` apaga os **volumes**: o banco inteiro vai embora.

## Desenvolvimento e produção

`compose.override.yaml` é somado sozinho ao `compose.yaml`. Deixe nele só o que é do seu PC:

```yaml
services:
  api:
    command: npm run dev
    volumes: ["./src:/app/src"]
```

No servidor, escolha os arquivos: `docker compose -f compose.yaml -f compose.prod.yaml up -d`.

**Serviços opcionais** com `profiles`:

```yaml
  adminer:
    image: adminer
    profiles: [ferramentas]
```

Só sobe com `docker compose --profile ferramentas up -d`.

**Recarregar ao salvar** (`docker compose watch`):

```yaml
    develop:
      watch:
        - { action: sync, path: ./src, target: /app/src }
        - { action: rebuild, path: package.json }
```

**Não repetir** com âncoras do YAML:

```yaml
x-comum: &comum
  restart: unless-stopped
  logging: { options: { max-size: 10m } }
services:
  api: { <<: *comum, image: app }
  fila: { <<: *comum, image: app, command: node fila.js }
```

## Enganos comuns

| Sintoma | Causa |
|---|---|
| a app não acha `localhost:5432` | dentro do compose o host é o nome do serviço: `db:5432` |
| troquei a senha do Postgres e não mudou | ela só vale na **criação** do volume; mude com `ALTER USER` |
| mudei o código e nada | faltou `--build` |
| "port is already allocated" | outro programa usa a porta: `<leader>kp` mostra qual |

## Pratique

- [ ] Faça a app esperar o banco ficar saudável
- [ ] Rode `config` sem uma variável obrigatória e leia o aviso
- [ ] Separe o que é do seu PC num `compose.override.yaml`

---

[← Docker](03-docker.md) · [Manual](../00-indice.md) · [Kubernetes →](05-kubernetes.md)
