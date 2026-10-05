#@parte servico
  db:
    image: postgres:18
    environment:
      POSTGRES_USER: app
      POSTGRES_PASSWORD: ${DB_PASSWORD:?defina DB_PASSWORD no .env}
      POSTGRES_DB: app
    volumes:
      - dados:/var/lib/postgresql # Postgres 18+: a pasta mudou (não use .../data)
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U app -d app"]
      interval: 5s
      timeout: 3s
      retries: 10
    restart: unless-stopped
#@parte env
      DATABASE_URL: postgresql://app:${DB_PASSWORD}@db:5432/app
#@parte env_spring
      SPRING_DATASOURCE_URL: jdbc:postgresql://db:5432/app
      SPRING_DATASOURCE_USERNAME: app
      SPRING_DATASOURCE_PASSWORD: ${DB_PASSWORD}
#@parte dotenv
DB_PASSWORD={{_senha_}}
#@parte cliente
docker compose exec db psql -U app app
