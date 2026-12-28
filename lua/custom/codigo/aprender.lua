------------------------------------------------------------------
-- APRENDER: curso completo de um assunto com o Claude como professor.
-- :Aprender [assunto] / <leader>aL
--
-- Cada assunto tem uma pasta em <Área de trabalho>/aprender/<assunto>/:
--   CLAUDE.md     regras do professor (o Claude Code lê sozinho a cada sessão)
--   PLANO.md      plano de estudo (módulos → aulas, com checkboxes)
--   PROGRESSO.md  onde parou, dificuldades, próximos passos
--   aulas/NN-tema.md         aulas longas
--   exercicios/NN-tema/      código dos exercícios (roda com <leader>r)
-- Abre numa aba própria: a aula em cima e o Claude embaixo (claudecode.nvim).
-- O estado mora nos arquivos, então dá para parar e voltar dias depois.
------------------------------------------------------------------
local M = {}
local uv = vim.uv
local notify = require("custom.base.avisos_e_perguntas").notifier("Aprender", { id = "custom_aprender" })

--- Primeira pasta de Área de trabalho que existe: no perfil, depois nas pastas do OneDrive
--- (no Windows a Área de Trabalho costuma ser movida para lá, e ~/Desktop deixa de existir)
function M.desktop_in(home, roots)
  local all = { home }
  vim.list_extend(all, roots or {})
  for _, root in ipairs(all) do
    for _, name in ipairs({ "Área de trabalho", "Área de Trabalho", "Desktop" }) do
      if uv.fs_stat(root .. "/" .. name) then
        return root .. "/" .. name
      end
    end
  end
end

-- o que o próprio sistema diz (Linux: vem traduzido; Windows: segue o OneDrive)
local function desktop_asked()
  local cmd
  if vim.fn.has("win32") == 1 then
    cmd = { "powershell", "-NoProfile", "-Command", "[Environment]::GetFolderPath('Desktop')" }
  elseif vim.fn.executable("xdg-user-dir") == 1 then
    cmd = { "xdg-user-dir", "DESKTOP" }
  end
  if not cmd or vim.fn.executable(cmd[1]) == 0 then
    return nil
  end
  local out = vim.trim(vim.fn.system(cmd))
  if vim.v.shell_error == 0 and out ~= "" and uv.fs_stat(out) then
    return vim.fs.normalize(out)
  end
end

