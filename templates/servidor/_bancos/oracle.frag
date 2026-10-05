#@parte servico
  db:
    image: gvenzl/oracle-free:23-slim # Oracle Database Free: até 2 CPUs, 2 GB de RAM e 12 GB de dados
    environment:
      ORACLE_PASSWORD: ${DB_PASSWORD:?defina DB_PASSWORD no .env}
      APP_USER: app
      APP_USER_PASSWORD: ${DB_PASSWORD}
    volumes:
      - dados:/opt/oracle/oradata
    healthcheck:
      # saudável = o usuário "app" entra no banco FREEPDB1 (PRON||TO: a palavra só aparece se a consulta rodou)
      test: ["CMD-SHELL", "echo \"select 'PRON'||'TO' from dual;\" | sqlplus -s -L app/\"$$APP_USER_PASSWORD\"@//localhost:1521/FREEPDB1 | grep -q PRONTO"]
      interval: 10s
      timeout: 10s
      retries: 60 # em máquina fraca a 1ª subida passa de 5 minutos
      start_period: 60s
    restart: unless-stopped
#@parte env
      DATABASE_URL: oracle://app:${DB_PASSWORD}@db:1521/FREEPDB1
#@parte env_spring
      SPRING_DATASOURCE_URL: jdbc:oracle:thin:@//db:1521/FREEPDB1
      SPRING_DATASOURCE_USERNAME: app
      SPRING_DATASOURCE_PASSWORD: ${DB_PASSWORD}
#@parte dotenv
# começa com letra: o Oracle não aceita senha que começa com número
DB_PASSWORD=o{{_senha_}}
#@parte cliente
docker compose exec db sh -c 'sqlplus app/"$APP_USER_PASSWORD"@//localhost:1521/FREEPDB1'
