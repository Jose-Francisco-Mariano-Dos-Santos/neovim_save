#@parte servico
  db:
    image: cassandra:5
    # liga o login com senha (a imagem vem sem) antes de subir o banco
    command:
      - bash
      - -c
      - |
        sed -i -e 's/^authenticator:.*/authenticator: PasswordAuthenticator/' \
               -e 's/^authorizer:.*/authorizer: CassandraAuthorizer/' /etc/cassandra/cassandra.yaml
        exec docker-entrypoint.sh cassandra -f
    environment:
      MAX_HEAP_SIZE: 512M # sem isto o Cassandra reserva 1/4 da memória da máquina
      HEAP_NEWSIZE: 128M
      APP_PASSWORD: ${DB_PASSWORD:?defina DB_PASSWORD no .env}
    volumes:
      - dados:/var/lib/cassandra
    healthcheck:
      # saudável = o usuário "app" entra. Na 1ª vez cria o usuário e o keyspace
      # e desliga o login padrão (cassandra/cassandra).
      test:
        - CMD-SHELL
        - |
          q() { cqlsh -u "$$1" -p "$$2" -e "$$3" >/dev/null 2>&1; }
          q app "$$APP_PASSWORD" "SELECT now() FROM system.local" && exit 0
          q cassandra cassandra "CREATE ROLE IF NOT EXISTS app WITH PASSWORD = '$$APP_PASSWORD' AND LOGIN = true AND SUPERUSER = true" || exit 1
          q app "$$APP_PASSWORD" "ALTER ROLE cassandra WITH LOGIN = false; CREATE KEYSPACE IF NOT EXISTS app WITH replication = {'class': 'SimpleStrategy', 'replication_factor': 1}"
          exit 1
      interval: 10s
      timeout: 30s
      retries: 30
      start_period: 60s
    restart: unless-stopped
#@parte env
      CASSANDRA_HOSTS: db
      CASSANDRA_PORT: "9042"
      CASSANDRA_DC: datacenter1
      CASSANDRA_KEYSPACE: app
      CASSANDRA_USER: app
      CASSANDRA_PASSWORD: ${DB_PASSWORD}
#@parte env_spring
      CASSANDRA_HOSTS: db
      CASSANDRA_PORT: "9042"
      CASSANDRA_DC: datacenter1
      CASSANDRA_KEYSPACE: app
      CASSANDRA_USER: app
      CASSANDRA_PASSWORD: ${DB_PASSWORD}
#@parte dotenv
DB_PASSWORD={{_senha_}}
#@parte cliente
docker compose exec db sh -c 'cqlsh -u app -p "$APP_PASSWORD" -k app'
