# Quando algo dá errado

[← Índice](00-indice.md)

> **Você vai precisar:** só deste guia.
> **No fim você sabe:** onde olhar primeiro, como achar a causa por sintoma e
> como voltar a um estado que funciona.

## Primeiro, olhe aqui

| Ferramenta | Mostra |
|---|---|
| `<leader>n` | o histórico de avisos: o erro que apareceu no canto e sumiu |
| `:messages` | as mensagens do Neovim desta sessão |
| `:DevCheck` | programas do sistema que faltam (com ✗) |
| `:checkhealth` | diagnóstico geral; `:checkhealth vim.lsp` só dos servidores de linguagem |
| `:LspInfo` | quais servidores de linguagem estão ligados neste arquivo |
| `:Mason` | servidores de linguagem e formatadores instalados |
| `:Lazy` | plugins (com erro aparecem em vermelho) |

**Voltar a um estado que funciona:**
- plugins quebraram depois de atualizar → `:Lazy restore` (volta às versões do `lazy-lock.json`);
- mudou um arquivo da config e quebrou → `git diff` / `git checkout -- arquivo` na pasta da config;
- algo estranho só nesta sessão → feche e abra o Neovim.

## Por sintoma

### O editor

| Sintoma | Causa provável | O que fazer |
|---|---|---|
| Ícones viram quadrados | falta a Nerd Font no terminal | instale (`:DevCheck`) **e** escolha nas preferências do terminal |
| Os atalhos param de responder | o terminal de baixo está com o teclado (o programa ainda roda) | `Esc` `Esc`; ao terminar, o foco volta sozinho |
| Um grupo de atalhos não aparece | depende de um programa ou tipo de arquivo | `<leader>m` precisa do `cmake`; `<leader>j` só em `.java` com `java` instalado; `<leader>kk9` precisa do k9s |
| Copiar não vai para a área de transferência | falta o programa de clipboard | Linux: `xclip`/`wl-clipboard` · Windows: `win32yank` (`:DevCheck`, Essencial) |
| Abrir arquivos ficou lento | algum plugin pesado | `:Lazy profile` mostra quem; [Desempenho](16-personalizar-e-por-dentro.md#desempenho) |

### Código e servidores de linguagem

| Sintoma | O que fazer |
|---|---|
| Sem autocompletar, sem `gd` | `:LspInfo`: nada ligado? `:Mason` (está instalado?) e `:checkhealth vim.lsp`. Java, Go, PHP, Docker e Terraform só ligam com o programa no PATH |
| C++: autocompletar errado, `#include` não encontrado | falta o `compile_commands.json`: `<leader>mg` (CMake) ou `<leader>Ec` (placas) |
| Java: erros que não existem | `<leader>ju` (atualiza o projeto), depois `<leader>jr`; em último caso `<leader>jW` |
| Formatar não faz nada | o formatador da linguagem não está instalado (`:Mason`) |

### Compilar e rodar

| Sintoma | O que fazer |
|---|---|
| "comando não encontrado" (gcc, node, java…) | `:DevCheck` |
| CMake: "CMakeCache.txt directory … is different" | o projeto foi copiado/movido: aceite apagar o build quando o `<leader>mr` perguntar, ou `<leader>mG` |
| Maven: "Source option 5 is no longer supported" | fixe o `maven-compiler-plugin` 3.13.0 no `pom.xml` (os templates já trazem) |
| Java: "Unresolved compilation problem" | `.class` com erro do jdtls; pelo painel é limpo sozinho, por fora `mvn clean compile` |
| Maven: "The parameters 'mainClass' … are missing" | rode pelo `<leader>rr`, que acha a classe; ou defina `exec.mainClass` |
| `<leader>rx` no Windows avisa que não tem ASan | normal no MinGW; use clang para ter ASan |
| macOS: `gcc`/`g++` não encontrados | `xcode-select --install` |

### Web, rede e celular

| Sintoma | O que fazer |
|---|---|
| O celular não abre a app | a app escuta só em `127.0.0.1`? ([tabela](05-web-e-apis.md#mostrar-no-celular)) · firewall: `l` no `<leader>ks` · mesma rede (Wi-Fi de visitante isola)? |
| Debug no navegador não acha o Chrome | `:DevCheck` → Web; no macOS precisa estar em `/Applications` |
| Link temporário não sai | rede que bloqueia a Cloudflare: o Neovim tenta o reserva (pinggy) sozinho; se nem isso passar, use `<leader>kiP` (chisel ou internet do celular) — [Independência de rede](18-independencia-de-rede.md) |
| Liguei um proxy e todo comando falha | proxy fora do ar: `<leader>kip` → `x` desliga; `t` testa antes de confiar |
| VPN/Tor ligado mas o IP não mudou | `<leader>kis` mostra o **vazamento** (IP direto = via proxy); confira se a VPN subiu mesmo |

### Servidores e deploy

| Sintoma | O que fazer |
|---|---|
| "sem acesso SSH não interativo" | falta a chave: menu do servidor → **Copiar minha chave SSH** |
| `root` recusado | servidores preparados não aceitam root: cadastre o seu usuário |
| Deploy: "é preciso rsync ou tar" | `:DevCheck`; no Windows 10/11 o `tar` já vem |
| Site não abre depois do deploy | 80/443 na Security List da Oracle? DNS aponta para o IP? app em `0.0.0.0` e na porta certa? `<leader>kw` → **Logs ao vivo** |
| HTTPS não sai (Nginx) | confira o DNS e rode **Aplicar** de novo em `<leader>kx` |
| Oracle: "Out of host capacity" | outro Availability Domain, menos núcleos, ou mais tarde |
| deploy/SSH falha só em certas redes ("Connection reset", "timed out") | a rede bloqueia SSH: [porta 443, Tor ou celular](18-independencia-de-rede.md#ssh-bloqueado-pela-rede) |
| `git push` falha só em certas redes | porta 22 bloqueada: [use a 443](15-instalacao-e-manutencao.md#github-bloqueando-a-porta-22) |

### Placas e bancos

| Sintoma | O que fazer |
|---|---|
| A placa não aparece | `<leader>Ep`; cabo de dados; driver CP210x/CH340; grupo `dialout` no Linux ([Placas](11-placas.md#problemas-comuns)) |
| "port is busy" | `<leader>Eq` fecha o monitor |
| O banco não aparece no `<leader>Dd` | nome da variável no `.env`, imagem no `compose.yaml` ([Bancos](10-bancos-de-dados.md#problemas-comuns)) |
| MongoDB cai com "Illegal instruction" | CPU sem AVX: `mongo:4.4` |

### Windows e macOS

| Sintoma | O que fazer |
|---|---|
| Windows: instalou e o programa "não existe" | o winget só atualiza o PATH de terminais novos: feche e abra o terminal e o Neovim |
| Windows: "a execução de scripts foi desabilitada" | `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned` |
| Windows: ação de firewall/SSH não fez nada | aceite a janela de administrador (UAC) |
| macOS: firewall não libera a porta | o firewall do macOS é por aplicativo: `<leader>kif` → permitir o programa |

## Pedir ajuda bem

Se nada resolveu, junte:
1. o que você fez (os atalhos, em ordem);
2. o que esperava e o que aconteceu;
3. a mensagem exata (`<leader>n` ou `:messages`, copie o texto);
4. o sistema e a versão (`nvim --version`, primeira linha).

Com isso, `<leader>ap` no arquivo que deu problema ("este erro aparece quando faço X")
costuma achar a causa rápido.

---

[← Anterior: Personalizar e por dentro](16-personalizar-e-por-dentro.md) · [Índice](00-indice.md)
