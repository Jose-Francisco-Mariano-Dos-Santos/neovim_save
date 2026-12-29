# Instalação e manutenção

[← Índice](00-indice.md)

> [!NOTE]
> **Você vai precisar:** Linux, macOS ou Windows, `git` e acesso à internet.
> **No fim você sabe:** instalar a config numa máquina nova, deixar o terminal
> bonito e funcional, instalar o que falta com o DevCheck, levar seus dados para
> outra máquina e manter os plugins nas versões certas.

## Instalação numa máquina nova

### 1. Neovim

É preciso o **Neovim 0.11 ou mais novo** (a config foi feita no 0.12).

| Sistema | Como instalar |
|---|---|
| **Linux** | pelo gerenciador (o `apt` pode trazer uma versão antiga), pelo tarball oficial ou pelo AppImage |
| **macOS** | `brew install neovim git` ([Homebrew](https://brew.sh)) |
| **Windows** | `winget install Neovim.Neovim Git.Git` (PowerShell) |

**Linux com AppImage:** extraia-o. Rodar o AppImage direto monta um sistema de
arquivos a cada abertura e deixa o início ~100 ms mais lento:

```bash
cd /tmp && curl -fLO https://github.com/neovim/neovim/releases/download/v0.12.5/nvim-linux-x86_64.appimage
chmod +x nvim-linux-x86_64.appimage && ./nvim-linux-x86_64.appimage --appimage-extract
sudo mv /tmp/squashfs-root /opt/nvim-0.12.5
sudo ln -sf /opt/nvim-0.12.5/usr/bin/nvim /usr/local/bin/nvim
nvim --version
```

### 2. Baixar a configuração

**Linux / macOS** (`~/.config/nvim`):

```bash
mv ~/.config/nvim ~/.config/nvim.bak 2>/dev/null        # guarda a antiga, se existir
git clone https://github.com/Jose-Francisco-Mariano-Dos-Santos/neovim_save.git ~/.config/nvim
```

**Windows** (`%LOCALAPPDATA%\nvim`, no PowerShell):

```powershell
if (Test-Path $env:LOCALAPPDATA\nvim) { Rename-Item $env:LOCALAPPDATA\nvim nvim.bak }
git clone https://github.com/Jose-Francisco-Mariano-Dos-Santos/neovim_save.git $env:LOCALAPPDATA\nvim
```

Com chave SSH no GitHub, use `git@github.com:Jose-Francisco-Mariano-Dos-Santos/neovim_save.git`.

### 3. Instalar as dependências (DevCheck)

Antes de abrir o Neovim pela primeira vez (funciona sem nenhum plugin):

```bash
nvim -l ~/.config/nvim/lua/custom/manutencao/devcheck.lua          # mostra o que falta e pergunta
nvim -l ~/.config/nvim/lua/custom/manutencao/devcheck.lua --list   # só lista
nvim -l ~/.config/nvim/lua/custom/manutencao/devcheck.lua --yes    # instala tudo sem perguntar
```

```powershell
nvim -l $env:LOCALAPPDATA\nvim\lua\custom\manutencao\devcheck.lua   # Windows
```

No fim ele oferece restaurar os plugins nas versões exatas do `lazy-lock.json`.

### 4. Primeira abertura

```bash
nvim
```

Na primeira vez, os plugins são baixados, o Mason instala os servidores de linguagem
e formatadores, e o tree-sitter compila os parsers. **Espere terminar e reabra.**
Depois, `:checkhealth` mostra se algo ficou faltando. No Windows, o tree-sitter
precisa de um compilador C: o DevCheck instala o **WinLibs** (gcc/make/gdb).

Para deixar tudo instalado antes de abrir o editor:

```bash
nvim --headless "+Lazy! restore" +qa
nvim --headless "+Ferramentas!" +qa        # ou "+Ferramentas! todas"
```

### 5. Terminal e fonte

| Item | O que fazer |
|---|---|
| **Fonte** | uma **Nerd Font** (o DevCheck instala a *JetBrainsMono Nerd Font*) escolhida nas preferências do terminal; sem ela, os ícones viram quadrados |
| **Terminal** | Windows: Windows Terminal · macOS: iTerm2, WezTerm ou Ghostty · Linux: qualquer um moderno |
| **Fundo** | sólido por padrão; com `<leader>uB` fica transparente e usa o fundo do terminal (escuro, ou com imagem/blur) |
| **Área de transferência** | Linux: xclip/wl-clipboard · macOS: nativo · Windows: win32yank (o DevCheck instala) |

## DevCheck: o que falta instalar

`:DevCheck` (ou `d` na tela inicial) mostra, por grupo, cada ferramenta: se está
instalada (✓/✗), para que serve e como instalar.

| Tecla | Faz |
|---|---|
| `i` | instala o que falta (abre um terminal; no Linux o sudo pede a senha) |
| `y` | copia o comando de instalação da linha |
| `Y` | copia o comando que instala tudo |
| `q` | fecha |

| Sistema | Instala com | O que não tem pacote |
|---|---|---|
| Linux | apt, dnf, pacman, zypper, apk, xbps | instaladores sem sudo em `~/.local/bin` |
| macOS | Homebrew (instale antes; compiladores: `xcode-select --install`) | instaladores na pasta do Homebrew |
| Windows | winget (já vem no 10/11); **abra um terminal novo** depois | instaladores sem administrador em `%LOCALAPPDATA%\nvim-tools` |

**Os grupos:**

| Grupo | Ferramentas | Usado em |
|---|---|---|
| Essencial | git, curl, unzip, tar, gzip, gcc/make, node, npm, python3, clipboard, rg, fd, lazygit, Nerd Font | tudo |
| C++ | g++, cmake, ninja, gdb, valgrind | [C e C++](03-cpp.md) |
| Gráficos | GLFW, OpenGL, Vulkan, validação, glslc | jogos e gráficos |
| Java / Spring Boot | java, mvn, gradle | [Java e Spring](12-java-spring.md) |
| Web | Chrome/Chromium, Firefox | debug no navegador |
| Back-end | php, composer, go, clientes de banco (psql, mysql, sqlite3, redis-cli, mongosh, sqlcmd, cqlsh, sqlplus) e as telas | [Bancos de dados](10-bancos-de-dados.md) |
| Ciência e linguagens novas | make, cairo, julia, Rscript, cargo, zig, nasm | templates de IA, dados, simulação |
| Engenharia reversa | binutils, file, xxd, strace, ltrace, radare2, patchelf, cfr, gef | [Analisar programas](04-analisar-programas.md) |
| Placas | PlatformIO, grupo `dialout` | [Placas](11-placas.md) |
| Cloud native | docker/podman, kubectl, k9s, helm, tofu, lazydocker, aws, gcloud | [Docker e Kubernetes](13-docker-e-kubernetes.md) |
| Servidores e rede | ss, ip, ufw, ssh, rsync, oci, cloudflared, GitHub SSH | [Publicar](06-publicar.md), [Gerenciar](07-gerenciar.md) |

**Opcionais (○):** pesados ou de uso raro (Ghidra, jadx, wabt, Frida) não contam como
faltando e ficam fora do `i`. Para instalar:

```bash
nvim -l ~/.config/nvim/lua/custom/manutencao/devcheck.lua --opcionais   # pergunta grupo a grupo
nvim -l ~/.config/nvim/lua/custom/manutencao/devcheck.lua --so cfr,jadx  # só essas
```

**Tolerante a diferenças entre sistemas:**
- um pacote pode ter alternativas (`openjdk-21-jdk|openjdk-25-jdk|default-jdk`); se
  nenhuma existir na sua distro, mostra os **nomes parecidos**;
- um pacote que falha não derruba o grupo: o resto é instalado e no fim sai a lista do que falhou;
- programa instalado fora do PATH aparece com `!` e a pasta que falta; o Neovim
  acrescenta essas pastas ao próprio PATH, então os atalhos acham o programa mesmo assim;
- depois de instalar, recarrega o PATH e mostra a lista de novo.

valgrind, strace, ltrace e GEF só existem no Linux; no macOS e no Windows aparecem
como `lab:docker` e rodam no laboratório Linux do `<leader>B`.

## O que funciona em cada sistema

✔ = igual · ◐ = com diferença (explicada).

| Funcionalidade | Linux | macOS | Windows |
|---|---|---|---|
| Editor, LSPs, atalhos, templates, snippets, refatoração, Claude, HTTP | ✔ | ✔ | ✔ |
| Painel do projeto (`<leader>r`), Maven e Gradle | ✔ | ✔ | ✔ `.exe`, `python`/`py`; `mvnw.cmd`/`gradlew.bat` via `cmd.exe` |
| Sanitizers (`<leader>rx`/`rX`) | ✔ | ✔ clang | ◐ MinGW não tem ASan/TSan: roda com as checagens da STL e avisa |
| CMake (`<leader>m`) | ✔ | ✔ | ✔ alvo como `build\app.exe`; `compile_commands.json` é cópia, não link |
| Placas (`<leader>E`) | ✔ | ✔ | ◐ o script roda pelo bash do Git para Windows; portas `COM` |
| Live Server, debug no navegador | ✔ | ✔ | ✔ |
| Engenharia reversa "rodando" (gdb, strace, ltrace, valgrind) | ✔ | ◐ laboratório (Docker) | ◐ laboratório (Docker) |
| Portas, rede, painel, segurança | ✔ `ss` | ✔ `lsof` | ✔ `netstat` |
| Serviços / firewall deste PC | ✔ systemd / ufw | ✔ launchd / ◐ firewall por app | ✔ serviços / Firewall do Windows (administrador) |
| SSH deste PC (`<leader>kh`) | ✔ | ✔ Login Remoto | ✔ OpenSSH Server (administrador) |
| Compartilhar, servidores remotos, túneis | ✔ | ✔ | ✔ |
| Deploy (`<leader>kw`) | ✔ rsync | ✔ rsync | ✔ `tar` + `ssh` |

O **servidor** que recebe o deploy precisa ser **Linux**, qualquer que seja o sistema do seu PC.
Os testes automáticos rodam nos três sistemas a cada mudança ([Por dentro](16-personalizar-e-por-dentro.md#testes-e-ci)).

## Seus dados ficam fora do git

**Tudo o que a config precisa para funcionar está no repositório ou é instalado
sozinho.** Os dados pessoais ficam fora de propósito:

| Arquivo | Conteúdo | Para levar |
|---|---|---|
| `servers.json` (pasta de dados) | servidores, checagens, túneis, deploys, stacks (tem IPs) | `:Servers exportar` → `:Servers importar` |
| `cmake.json` (pasta de estado) | tipo de build, kit, preset, alvo e argumentos por projeto CMake | não precisa: refaz ao usar |
| `projetos.json` (pasta de estado) | argumentos, entrada e classe principal do painel `<leader>r` | não precisa |
| `lazy/`, `mason/` (pasta de dados) | plugins e ferramentas baixados | baixados de novo na 1ª abertura |
| No servidor: `~/stack/.env`, `~/apps/<app>/.env` | senhas dos bancos, token da Cloudflare, variáveis de produção | ficam lá |

Pastas: Linux e macOS `~/.local/share/nvim` (dados) e `~/.local/state/nvim` (estado);
Windows `%LOCALAPPDATA%\nvim-data`. `:echo stdpath("data")` mostra a exata.

**Exportar / importar servidores:**
- `:Servers exportar` (ou `m` no painel → Exportar):
  - **Sem IPs:** modelo para compartilhar (IPs viram `IP`, domínios viram `DOMINIO1`…, e o e-mail sai);
  - **Completo:** com IPs, para **outra máquina sua**. Não publique esse arquivo.
- `:Servers importar` soma ao que existe e **nunca sobrescreve** (mesmo nome = mantém o seu).
  No fim, avisa quais ficaram sem IP (`:Servers editar` para preencher).

O `servers.json` tem uma entrada por linha e pode ser editado à mão com `:Servers editar`.
Se ficar com um erro de digitação, um aviso diz a linha e nada é salvo por cima até corrigir;
a versão anterior fica em `servers.json.bak`.

## Manter atualizado

| Quero | Como |
|---|---|
| atualizar a config | `git pull` na pasta da config e reabrir |
| atualizar plugins | `:Lazy` → `U`; a config confere atualizações 1× por dia |
| voltar os plugins às versões testadas | `:Lazy restore` (usa o `lazy-lock.json`) |
| atualizar LSPs e formatadores | `:Mason` → `U` |
| ver o que falta depois de um `git pull` | `:DevCheck` |
| liberar espaço | `:Espaco` ([Docker e Kubernetes](13-docker-e-kubernetes.md#liberar-espaço-em-disco-espaco)) |

## Servidores, formatadores e linters (`:Ferramentas`)

Cada linguagem já vem com a ferramenta escolhida; numa máquina nova o Mason instala
sozinho, sem configurar nada. Quando ele instala depende do nível:

| Nível | Quando instala | Linguagens |
|---|---|---|
| sempre | na 1ª abertura | Lua, Shell, JSON, YAML, TOML, JavaScript/TypeScript, HTML, CSS, Svelte, Angular, C/C++, CMake, SQL |
| com a linguagem | na abertura, se ela existe no PC; senão, ao abrir um arquivo | Python, Go, Rust, Zig, Java, PHP, Docker, Terraform/OpenTofu, Helm, R, Julia |
| ao abrir | no 1º arquivo desse tipo | Markdown, Vue, Blade, XML, Kotlin, Prisma, GLSL, Assembly |

Qual ela usa: a do projeto, se ele tiver uma (`biome.json`, Pint, PHPStan, stylelint,
markdownlint); depois a preferida; depois a reserva que der para instalar neste PC.
As reservas ficam desligadas e não são baixadas.

Na tela, `✓` está instalada, `○` ainda não e `✗` precisa de um programa que falta (o
`:DevCheck` mostra como instalar). Teclas: `i` instala a da linha, `I` instala as deste PC,
`m` abre o Mason.

**Java:** do `jdtls` 1.62 em diante é preciso Java 25. Com um mais antigo (o 21, por exemplo),
a config instala a 1.61, a última que roda nele, e troca a que for nova demais.

**Trocar uma escolha:** em `lua/config/options.lua`, com os nomes que aparecem na tabela de
`lua/custom/codigo/ferramentas_de_linguagem.lua`:

```lua
vim.g.ferramentas = {
  python = { lsp = "basedpyright", fmt = "black" },
  kotlin = false, -- desliga a linguagem
}
```

## GitHub bloqueando a porta 22

Algumas redes (empresa, faculdade, Wi-Fi público) bloqueiam o SSH na porta 22, e o
`git push`/`pull` por SSH falha. O `:DevCheck` mostra **"✗ GitHub SSH"** quando isso
acontece (a janela abre na hora e esse item aparece como "verificando" por até 3 s; é só
um aviso, não há o que instalar). O GitHub aceita o mesmo SSH, com a mesma chave, na porta 443. Acrescente
ao `~/.ssh/config` (fora do repositório, porque depende da rede):

```text
Host github.com
  Hostname ssh.github.com
  Port 443
```

Teste com `ssh -T git@github.com`. Para um push avulso, sem mexer em nada:
`git push ssh://git@ssh.github.com:443/<usuario>/<repo>.git main`.

## Problemas na instalação

| Sintoma | O que fazer |
|---|---|
| Ícones viram quadrados | Nerd Font instalada **e** escolhida no terminal |
| Erros vermelhos na primeira abertura | espere os downloads terminarem e reabra |
| Windows: instalou e o programa "não existe" | o winget só atualiza o PATH de terminais novos: feche e abra o terminal |
| Windows: "a execução de scripts foi desabilitada" | `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned` |
| macOS: `gcc`/`g++` não encontrados | `xcode-select --install` |
| Plugins quebrados depois de atualizar | `:Lazy restore` |
| Mais | [Quando algo dá errado](17-quando-algo-da-errado.md) |

## Pratique

- [ ] Rode `:DevCheck` e explique para que serve um item que falta
- [ ] Veja em `:Ferramentas` o que está ligado na linguagem que você mais usa
- [ ] Exporte seus servidores com `:Servers exportar` e guarde fora do git
- [ ] Atualize os plugins em `:Lazy` e volte com `:Lazy restore`

> [!TIP]
> **A fundo, no manual:** [Terminal e shell](../manual/editor/06-terminal.md)

---

[← Anterior: Templates e snippets](14-templates-e-snippets.md) · [Índice](00-indice.md) · [Próximo: Personalizar e por dentro →](16-personalizar-e-por-dentro.md)
