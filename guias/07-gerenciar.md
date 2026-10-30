# Gerenciar servidores e apps

[← Índice](00-indice.md)

## O painel: `<leader>ks`

Uma tela que responde: quais servidores existem e estão no ar, quantos containers
rodam, quais apps estão publicadas (e se respondem), o que este PC mostra na rede.

| Ícone | Significa |
|---|---|
| `●` | no ar, respondendo |
| `○` | fora, parado, sem resposta |
| `◐` | atenção: responde, mas falta algo (sem chave SSH, container parado) |
| `◌` | privado (só por túnel) |

| Tecla | Faz |
|---|---|
| `Enter` | no servidor: menu dele · na app: menu de deploy · na porta: copia o endereço |
| `o` / `y` | abre no navegador / copia o endereço |
| `w` / `x` / `t` | publicar o projeto atual / containers / túneis |
| `d` | remover o servidor ou a app selecionada (pergunta como) |
| `a` / `r` | atualizar sozinho a cada 30 s / agora |
| `?` | ajuda |

## O dia a dia de uma app publicada

Abra um arquivo do projeto e `<leader>kw`:

| Opção | Quando |
|---|---|
| **▶ Deploy agora** | mudou o código (envia só o que mudou, reconstrói, reinicia) |
| **Logs ao vivo** | algo deu errado; veja o erro na hora |
| **Editar .env de produção** | trocar uma chave de API, uma URL (o deploy nunca sobrescreve) |
| **Bancos desta app** | passou a usar Redis, por exemplo |
| **Mudar forma de publicar** | de sslip.io para domínio próprio |
| **Remover** | só da lista, desligar no servidor, ou desligar e apagar tudo |

## Mexer no servidor sem decorar comando

Menu do servidor (`<leader>kr` → servidor, ou `Enter` nele no painel):

| Opção | Mostra |
|---|---|
| Status | carga, memória, disco, rede, processos que mais gastam |
| Portas escutando | o que está aberto lá |
| Docker | logs, shell no container, reiniciar, uso de CPU/memória |
| Serviços (systemd) | status, logs, reiniciar |
| Firewall (ufw) | regras, liberar porta ou IP |
| Abrir SSH | um terminal lá |

Um comando rápido com a saída numa janela: `<leader>ko` (ex.: `df -h`, `docker ps`).
Na janela, `r` repete, `h` mostra o histórico daquele servidor.

## Ver o banco do servidor no seu PC

1. `<leader>kx` → **Abrir um banco no editor** → escolha (Postgres, MySQL, Mongo…).
2. O Neovim abre um túnel SSH, lê a senha no servidor e abre o `<leader>D` já conectado.
3. Rode consultas como se o banco fosse local. A senha fica só na memória desta sessão.

Nenhuma porta de banco fica aberta na internet: tudo passa pelo SSH.

## Saber quando cai

1. `<leader>km` → `A` → cadastre `https://sua-app/health` (ou `IP:5432` para um banco).
2. `m` liga o **monitor**: checa a cada 60 s, **avisa quando cai e quando volta**, e a
   barra de status mostra `󰒍 N fora`.

## O que este PC está expondo

`<leader>kz` lista tudo que está aberto: links temporários, Live Server na rede,
SSH deste PC, apps em `0.0.0.0`, containers publicados.

| Símbolo | Risco |
|---|---|
| `✖` | alto: na internet, ou SSH aceitando senha |
| `▲` | médio: aberto na rede local |
| `●` | baixo: só neste PC |

`x` fecha, `+` dá mais 30 min, `X` fecha tudo. Um vigia avisa quando algo fica
aberto na rede por mais de 2 horas.

## Entrar neste PC de outro aparelho

- `<leader>kh`: liga o SSH **só com chave**, só para a rede local, com prazo.
- `<leader>kA`: quem pode entrar (chaves autorizadas): ver, adicionar, remover.
- Fora de casa: `<leader>kh` → **Acesso de outra rede** (link de 1 hora pela porta 443).

## Rotina de 5 minutos por semana

1. `<leader>ks`: tudo `●`? Algum `◐`?
2. Menu de cada servidor → **Status**: disco acima de 80%? Limpe imagens velhas
   (`<leader>ko` → `docker system prune -f`).
3. `<leader>kz`: nada aberto que você esqueceu.
4. `<leader>kw` → **Logs** das apps principais: erros repetidos?

## Ideias para mostrar

- Print do `<leader>ks` com 3 apps `●` em formas de publicar diferentes: mostra
  que você sabe operar, não só programar.
- Escreva um "runbook" em markdown (o que fazer quando a app cai) com os atalhos
  acima: é o tipo de documento que equipes de verdade mantêm.
