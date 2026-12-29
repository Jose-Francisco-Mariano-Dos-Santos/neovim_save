# Caddy, domínio e HTTPS

[← Manual](../00-indice.md) · Guia: [Publicar](../../guias/06-publicar.md#as-5-formas-de-publicar)

> [!NOTE]
> O Caddy fica na frente das apps: recebe na 80 e na 443, cuida do certificado e
> entrega para a porta certa. O `<leader>kx` instala e o `<leader>kw` escreve a regra de
> cada app; esta página é para ir além disso.

## Os três passos do HTTPS

1. O domínio aponta para o servidor: `dig +short app.exemplo.com` mostra o IP dele.
2. As portas **80 e 443** estão abertas: no ufw **e** no painel do provedor.
3. O Caddy pede o certificado sozinho e renova sozinho.

Faltou um dos dois primeiros? O certificado não sai, e o motivo está no log do Caddy.

## Caddyfile

```caddyfile
{
	email voce@exemplo.com
}

app.exemplo.com {
	encode zstd gzip
	reverse_proxy 127.0.0.1:8080
}

www.exemplo.com {
	redir https://exemplo.com{uri} permanent
}

exemplo.com {
	root * /srv/site
	try_files {path} /index.html
	file_server
}
```

O `try_files` é o que faz React, Vue e Angular funcionarem ao recarregar uma página interna.

**Front e API no mesmo domínio**, com o que mais se usa em volta:

```caddyfile
loja.exemplo.com {
	request_body {
		max_size 10MB
	}
	handle /api/* {
		reverse_proxy 127.0.0.1:8080 127.0.0.1:8081 {
			health_uri /health
		}
	}
	handle /admin/* {
		basic_auth {
			ana HASH
		}
		reverse_proxy 127.0.0.1:9000
	}
	handle {
		root * /srv/loja
		try_files {path} /index.html
		file_server
	}
	log {
		output file /var/log/caddy/loja.log
	}
}
```

| Trecho | Faz |
|---|---|
| dois endereços no `reverse_proxy` | divide os pedidos entre as cópias |
| `health_uri` | tira do ar a cópia que não responde |
| `basic_auth` | pede senha; o HASH sai de `caddy hash-password` |
| `handle_path /api/*` no lugar de `handle` | tira o `/api` antes de entregar à app |
| `handle` sem caminho | tudo que não casou com os de cima |

> [!TIP]
> O Caddyfile exige a `{` no **fim da linha** e a `}` sozinha: um bloco inteiro numa
> linha só dá erro.

## Cabeçalhos de segurança

```caddyfile
header {
	Strict-Transport-Security "max-age=31536000"
	X-Content-Type-Options nosniff
	Referrer-Policy strict-origin-when-cross-origin
	-Server
}
```

> [!WARNING]
> `Strict-Transport-Security` faz o navegador **recusar** HTTP naquele domínio pelo
> prazo todo. Comece com `max-age=300` e só aumente quando o HTTPS estiver firme.

## Comandos

| Comando | Faz |
|---|---|
| `caddy validate --config Caddyfile` | confere |
| `caddy fmt --overwrite Caddyfile` | formata |
| `caddy reload --config Caddyfile` | aplica **sem** derrubar conexões |
| `caddy file-server --browse --listen 127.0.0.1:8000` | serve a pasta atual |

Na stack desta config, o Caddy roda em container: use `docker compose exec` em `~/stack`.
O arquivo é gerado pelo Neovim: mude pelo painel, porque o próximo **Aplicar** o reescreve.

## Não funciona

| Sintoma | Causa |
|---|---|
| `502 Bad Gateway` | a app não está nessa porta, ou caiu |
| certificado não sai | DNS ainda antigo, porta 80 fechada, ou proxy da Cloudflare na frente |
| `too many certificates` | limite do Let's Encrypt: teste com `acme_ca https://acme-staging-v02.api.letsencrypt.org/directory` |
| laço de redirecionamento | Cloudflare em modo *Flexible*: mude para *Full (strict)* |
| a app gera links `http://` | ela precisa confiar no `X-Forwarded-Proto` (no Express: `trust proxy`) |

## Pratique

- [ ] Sirva um site e uma API no mesmo domínio
- [ ] Valide o arquivo antes de recarregar
- [ ] Derrube a app e veja o `502`

---

[← Kubernetes](05-kubernetes.md) · [Manual](../00-indice.md) · [GitHub Actions →](07-github-actions.md)
