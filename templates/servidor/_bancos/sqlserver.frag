#@parte servico
  db:
    image: mcr.microsoft.com/mssql/server:2022-latest
    environment:
      ACCEPT_EULA: "Y" # você aceita a licença da Microsoft ao subir este container
      MSSQL_PID: Express # edição grátis também em produção (10 GB por banco)
      MSSQL_SA_PASSWORD: ${DB_PASSWORD:?defina DB_PASSWORD no .env}
    volumes:
      - dados:/var/opt/mssql
    healthcheck:
      # saudável = o banco "app" existe (a imagem não cria banco sozinha: cria aqui na 1ª vez)
      test: ["CMD-SHELL", "/opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -P \"$$MSSQL_SA_PASSWORD\" -C -b -Q \"IF DB_ID('app') IS NULL CREATE DATABASE app\""]
      interval: 10s
      timeout: 10s
      retries: 30
      start_period: 20s
    restart: unless-stopped
#@parte env
      DATABASE_URL: sqlserver://sa:${DB_PASSWORD}@db:1433?database=app&encrypt=disable
#@parte env_spring
      SPRING_DATASOURCE_URL: jdbc:sqlserver://db:1433;databaseName=app;encrypt=false
      SPRING_DATASOURCE_USERNAME: sa
      SPRING_DATASOURCE_PASSWORD: ${DB_PASSWORD}
#@parte dotenv
# o SQL Server exige maiúscula, minúscula e número na senha
DB_PASSWORD=Aa1{{_senha_}}
#@parte cliente
docker compose exec db sh -c '/opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -P "$MSSQL_SA_PASSWORD" -C -d app'