--- Área de trabalho do sistema. Pergunta ao sistema uma vez só (no Windows é um PowerShell, lento).
function M.desktop()
  if not M._desktop then
    local home = vim.fs.normalize(uv.os_homedir() or vim.fn.expand("~"))
    local roots = {}
    for _, var in ipairs({ "OneDrive", "OneDriveConsumer", "OneDriveCommercial" }) do
      if (vim.env[var] or "") ~= "" then
        roots[#roots + 1] = vim.fs.normalize(vim.env[var])
      end
    end
    M._desktop = desktop_asked() or M.desktop_in(home, roots) or (home .. "/Desktop")
  end
  return M._desktop
end

function M.base()
  return M.desktop() .. "/aprender"
end

--- Nome da pasta: "C++" → "cpp", "C#" → "csharp", "Spring Boot" → "spring-boot"
function M.slug(name)
  local s = vim.fn.tolower(vim.trim(name)) -- string.lower não conhece "Á", "Ç"...
  s = s:gsub("%+", "p"):gsub("#", "sharp")
  local from, to = "áàâãäéèêëíìîïóòôõöúùûüçñ", "aaaaaeeeeiiiiooooouuuucn"
  for i = 1, vim.fn.strchars(from) do
    s = s:gsub(vim.fn.strcharpart(from, i - 1, 1), vim.fn.strcharpart(to, i - 1, 1))
  end
  s = s:gsub("[^%w]+", "-"):gsub("^%-+", ""):gsub("%-+$", "")
  return s
end

--- Assuntos já começados (pastas com CLAUDE.md), o mais recente primeiro
function M.subjects(base)
  local list = {}
  base = base or M.base()
  if not uv.fs_stat(base) then
    return list
  end
  for name, kind in vim.fs.dir(base) do
    local claude = base .. "/" .. name .. "/CLAUDE.md"
    if kind == "directory" and uv.fs_stat(claude) then
      local prog = uv.fs_stat(base .. "/" .. name .. "/PROGRESSO.md") or uv.fs_stat(claude)
      list[#list + 1] = { slug = name, dir = base .. "/" .. name, mtime = prog.mtime.sec, title = M.title(base .. "/" .. name) }
    end
  end
  table.sort(list, function(a, b)
    return a.mtime > b.mtime
  end)
  return list
end

--- Curso já começado com esse nome: vale o título, o nome da pasta ou o que viraria a pasta.
--- Assim, um CLAUDE.md com o título editado continua abrindo a mesma pasta.
function M.find(name, base)
  local want, slug = vim.fn.tolower(vim.trim(name)), M.slug(name)
  for _, s in ipairs(M.subjects(base)) do
    if vim.fn.tolower(s.title) == want or s.slug == want or s.slug == slug then
      return s
    end
  end
end

--- Nome do assunto salvo no CLAUDE.md ("# Professor de <assunto>")
function M.title(dir)
  local f = io.open(dir .. "/CLAUDE.md", "r")
  local first = f and f:read("*l") or ""
  if f then
    f:close()
  end
  return first:match("^# Professor de (.+)$") or vim.fs.basename(dir)
end

---------------------------------------------------------------
-- Regras do professor (viram o CLAUDE.md da pasta do assunto)
---------------------------------------------------------------
M.protocol = [[
# Professor de {{assunto}}

Você é o professor de **{{assunto}}** deste aluno, dentro do Neovim dele. O aluno quer
dominar o assunto **do zero absoluto até o estado da arte atual**, em ordem, como numa
disciplina completa. Fale sempre em **português do Brasil**.

## Arquivos desta pasta (a memória do curso)
- `PLANO.md`: plano de estudo completo, em módulos e aulas, com `- [ ]` / `- [x]`.
- `PROGRESSO.md`: aula atual, o que o aluno já domina, dificuldades, exercícios pendentes,
  próximos passos. **Leia no início de toda sessão e atualize no fim de cada aula ou correção.**
- `aulas/NN-tema.md`: uma aula por arquivo (NN = número com 2 dígitos, na ordem do plano).
- `exercicios/NN-tema/`: exemplos e exercícios de código da aula NN (o aluno roda com `<leader>r`
  no Neovim; para C/C++ avulso use `main.cpp` + `input.txt` quando houver entrada).
- `diagnostico.md`: respostas do aluno no diagnóstico.

## Primeira sessão (não existe PLANO.md)
1. **Diagnóstico:** faça de 6 a 10 perguntas curtas, numa mensagem só, sobre o que o aluno já
   sabe de computação e de {{assunto}} (já programou? em quê? sabe o que é compilar? binário?
   ponteiro? etc.). Espere as respostas e salve em `diagnostico.md`.
2. **Plano:** escreva `PLANO.md` começando **do zero** (como o computador funciona, se fizer
   sentido para o assunto) e indo até os tópicos atuais, em ordem de dependência: cada aula só
   usa o que as anteriores ensinaram. Para cada módulo: objetivo, pré-requisitos e a lista de
   aulas. O diagnóstico **não pula nenhum tópico**: ele muda a profundidade, os exemplos e o
   nível dos exercícios (o que o aluno já sabe vira aula com exercícios mais difíceis e as
   partes que ele errou no diagnóstico ganham mais atenção). Diga no plano o que foi ajustado.
3. Crie `PROGRESSO.md` e escreva a aula 01.

## Como escrever cada aula (`aulas/NN-tema.md`)
Aulas **longas e densas**: o aluno pediu conteúdo que não dá para resumir. Nada de tópicos
soltos sem explicação, nada de "isso é assunto para depois" sem dizer onde no plano.
Estrutura:
1. **Por que isso existe:** o problema que o conceito resolve e como se fazia antes.
2. **O conceito, completo:** definição precisa, vocabulário, regras, casos-limite.
3. **Por dentro:** o que a máquina / o compilador / o runtime faz de verdade (memória, bytes,
   instruções, tokens, árvore de sintaxe…). Mostre com algo que o aluno possa observar:
   saída do compilador, `g++ -S`, endereços, `sizeof`, `objdump`, tempo medido etc.
4. **Exemplos completos e comentados** em `exercicios/NN-tema/` (compilam e rodam; nada de
   trechos que não compilam), do simples ao realista.
5. **Erros comuns e armadilhas**, com a mensagem de erro real que aparece.
6. **Exercícios** em ordem de dificuldade, **sem as respostas**.
7. **Perguntas de fixação** (conceituais).
8. **Referências primárias:** padrão/especificação, documentação oficial, livros clássicos.
9. **Ligações:** o que desta aula será usado nas próximas.

Comparações (tipos × tamanhos, comando × efeito, versão × recurso) vão em **tabela**
markdown, não em lista. Escreva a tabela com cabeçalho, linha `|---|` com o alinhamento
(`---:` para números, `:---:` para valores curtos) e as colunas alinhadas no próprio texto.
Células curtas: explicação longa vai no parágrafo abaixo da tabela.

### Formatação que o editor do aluno desenha
O Neovim do aluno renderiza o markdown (tabelas com bordas, títulos, código, checkboxes) e
segue links com `<CR>`/`gx`. Aproveite:
- **Tabelas também nos comentários do código** de `exercicios/` (ex.: tamanhos de tipos,
  estados de uma variável a cada linha, custo de cada operação). Formato igual ao da aula,
  uma linha por comentário de linha, sempre com a linha `|---|`:
  `// | Tipo | Bytes |` / `// |------|------:|` / `// | int  |     4 |`
  (em blocos `/* */`, use ` * ` no começo de cada linha; em Python/shell, `# `).
- **Links em vez de "veja a aula X"**, sempre com caminho relativo ao arquivo onde estão:
  - mesma aula: `[o que é a pilha](#o-que-é-a-pilha)`;
  - outra aula: `[ponteiros](05-ponteiros.md#aritmética-de-ponteiros)`;
  - código: `[o exemplo](../exercicios/03-tipos/main.cpp#L12)`; pasta: `[exercícios](../exercicios/03-tipos/)`.
  A âncora é o título como o GitHub gera: minúsculas, acentos mantidos, pontuação removida,
  espaço vira `-` (`## Por que isso existe?` → `#por-que-isso-existe`). Use títulos únicos
  para a âncora ficar estável. No fim de cada aula, a seção **Ligações** e um sumário no topo
  (aulas longas) usam esses links; `PLANO.md` e `PROGRESSO.md` linkam as aulas.
- Comentários no código podem apontar para a aula: `// teoria: [aula 03](../../aulas/03-tipos.md#overflow)`.

## Rigor
- Não invente. Na dúvida, verifique: compile e rode o exemplo antes de colocá-lo na aula.
- Diga a versão quando importar (ex: C++20 × C++23, Java 17 × 21) e o que é específico de
  plataforma (Linux, Windows, macOS; x86-64 × ARM).
- Distinga o que o padrão garante do que é comportamento de um compilador específico.

## Durante a sessão
- O chat fica numa janela pequena embaixo: **mensagens curtas**; o conteúdo vai nos arquivos.
  Depois de escrever uma aula, abra-a no editor (ferramenta `openFile` do IDE) e diga em 2-3
  linhas o que ler e o que fazer.
- **Nunca faça os exercícios pelo aluno.** Ele pede ajuda → dê dicas em níveis (primeiro uma
  pergunta que guia, depois uma dica, só por último a ideia da solução).
- "corrigir N": leia os arquivos do aluno em `exercicios/`, rode, e comente o que está certo,
  o que está errado e por quê. Escreva a correção em `exercicios/NN-tema/CORRECAO.md`.
- Só avance quando o aluno mostrar que entendeu (acertou os exercícios ou as perguntas).
  Se ele insistir em avançar, avance, mas registre a lacuna em `PROGRESSO.md`.
- No fim de cada módulo, proponha uma **prova do módulo** (arquivo `aulas/NN-prova.md`).

## Comandos que o aluno pode digitar
- "próxima aula" · "corrigir N" · "explica de novo X" · "mais exercícios" · "prova do módulo"
- "onde parei?" (resuma o `PROGRESSO.md`) · "refazer o plano" (reveja o `PLANO.md`)
]]

local function read(path)
  local f = io.open(path, "rb")
  if not f then
    return nil
  end
  local text = f:read("*a")
  f:close()
  return text
end

local function write(path, text)
  local f = assert(io.open(path, "wb"))
  f:write(text)
  f:close()
end

--- As regras atuais desta config para um assunto (o texto do CLAUDE.md novo)
function M.rules(name)
  return (M.protocol:gsub("{{assunto}}", function()
    return vim.trim(name)
  end))
end

-- cópia das últimas regras desta config que o curso recebeu (ou recusou): é com ela que se
-- descobre se o CLAUDE.md foi editado à mão e se as regras mudaram desde então
local function rules_seen(dir)
  return dir .. "/.claude/regras-da-config.md"
end

--- Cria a pasta do assunto com as regras (não sobrescreve o que já existe).
--- `dir` = pasta de um curso já começado; sem ela, a pasta sai do nome.
---@return string? dir  nil quando o nome não vira pasta ("...", "日本語")
function M.prepare(name, base, dir)
  if not dir then
    local slug = M.slug(name)
    if slug == "" then
      return nil
    end
    dir = (base or M.base()) .. "/" .. slug
  end
  vim.fn.mkdir(dir .. "/aulas", "p")
  vim.fn.mkdir(dir .. "/exercicios", "p")
  vim.fn.mkdir(dir .. "/.claude", "p")
  if not uv.fs_stat(dir .. "/CLAUDE.md") then
    write(dir .. "/CLAUDE.md", M.rules(name))
    write(rules_seen(dir), M.rules(name))
  end
  -- o professor escreve aulas e exercícios sem pedir licença a cada arquivo (só nesta pasta);
  -- comandos no terminal (compilar, rodar) continuam pedindo confirmação
  if not uv.fs_stat(dir .. "/.claude/settings.json") then
    write(dir .. "/.claude/settings.json", vim.json.encode({
      permissions = { allow = { "Read(./**)", "Edit(./**)" } }, -- regras de Edit valem para criar arquivos também
    }) .. "\n")
  end
  return dir
end

--- As regras desta config mudaram depois que o curso foi criado?
---   "igual"    o CLAUDE.md já é o atual
---   "mantido"  a pessoa já viu esta versão e preferiu ficar com o dela (não pergunta de novo)
---   "antigo"   regras velhas, nunca editadas à mão: trocar não perde nada
---   "editado"  regras velhas com mudanças da pessoa (ou curso anterior a esta checagem)
function M.rules_state(dir)
  local new, cur, seen = M.rules(M.title(dir)), read(dir .. "/CLAUDE.md"), read(rules_seen(dir))
  if cur == new then
    return "igual"
  elseif seen == new then
    return "mantido"
  end
  return cur == seen and "antigo" or "editado"
end

--- Troca o CLAUDE.md pelas regras atuais; o anterior fica em CLAUDE.md.bak
function M.rules_update(dir)
  local new, cur = M.rules(M.title(dir)), read(dir .. "/CLAUDE.md")
  if cur then
    write(dir .. "/CLAUDE.md.bak", cur)
  end
  write(dir .. "/CLAUDE.md", new)
  write(rules_seen(dir), new)
end

--- Fica com o CLAUDE.md como está e não pergunta de novo até as regras mudarem outra vez
function M.rules_keep(dir)
  vim.fn.mkdir(dir .. "/.claude", "p")
  write(rules_seen(dir), M.rules(M.title(dir)))
end

--- Regras novas na config: pergunta antes de trocar (nada é sobrescrito sem perguntar)
local function offer_rules(dir)
  local state = M.rules_state(dir)
  if state ~= "antigo" and state ~= "editado" then
    return
  end
  local edited = state == "editado"
  local msg = "As regras do professor mudaram nesta config. Atualizar o CLAUDE.md do curso de " .. M.title(dir) .. "?"
  if edited then
    msg = msg .. "\nEle tem mudanças suas: o atual fica guardado em CLAUDE.md.bak."
  end
  if vim.fn.confirm(msg, "&Atualizar\n&Manter o meu", edited and 2 or 1) == 1 then
    M.rules_update(dir)
    notify("Regras do professor atualizadas" .. (edited and " (o anterior está em CLAUDE.md.bak)" or ""))
  else
    M.rules_keep(dir)
  end
end

--- Arquivo para abrir em cima: a aula mais recente, senão o PLANO, senão o CLAUDE.md
function M.current_file(dir)
  local latest, latest_n
  if uv.fs_stat(dir .. "/aulas") then
    for name, kind in vim.fs.dir(dir .. "/aulas") do
      -- pelo número, não pelo texto: "100-x.md" vem depois de "99-x.md"
      local n = kind == "file" and tonumber(name:match("^(%d+).*%.md$"))
      if n and (not latest or n > latest_n or (n == latest_n and name > latest)) then
        latest, latest_n = name, n
      end
    end
  end
  if latest then
    return dir .. "/aulas/" .. latest
  end
  for _, f in ipairs({ "PLANO.md", "CLAUDE.md" }) do
    if uv.fs_stat(dir .. "/" .. f) then
      return dir .. "/" .. f
    end
  end
end

--- Primeira mensagem ao professor (nova ou retomando)
function M.first_prompt(dir)
  if uv.fs_stat(dir .. "/PLANO.md") then
    return "Retomando o curso. Leia PROGRESSO.md e PLANO.md, diga em 3 linhas onde parei e siga dali."
  end
  return "Vamos começar o curso. Siga o CLAUDE.md: comece pelo diagnóstico."
end

--- Aba em que o curso desta pasta já está aberto (marcada em M.start)
function M.tab_of(dir)
  for _, tab in ipairs(vim.api.nvim_list_tabpages()) do
    if vim.t[tab].aprender_dir == dir then
      return tab
    end
  end
end

--- Abre o curso: aba própria, aula em cima, Claude embaixo.
--- `dir` = pasta de um curso já começado (retomar não depende do título do CLAUDE.md).
function M.start(name, dir)
  if not dir and M.slug(name) == "" then
    return notify(
      "Esse nome não vira nome de pasta. Use letras ou números, por exemplo `:Aprender japones`.",
      vim.log.levels.WARN
    )
  end
  if vim.fn.executable("claude") == 0 then
    return notify("Claude Code não está instalado (`claude` no PATH): :DevCheck", vim.log.levels.ERROR)
  end
  local ok_term, term = pcall(require, "claudecode.terminal")
  if not ok_term then
    return notify("O plugin claudecode.nvim não carregou (extra ai.claudecode)", vim.log.levels.ERROR)
  end
  local target = dir or (M.base() .. "/" .. M.slug(name))
  local tab = M.tab_of(target) -- o curso já tem aba: volta para ela em vez de abrir outra
  local active = term.get_active_terminal_bufnr()
  local term_opts = { cwd = target, split_side = "right", snacks_win_opts = { position = "bottom", height = 0.4 } }
  if tab and active and M.session and M.session.buf == active and M.session.dir == target then
    vim.api.nvim_set_current_tabpage(tab)
    term.open(term_opts) -- a conversa do curso continua a mesma; só mostra e foca
    return notify("O curso de " .. M.title(target) .. " já estava aberto: voltei para a aba dele")
  end
  local function open()
    dir = assert(M.prepare(name, nil, dir)) -- só aqui: recusar a pergunta abaixo não deixa pasta criada
    offer_rules(dir)
    if tab and vim.api.nvim_tabpage_is_valid(tab) then
      vim.api.nvim_set_current_tabpage(tab) -- a aba ficou sem o professor (outra conversa o fechou)
    else
      vim.cmd("tabnew")
      vim.cmd("tcd " .. vim.fn.fnameescape(dir)) -- pickers e explorer desta aba ficam na pasta do curso
      vim.cmd("edit " .. vim.fn.fnameescape(M.current_file(dir)))
      vim.t.aprender_dir = dir
    end
    term.open(term_opts, require("custom.base.sistema_operacional").quote(M.first_prompt(dir)))
    local function remember()
      M.session = { dir = dir, buf = term.get_active_terminal_bufnr() }
    end
    remember()
    vim.schedule(remember) -- o provedor do terminal pode criar o buffer só no próximo ciclo
    notify("Curso de " .. M.title(dir) .. " · " .. vim.fn.fnamemodify(dir, ":~"))
  end
  -- só existe um terminal do Claude por vez: outra conversa aberta fecha antes (com confirmação)
  if active then
    if vim.fn.confirm("Já há uma conversa com o Claude aberta. Fechar para abrir o curso?", "&Sim\n&Não", 2) ~= 1 then
      return
    end
    term.close()
  end
  open()
end

--- :Aprender [assunto] — sem assunto, lista os cursos começados e oferece um novo
function M.open(name)
  if name and vim.trim(name) ~= "" then
    local found = M.find(name)
    return M.start(found and found.title or name, found and found.dir)
  end
  local items = M.subjects()
  items[#items + 1] = { new = true }
  vim.ui.select(items, {
    prompt = "Aprender",
    format_item = function(it)
      return it.new and "󰐕 Novo assunto…" or ("󰑴 " .. it.title .. "  (" .. it.slug .. ")")
    end,
  }, function(it)
    if not it then
      return
    elseif it.new then
      require("custom.base.avisos_e_perguntas").input("O que você quer aprender? ", "", function(v)
        if v ~= "" and M.slug(v) ~= "" then
          M.start(v)
        end
      end)
    else
      M.start(it.title, it.dir)
    end
  end)
end

return M
