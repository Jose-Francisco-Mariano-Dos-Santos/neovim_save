# Publicar

[← Índice](00-indice.md)

## Qual caminho

| Quem precisa ver | Por quanto tempo | Use |
|---|---|---|
| Você, no celular, mesma rede | agora | [Mostrar no celular](05-web-e-apis.md#mostrar-no-celular) |
| Alguém de fora | horas | link temporário: `<leader>ke` ([receita](#receita-link-temporário-em-2-minutos)) |
| Qualquer pessoa | sempre | servidor (VPS) + `<leader>kw` ([receita](#receita-vps-do-zero-até-https)) |
| Só você, de qualquer lugar | sempre | VPS em modo **Privado** + túnel ([receita](#receita-painel-privado)) |

## Receita: link temporário em 2 minutos

Sem servidor, sem conta, sem abrir porta no roteador.

1. Rode a app (ex.: `npm run dev` na 5173).
2. `<leader>ke` → **App (porta)** → escolha 5173 → prazo (ex.: 1 hora).
3. Em ~10 s o link `https://….trycloudflare.com` está **copiado**. Mande.
4. Ao vencer, o Neovim pergunta se fecha (sem resposta, fecha sozinho).

Para **arquivos** (fotos, um executável, um PDF): `<leader>ke` → **Pasta**. Só
aquela pasta, só leitura, com um código aleatório no endereço; arquivos ocultos
(`.env`, `.git`) nunca são servidos.

Tudo que está aberto fica em `<leader>kz`, com `x` para fechar na hora.

## Receita: VPS do zero até HTTPS

A VPS grátis da Oracle (Free Tier) serve bem. Qualquer servidor Linux com SSH também.

**1. Ter o servidor**
- Com o `oci` configurado: `<leader>kv` cria a VPS e já a cadastra.
- Sem ele: crie pelo painel da Oracle (o `<leader>kv` mostra onde clicar) e
  cadastre em `<leader>kr` → **+ Adicionar servidor** (só o IP no campo host).
- No menu do servidor: **Copiar minha chave SSH**.

**2. Preparar** — `<leader>kb`, na ordem, aceitando cada prévia com `<CR>`:

| Passo | Por quê |
|---|---|
| Usuário com sudo + chave | não trabalhar como root; diga **sim** para usá-lo daqui para frente |
| Endurecer SSH | sem senha e sem root: robôs param de tentar |
| Firewall: SSH + 80/443 | só o necessário aberto |
| fail2ban | bloqueia quem erra a senha 5 vezes |
| Docker + Compose | onde as apps e bancos vão rodar |

Na Oracle, abra 80/443 **também** na Security List: menu do servidor →
**Oracle Cloud: abrir portas**.

**3. Publicar** — abra um arquivo do projeto e `<leader>kw`:
1. nome da app, servidor, **Container**;
2. porta em que a app escuta (detecta o padrão);
3. bancos que ela usa (ex.: Postgres; ela recebe `DATABASE_URL` sozinha);
4. forma de publicar: **Sem domínio, com HTTPS (sslip.io)**;
5. primeiro deploy: sim.

No fim: **"No ar: https://app.1-2-3-4.sslip.io"**.

**Atualizar depois:** mudou o código, `<leader>kw` → **▶ Deploy agora**.

## Receita: domínio próprio

1. No painel do domínio (Registro.br, Cloudflare…), crie um registro **A**:
   nome `api` (ou `@`), valor = IP do servidor. Na Cloudflare, nuvem **cinza**.
2. `<leader>kw` → **Mudar forma de publicar** → **Domínio próprio + HTTPS** → `api.seusite.com.br`.
3. Deploy. O certificado sai sozinho assim que o DNS responder.

Quer **nenhuma porta aberta** no servidor? Use **Cloudflare Tunnel** (passo a passo no
[README](../README.md#3-cloudflare-tunnel--sem-abrir-portas)).

## Receita: painel privado

Para um painel de administração, um banco, um ambiente de testes:

1. `<leader>kw` → forma **Privado**: a app escuta só em `127.0.0.1` do servidor.
2. `<leader>kt` → novo túnel para a porta da app.
3. `http://localhost:<porta>` no seu PC, enquanto o túnel estiver ligado.

## Antes de publicar, confira

| Item | Por quê |
|---|---|
| A app escuta em `0.0.0.0` ou lê `PORT` | senão o container não recebe nada (os templates já fazem) |
| Segredos em `.env`, não no código | o deploy **não envia** `.env`; o de produção se edita em `<leader>kw` → **Editar .env** |
| Rota `/health` | o monitor e você sabem se está vivo ([Gerenciar](07-gerenciar.md#saber-quando-cai)) |
| `<leader>aR` no código | uma revisão antes de expor ([IA](08-ia-e-estudo.md)) |

## Ideias para mostrar

- Link HTTPS no README do projeto + badge "no ar": quem avalia clica e vê.
- Mesma VPS, várias apps: portfólio, API, painel privado. Cada uma com uma forma
  de publicar diferente, todas no `<leader>ks`.
- Página de status: veja [Ideias de projetos](09-ideias-de-projetos.md#página-de-status-dos-seus-serviços).
