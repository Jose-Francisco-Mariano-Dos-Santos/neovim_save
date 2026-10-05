#@parte servico
  db:
    image: mongo:8
    environment:
      MONGO_INITDB_ROOT_USERNAME: app
      MONGO_INITDB_ROOT_PASSWORD: ${DB_PASSWORD:?defina DB_PASSWORD no .env}
    volumes:
      - dados:/data/db
    healthcheck:
      test: ["CMD-SHELL", "mongosh --quiet -u app -p \"$$MONGO_INITDB_ROOT_PASSWORD\" --eval 'db.adminCommand({ping: 1}).ok' | grep -q 1"]
      interval: 5s
      timeout: 5s
      retries: 20
    restart: unless-stopped
#@parte env
      MONGODB_URL: mongodb://app:${DB_PASSWORD}@db:27017/app?authSource=admin
#@parte env_spring
      MONGODB_URL: mongodb://app:${DB_PASSWORD}@db:27017/app?authSource=admin
#@parte dotenv
DB_PASSWORD={{_senha_}}
#@parte cliente
docker compose exec db sh -c 'mongosh -u app -p "$MONGO_INITDB_ROOT_PASSWORD" app'
