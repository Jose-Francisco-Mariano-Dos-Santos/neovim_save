# Red Team: ferramentas de teste de intrusão

[← Índice](00-indice.md)

> [!NOTE]
> **Você vai precisar:** nada para abrir o painel. Para instalar, o gerenciador de pacotes do
> sistema ou `go`, `cargo`, `pipx`, `gem`, conforme a ferramenta. No **Windows**, a maioria
> roda pela WSL (Linux); o painel marca essas com `◌`.
> **No fim você sabe:** ver num lugar só o que está instalado e o que falta, instalar de
> fonte oficial conferindo o código antes, e abrir cada ferramenta dentro do Neovim.

Um painel que reúne ferramentas de pentest conhecidas e de código aberto —
varredura, web, senhas, exploração e Wi-Fi — mostrando quais já estão neste PC
e instalando as que faltam **de fonte oficial**. Abre com `<leader>H` ou
`:RedTeam`.

> [!WARNING]
> **Use só onde você tem autorização**: seu próprio laboratório, um CTF ou um
> pentest contratado por escrito. Mirar sistemas de terceiros sem permissão é
> crime, mesmo "só para testar".

## Atalhos

Dentro do painel (`<leader>H`):

| Tecla | O que faz |
|---|---|
| `<CR>` | abre a ferramenta (ou instala, se faltar). As que não têm tela própria mostram a ajuda e deixam o terminal aberto |
| `i` | instala de fonte oficial (mostra o comando antes, e os outros caminhos) |
| `g` | abre o repositório no GitHub para **ver o código** |
| `y` | copia o comando de instalação |
| `R` | relatório do que está instalado (também `:RedTeam report`) |
| `f` | filtra: todas, só prontas, só as que faltam |
| `]` / `[` | categoria seguinte / anterior |
| `<Tab>` | troca para o [Blue Team](20-blue-team.md) (defesa) |
| `t` | abre um terminal com as ferramentas no PATH |
| `r` | atualiza a lista (depois de instalar) |
| `?` | lista todas as teclas · `q` fecha |

O sinal na frente diz o estado: `✓` pronta · `○` dá para instalar aqui · `◌`
sem instalação neste sistema (no Windows, use a WSL). À direita de cada categoria,
quantas já estão prontas (`2/7`). Na linha do cursor aparece por onde a ferramenta será instalada (`apt`, `go`, `pipx`…).

## As ferramentas

As categorias seguem a ordem de um teste: reconhecer, entrar, avançar.

| Categoria | Ferramentas |
|---|---|
| Reconhecimento: portas e DNS | Nmap, masscan, Naabu, RustScan, Subfinder, Amass, dnsx, dnsrecon |
| Web: mapear o alvo | httpx, httprobe, gowitness, WhatWeb, wafw00f, katana, hakrawler, gau, waybackurls |
| Web: descobrir conteúdo | ffuf, feroxbuster, Gobuster, dirsearch, Arjun |
| Web: vulnerabilidades | Nuclei, OWASP ZAP, Nikto, WPScan, sqlmap, dalfox (XSS) |
| OSINT, vazamentos e nuvem | TruffleHog, gitleaks, cloud_enum, S3Scanner, Sherlock |
| Interceptação: proxy e pacotes | mitmproxy, wuzz, termshark, tshark, tcpdump, bettercap, Responder, proxychains-ng |
| Wi-Fi | Aircrack-ng, Wifite2, hcxdumptool |
| Senhas, cripto e wordlists | hashcat, John the Ripper, Hydra, hashID, CyberChef, SecLists |
| Active Directory | BloodHound, enum4linux-ng, smbmap, kerbrute, Impacket, Certipy |
| Exploração e pós-exploração | Metasploit, Sliver, NetExec, Evil-WinRM |

São 60 ferramentas. O CyberChef é um site: abre no navegador.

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
`<CR>` em Nmap (ou instale com `i`). No terminal: `nmap -sV -p- <alvo>`.
Para subdomínios, `subfinder -d exemplo.com | httpx` (o `httpx` da ProjectDiscovery; veja
[Problemas comuns](#problemas-comuns)).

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
- **WPScan ou Evil-WinRM param ao compilar**: pela `gem`, no Debian/Ubuntu,
  precisam de `sudo apt install ruby-dev build-essential`.
- **O `httpx` aparece como faltando, mas o comando existe**: é o `httpx` do
  Python, outro programa com o mesmo nome. O painel só conta o da ProjectDiscovery.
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

> [!TIP]
> **A fundo, no manual:** [Portas e DNS](../manual/red-team/01-portas-e-dns.md)
> · [Mapear um site](../manual/red-team/02-mapear-web.md)
> · [Descobrir conteúdo](../manual/red-team/03-descobrir-conteudo.md)
> · [Vulnerabilidades web](../manual/red-team/04-vulnerabilidades-web.md)
> · [OSINT, segredos e nuvem](../manual/red-team/05-osint-segredos-e-nuvem.md)
> · [Proxy e pacotes](../manual/red-team/06-proxy-e-pacotes.md)
> · [Wi-Fi](../manual/red-team/07-wifi.md)
> · [Senhas e wordlists](../manual/red-team/08-senhas-e-wordlists.md)
> · [Active Directory](../manual/red-team/09-active-directory.md)
> · [Exploração](../manual/red-team/10-exploracao.md)

---

[← Anterior: Independência de rede](18-independencia-de-rede.md) · [Índice](00-indice.md) · [Próximo: Blue Team →](20-blue-team.md)
