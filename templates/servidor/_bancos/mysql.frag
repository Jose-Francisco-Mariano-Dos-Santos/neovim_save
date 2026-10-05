#@parte servico
  db:
    image: mysql:8.4
    environment:
      MYSQL_DATABASE: app
      MYSQL_USER: app
      MYSQL_PASSWORD: ${DB_PASSWORD:?defina DB_PASSWORD no .env}
      MYSQL_RANDOM_ROOT_PASSWORD: "yes" # a senha do root sai uma vez nos logs do banco
    volumes:
      - dados:/var/lib/mysql
    healthcheck:
      # por TCP: na 1ª vez o MySQL sobe um servidor provisório que só atende pelo socket
      test: ["CMD-SHELL", "mysqladmin ping -h 127.0.0.1 -u app -p$$MYSQL_PASSWORD --silent"]
      interval: 5s
      timeout: 3s
      retries: 20
    restart: unless-stopped
#@parte env
      DATABASE_URL: mysql://app:${DB_PASSWORD}@db:3306/app
#@parte env_spring
      SPRING_DATASOURCE_URL: jdbc:mysql://db:3306/app
      SPRING_DATASOURCE_USERNAME: app
      SPRING_DATASOURCE_PASSWORD: ${DB_PASSWORD}
#@parte dotenv
DB_PASSWORD={{_senha_}}
#@parte cliente
docker compose exec db sh -c 'mysql -u app -p"$MYSQL_PASSWORD" app'
