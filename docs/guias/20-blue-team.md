# Blue Team: ferramentas de defesa

[← Índice](00-indice.md)

> [!NOTE]
> **Você vai precisar:** nada para abrir o painel. Para instalar, o gerenciador de pacotes do
> sistema ou `go`, `cargo`, `pipx`: o painel escolhe o que já funciona neste PC. As que
> olham o sistema inteiro (Lynis, NetHogs…) pedem a senha de administrador.
> **No fim você sabe:** tirar uma nota de segurança do seu PC e o que melhorar, ver qual
> programa está falando com a internet agora e achar dependências com falha conhecida.

O outro lado do [Red Team](19-red-team.md): auditar e endurecer o seu PC,
detectar invasão, vigiar a rede, ler logs, investigar um incidente e achar falhas
no seu próprio código. Abre com `<leader>A` ou `:BlueTeam`.

## Atalhos

As teclas são as mesmas do Red Team, e `<Tab>` alterna entre os dois.

| Tecla | O que faz |
|---|---|
| `<CR>` | abre a ferramenta (ou instala, se faltar) |
| `i` | instala de fonte oficial (mostra o comando antes) |
| `y` | copia o comando de instalação |
| `g` | abre o repositório no GitHub |
| `f` | filtra: todas, só prontas, só as que faltam |
| `]` / `[` | categoria seguinte / anterior |
| `R` | relatório (também `:BlueTeam report`) |
| `t` | abre um terminal |
| `?` | lista todas as teclas · `q` fecha |

## As ferramentas

| Categoria | Ferramentas |
|---|---|
| Auditar e endurecer este PC | Lynis, OpenSCAP, ssh-audit, testssl.sh, sslscan, checksec |
| Detectar invasão neste PC | ClamAV, Unhide, AIDE, Fail2ban, CrowdSec, auditd |
| Vigiar a rede | Suricata, Sniffnet, bandwhich, NetHogs |
| Logs e caça a ameaças | lnav, GoAccess, sigma-cli, Chainsaw |
| Forense | Volatility 3, The Sleuth Kit, Plaso, TestDisk, ExifTool, hashdeep |
| Análise de malware | YARA, capa, FLOSS, oletools, binwalk |
| Código, dependências e containers | Semgrep, Bandit, OSV-Scanner, pip-audit, Grype, Syft, Checkov, zizmor |
| Proteger segredos | age, SOPS, cosign, KeePassXC (CLI) |

São 43 ferramentas. Para capturar pacotes (tshark, termshark) e procurar segredos
vazados (gitleaks, TruffleHog), veja o painel do Red Team: servem aos dois lados.

## Receitas

**Dar uma nota para este PC.** `<leader>A` → Lynis → `i` para instalar e `<CR>`
para rodar. No fim aparecem o *Hardening index* e a lista de sugestões.

**Quem está usando a minha rede?** NetHogs (por programa) ou bandwhich (por
programa e endereço).

**Meu projeto depende de algo com falha?** Na pasta do projeto:
`osv-scanner scan source -r .` (várias linguagens) ou `pip-audit -r requirements.txt`
(Python).

**Conferir um servidor meu.** `ssh-audit meu-servidor.com` para o SSH e
`testssl meu-servidor.com` para o HTTPS.

**Guardar um `.env` no git sem vazar.** SOPS com uma chave do age:
`age-keygen -o chave.txt` e `sops encrypt --age <chave pública> .env`.

## Problemas comuns

- **Instalei e ficou um serviço ligado**: Fail2ban, CrowdSec, Suricata, auditd e
  ClamAV (freshclam) instalam um. A prévia avisa. Para desligar:
  `sudo systemctl disable --now <serviço>`.
- **O AIDE acusa muita coisa**: a base precisa ser criada com o sistema limpo
  (`sudo aideinit`) e refeita depois de atualizar o sistema.
- **Precisa de `cargo`** (Sniffnet, bandwhich): instale o Rust antes.

## Ideias para mostrar

- Rode o Lynis, aplique três sugestões e mostre a nota antes e depois.
- Numa VM sua, ataque com o [Red Team](19-red-team.md) e veja o que o Suricata e o
  Fail2ban registram.

> [!TIP]
> **A fundo, no manual:** [Auditar e endurecer](../manual/blue-team/01-auditar-e-endurecer.md) · [Detectar invasão](../manual/blue-team/02-detectar-invasao.md) · [Vigiar a rede](../manual/blue-team/03-vigiar-a-rede.md) · [Logs e caça](../manual/blue-team/04-logs-e-caca.md)
> · [Forense](../manual/blue-team/05-forense.md)
> · [Análise de malware](../manual/blue-team/06-analise-de-malware.md)
> · [Código e dependências](../manual/blue-team/07-codigo-e-dependencias.md)
> · [Proteger segredos](../manual/blue-team/08-proteger-segredos.md)

---

[← Anterior: Red Team](19-red-team.md) · [Índice](00-indice.md)
