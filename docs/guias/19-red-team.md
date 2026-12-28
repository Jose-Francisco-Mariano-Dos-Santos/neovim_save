# Red Team: ferramentas de teste de intrusão

[← Índice](00-indice.md)

Um painel que reúne ferramentas de pentest conhecidas e de código aberto —
varredura, web, senhas, exploração e Wi‑Fi — mostrando quais já estão neste PC
e instalando as que faltam **de fonte oficial**. Abre com `<leader>H` ou
`:RedTeam`.

> **Use só onde você tem autorização**: seu próprio laboratório, um CTF ou um
> pentest contratado por escrito. Mirar sistemas de terceiros sem permissão é
> crime, mesmo "só para testar".

## Você vai precisar

- Nada para abrir o painel. Para instalar as ferramentas, conforme a escolhida:
  o gerenciador de pacotes do sistema (apt/brew/choco), ou `go`, `cargo` ou
  `pipx` — o painel avisa qual falta e mostra o comando antes de rodar.
- No **Windows**, a maioria roda pela WSL (Linux); o painel marca essas com `◌`.

## No fim você sabe

- ver, num lugar só, o que está instalado e o que falta;
- instalar uma ferramenta de fonte oficial, conferindo o código antes;
- abrir a TUI/console de cada uma dentro do Neovim.

## Atalhos

Dentro do painel (`<leader>H`):

| Tecla | O que faz |
|---|---|
| `<CR>` | abre a ferramenta (ou instala, se faltar) |
| `i` | instala de fonte oficial (mostra o comando antes) |
| `g` | abre o repositório no GitHub para **ver o código** |
| `t` | abre um terminal com as ferramentas no PATH |
| `r` | atualiza a lista (depois de instalar) |
| `?` | lista todas as teclas · `q` fecha |

O sinal na frente diz o estado: `✓` pronta · `○` dá para instalar aqui · `◌`
só pela WSL.

## As ferramentas

| Grupo | Ferramentas |
|---|---|
| Reconhecimento | nmap, masscan, naabu, subfinder, amass, dnsx, dnsrecon, httpx |
| Web (varredura e crawling) | nuclei, OWASP ZAP, nikto, wpscan, sqlmap, ffuf, feroxbuster, gobuster, dirsearch, katana, hakrawler, gau, waybackurls, wuzz |
| OSINT e vazamentos | trufflehog, gitleaks, whatweb, wafw00f, cloud_enum, s3scanner |
| Interceptação (proxy e pacotes) | mitmproxy, termshark, tshark, tcpdump, bettercap, responder, proxychains‑ng |
| Payloads e fuzzing | dalfox (XSS), httprobe |
| Senhas e cripto | hashcat, john, hydra, hashID, CyberChef |
| Wi‑Fi | aircrack‑ng, wifite2, hcxdumptool |
| Exploração e Active Directory | metasploit, sliver, NetExec, impacket, BloodHound, smbmap, enum4linux‑ng, kerbrute, Evil‑WinRM, Certipy |
| Alvos e listas | SecLists (wordlists) |

São ~56 ferramentas. O painel mostra `✓`/`○`/`◌`; `R` gera um relatório do que
está instalado, `y` copia o comando de instalação, `g` abre o repositório.

## Como a instalação é segura

- **Só fontes oficiais**: o gerenciador de pacotes do sistema, `go install` /
  `cargo install` / `pipx install` do endereço oficial do projeto, ou o
  instalador que o próprio projeto publica. Nenhum repositório é clonado às
  cegas, e nenhum comando é um `curl | bash` de domínio desconhecido.
- **Você confere antes**: `g` abre o repositório no GitHub, e `i` mostra o
  comando exato (dá para editar) antes de rodar.
- Mesmo assim, uma ferramenta de pentest é feita para atacar: rode em uma
  máquina de teste (uma VM ou um container), não na sua máquina principal.

## Receitas

**Mapear o que um alvo expõe (recon).** `<leader>H` → em "Reconhecimento",
`<CR>` em `nmap` (ou instale com `i`). No terminal: `nmap -sV -p- <alvo>`.
Para subdomínios, `subfinder -d exemplo.com | httpx`.

**Procurar vulnerabilidades conhecidas num site.** Instale `nuclei`, depois
`nuclei -u https://exemplo.com`. Para achar diretórios escondidos, `ffuf` ou
`feroxbuster`.

**Testar senhas de um hash que você capturou no lab.** `hashcat` (GPU) ou
`john`. Ex.: `hashcat -m 0 hash.txt rockyou.txt`.

**Ver o código antes de instalar.** Em cima de qualquer ferramenta, `g` abre o
repositório oficial no navegador.

## Problemas comuns

- **"Precisa de 'go' instalado"** (ou cargo/pipx): o painel avisa quando o
  instalador daquela ferramenta depende de algo que não está no PATH. Instale a
  dependência primeiro (Go, Rust/cargo, pipx).
- **No Windows aparece `◌`**: aquela ferramenta não tem instalação direta no
  Windows; use pela WSL (uma distro Linux dentro do Windows).
- **`bettercap` pede root**: captura de rede precisa de administrador; o comando
  já usa `sudo`.

## Ideias para mostrar

- Monte um laboratório com uma VM propositalmente vulnerável (por exemplo, as do
  projeto *Metasploitable* ou máquinas de CTF) e grave um recon completo:
  `nmap` → `nuclei` → `ffuf`, tudo a partir do painel.
- Compare o resultado com o guia de [Analisar programas](04-analisar-programas.md)
  para entender o binário que você achou.

---

[← Analisar programas](04-analisar-programas.md) · [Índice](00-indice.md) · [Primeiros passos →](01-primeiros-passos.md)
