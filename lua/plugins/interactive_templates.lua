return {
  "folke/which-key.nvim",
  event = "VeryLazy",
  opts = function(_, opts)
    ------------------------------------------------------------------
    -- UTEIS.NVIM
    -- Templates, árvore de arquivos com conteúdo, execução de comandos,
    -- verificação de dependências e empacotamento (zip/tar/scp).
    --
    -- Config opcional: um módulo `uteis` no seu runtimepath
    -- (ex: lua/uteis.lua ou lua/uteis/init.lua) retornando:
    --   return { author = "Seu Nome", email = "voce@exemplo.com" }
    ------------------------------------------------------------------

    local unpack = unpack or table.unpack

    -- Trim de passada única (evita 2 gsubs completos por chamada)
    local function trim(s)
      return (s:match("^%s*(.-)%s*$"))
    end

    ---------------------------------------------------------------
    -- 0) Config e helpers genéricos de execução
    ---------------------------------------------------------------
    -- Memoizado: evita refazer pcall(require, ...) e realocar a tabela
    -- a cada arquivo criado (antes era chamado até 2x por arquivo).
    local author_config_cache
    local function get_author_config()
      if author_config_cache then
        return author_config_cache
      end
      local ok, cfg = pcall(require, "uteis")
      author_config_cache = {
        author = (ok and cfg.author) or "Draedon: JFMS",
        email = (ok and cfg.email) or "josefranciscomarino.santos@gmail.com",
      }
      return author_config_cache
    end

    -- Execução síncrona simples (para checagens rápidas/bloqueantes)
    local function run_sync(cmd, cwd)
      if cwd and cwd ~= "" then
        cmd = "cd " .. vim.fn.shellescape(cwd) .. " && " .. cmd
      end
      local output = vim.fn.system(cmd)
      return vim.v.shell_error == 0, output
    end

    -- Execução assíncrona (não trava o editor), notifica ao terminar.
    -- `cmd` pode ser string (shell) ou lista (argv), como em vim.fn.jobstart.
    local function run_async(cmd, cwd, label)
      label = label or (type(cmd) == "table" and table.concat(cmd, " ") or cmd)
      local stderr_lines = {}
      local job_opts = {
        stdout_buffered = true,
        stderr_buffered = true,
        on_stderr = function(_, data)
          stderr_lines = data
        end,
        on_exit = function(_, code)
          if code == 0 then
            vim.notify("✔ " .. label, vim.log.levels.INFO)
          else
            local err = trim(table.concat(stderr_lines, "\n"))
            vim.notify("✘ " .. label .. (err ~= "" and (":\n" .. err) or " (código " .. code .. ")"), vim.log.levels.ERROR)
          end
        end,
      }
      if cwd and cwd ~= "" then
        job_opts.cwd = cwd
      end
      vim.fn.jobstart(cmd, job_opts)
    end

    local function prompt_run_command()
      local cmd = vim.fn.input("Comando: ")
      if cmd == "" then
        return
      end
      local cwd = vim.fn.expand("%:p:h")
      run_async(cmd, cwd, cmd)
    end

    ---------------------------------------------------------------
    -- 1) Verificação de dependências (binários / pacotes / plugins)
    ---------------------------------------------------------------
    local dependency_checkers = {
      bin = function(name)
        local found = vim.fn.executable(name) == 1
        return found, "binário '" .. name .. "' " .. (found and "encontrado" or "NÃO encontrado") .. " no PATH"
      end,
      npm = function(name)
        local ok = run_sync("npm ls " .. vim.fn.shellescape(name) .. " --depth=0")
          or run_sync("npm ls -g " .. vim.fn.shellescape(name) .. " --depth=0")
        return ok, "pacote npm '" .. name .. "' " .. (ok and "instalado" or "NÃO instalado")
      end,
      pip = function(name)
        local ok = run_sync("python3 -m pip show " .. vim.fn.shellescape(name))
        return ok, "pacote pip '" .. name .. "' " .. (ok and "instalado" or "NÃO instalado")
      end,
      cargo = function(name)
        local ok, out = run_sync("cargo install --list")
        local found = ok and out:find(name, 1, true) ~= nil
        return found, "crate '" .. name .. "' " .. (found and "instalado via cargo install" or "não encontrado em 'cargo install --list'")
      end,
      apt = function(name)
        local ok = run_sync("dpkg -s " .. vim.fn.shellescape(name))
        return ok, "pacote apt '" .. name .. "' " .. (ok and "instalado" or "NÃO instalado")
      end,
      plugin = function(name)
        local ok = pcall(require, name)
        return ok, "módulo lua '" .. name .. "' " .. (ok and "carregável" or "NÃO encontrado")
      end,
    }

    -- spec no formato "tipo:nome" — ex: "bin:git", "npm:axios", "pip:requests"
    local function check_dependency(spec)
      local kind, name = spec:match("^([%w_]+):(.+)$")
      if not kind or not dependency_checkers[kind] then
        return false, "tipo de verificação desconhecido: '" .. spec .. "' (use bin:, npm:, pip:, cargo:, apt: ou plugin:)"
      end
      return dependency_checkers[kind](name)
    end

    local function prompt_check_dependency()
      local spec = vim.fn.input("Verificar dependência (tipo:nome, ex: bin:git): ")
      if spec == "" then
        return
      end
      local ok, msg = check_dependency(spec)
      vim.notify(msg, ok and vim.log.levels.INFO or vim.log.levels.WARN)
    end

    ---------------------------------------------------------------
    -- 2) Cache de variáveis nomeadas (usado por {{_ask:Nome_}})
    ---------------------------------------------------------------
    local named_var_cache = {}

    ---------------------------------------------------------------
    -- 3) Motor de expansão de variáveis do template
    ---------------------------------------------------------------
    local function to_camel(str)
      local parts = {}
      local up = true
      for idx = 1, #str do
        local c = str:sub(idx, idx)
        if c == "_" or c == "-" then
          up = true
        else
          parts[#parts + 1] = up and c:upper() or c
          up = false
        end
      end
      return table.concat(parts)
    end

    local function expand_template_vars(content, file_name)
      local cfg = get_author_config()
      local base_name = vim.fn.fnamemodify(file_name, ":t:r")
      local camel_name = to_camel(base_name)

      local vars = {
        date_ = os.date("%Y-%m-%d %H:%M:%S"),
        author_ = cfg.author,
        email_ = cfg.email,
        file_name_ = base_name,
        upper_file_ = string.upper(base_name),
        camel_file_ = camel_name,
        camel_case_file_ = camel_name,
        cursor_ = "",
      }

      -- Uma única varredura para todas as variáveis estáticas, em vez de
      -- uma gsub completa por variável (eram 8 passadas pelo conteúdo).
      content = content:gsub("{{_([%w_]+_)}}", function(key)
        local value = vars[key]
        if value ~= nil then
          return value
        end
        return "{{_" .. key .. "}}"
      end)

      -- {{_variable_}} → pergunta TODA vez (comportamento intencional)
      content = content:gsub("{{_variable_}}", function()
        return vim.fn.input("Variable name: ", "")
      end)

      -- {{_ask:Nome_}} → pergunta UMA vez por nome distinto.
      -- Reaproveita a resposta em qualquer ocorrência seguinte do
      -- mesmo nome (inclusive em outros arquivos da mesma estrutura).
      -- Enter em branco vira "não definido".
      content = content:gsub("{{_ask:([%w_%-]+)_}}", function(var_name)
        if named_var_cache[var_name] == nil then
          local ok_input, answer = pcall(vim.fn.input, "Valor para '" .. var_name .. "' (Enter = não definido): ")
          if not ok_input or answer == "" then
            answer = "não definido"
          end
          named_var_cache[var_name] = answer
        end
        return named_var_cache[var_name]
      end)

      -- {{_lua:expressão_}} com ambiente isolado
      content = content:gsub("{{_lua:(.-)_}}", function(expr)
        local fn = load("return " .. expr, "template_lua", "t", {})
        if not fn then
          return "{{_lua:" .. expr .. "_}}"
        end
        local success, result = pcall(fn)
        return success and tostring(result) or ("{{_lua:" .. expr .. "_}}")
      end)

      return content
    end

    ---------------------------------------------------------------
    -- 4) Header inteligente por extensão
    ---------------------------------------------------------------
    local function make_header(file_name, author, email)
      local date = os.date("%Y-%m-%d")
      local ext = vim.fn.fnamemodify(file_name, ":e"):lower()

      local styles = {
        ["c"] = { "// ", "" },
        ["cpp"] = { "// ", "" },
        ["h"] = { "// ", "" },
        ["hpp"] = { "// ", "" },
        ["java"] = { "// ", "" },
        ["js"] = { "// ", "" },
        ["ts"] = { "// ", "" },
        ["rs"] = { "// ", "" },
        ["go"] = { "// ", "" },
        ["py"] = { "# ", "" },
        ["lua"] = { "-- ", "" },
        ["sh"] = { "# ", "" },
        ["bash"] = { "# ", "" },
        ["md"] = { "<!-- ", " -->" },
        ["html"] = { "<!-- ", " -->" },
        ["xml"] = { "<!-- ", " -->" },
      }

      local prefix, suffix = unpack(styles[ext] or { "-- ", "" })

      return table.concat({
        prefix .. "Autor: " .. author .. suffix,
        prefix .. "Email: " .. email .. suffix,
        prefix .. "Data: " .. date .. suffix,
        prefix .. "Arquivo: " .. file_name .. suffix,
        "",
        "",
      }, "\n")
    end

    local function create_file(dir, name, raw_body)
      local file_path = dir .. "/" .. name
      local out = io.open(file_path, "w")
      if not out then
        vim.notify("Falha ao criar: " .. file_path, vim.log.levels.ERROR)
        return
      end
      local cfg = get_author_config()
      local body = expand_template_vars(raw_body or "", name)
      out:write(make_header(name, cfg.author, cfg.email) .. body .. "\n")
      out:close()
    end

    ---------------------------------------------------------------
    -- 5) PARSER NÃO-GULOSO da estrutura de pastas
    -- Usa índice + recursive descent. Suporta:
    --   pasta( ... )                    → cria diretório
    --   arquivo.ext                     → cria arquivo vazio (+ header)
    --   arquivo.ext: <<<TAG ... TAG     → cria arquivo com conteúdo literal
    --                                     (TAG é um marcador à sua escolha,
    --                                     ex: <<<EOF ... EOF)
    --   !comando aqui                   → executa comando no diretório atual
    --   ?tipo:nome                      → verifica dependência (bin/npm/pip/...)
    ---------------------------------------------------------------
    local function process_structure(input, base_path, file_contents)
      file_contents = file_contents or {}

      -- Protege blocos de conteúdo ANTES de qualquer normalização de
      -- espaços, para não perder indentação/quebras de linha do conteúdo.
      -- Sintaxe heredoc (marcador único, escolhido por você — igual ao
      -- <<'EOF' do bash), para nunca colidir com nada do próprio conteúdo:
      --
      --   arquivo.ext: <<<TAG
      --   qualquer coisa aqui, incluindo ``` ou """ livremente
      --   TAG
      --
      -- O bloco só termina numa linha que contenha EXATAMENTE o marcador
      -- (escolha um TAG improvável de aparecer sozinho no conteúdo).
      local content_store = {}
      local block_id = 0
      input = input:gsub("<<<([%w_]+)[ \t]*\r?\n(.-)\r?\n[ \t]*%1[ \t]*", function(tag, inner)
        block_id = block_id + 1
        local key = "\1C" .. block_id .. "\1"
        content_store[key] = inner
        return key
      end)

      local i = 1
      local len = #input

      local function skip_whitespace()
        local _, e = input:find("^%s+", i)
        if e then
          i = e + 1
        end
      end

      local function parse_name()
        skip_whitespace()
        local s, e = input:find("^[%w_%-%.]+", i)
        if not s then
          return nil
        end
        i = e + 1
        return input:sub(s, e)
      end

      -- Lê texto até a próxima vírgula ou ')' no nível 0 (respeita
      -- parênteses aninhados dentro do próprio comando/spec).
      -- Usa string.byte (sem alocar substring a cada caractere).
      local BYTE_LPAREN, BYTE_RPAREN, BYTE_COMMA = 40, 41, 44

      local function parse_until_delim()
        skip_whitespace()
        local start = i
        local depth = 0
        while i <= len do
          local b = string.byte(input, i)
          if b == BYTE_LPAREN then
            depth = depth + 1
          elseif b == BYTE_RPAREN then
            if depth == 0 then
              break
            end
            depth = depth - 1
          elseif b == BYTE_COMMA and depth == 0 then
            break
          end
          i = i + 1
        end
        return trim(input:sub(start, i - 1))
      end

      local function parse_content_ref()
        local m = input:match("^\1C%d+\1", i)
        if m then
          i = i + #m
          return content_store[m]
        end
        return nil
      end

      local function parse_node(current_path)
        skip_whitespace()
        if i > len then
          return
        end

        local sigil = input:sub(i, i)

        -- Comando: !npm install
        if sigil == "!" then
          i = i + 1
          local cmd = parse_until_delim()
          if cmd ~= "" then
            run_async(cmd, current_path, cmd)
          end
          return
        end

        -- Verificação de dependência: ?bin:git
        if sigil == "?" then
          i = i + 1
          local spec = parse_until_delim()
          if spec ~= "" then
            local ok, msg = check_dependency(spec)
            vim.notify(msg, ok and vim.log.levels.INFO or vim.log.levels.WARN)
          end
          return
        end

        local name = parse_name()
        if not name then
          error("Nome esperado na posição " .. i)
        end

        skip_whitespace()

        -- É uma pasta? (tem parêntese de abertura)
        if i <= len and input:sub(i, i) == "(" then
          i = i + 1 -- consome '('
          local new_path = current_path .. "/" .. name
          vim.fn.mkdir(new_path, "p")

          while true do
            skip_whitespace()
            if i > len then
              error("Parêntese de fechamento esperado")
            end
            if input:sub(i, i) == ")" then
              i = i + 1
              break
            end
            if input:sub(i, i) == "," then
              i = i + 1
              skip_whitespace()
              if i <= len and input:sub(i, i) == ")" then
                i = i + 1
                break
              end
            end
            parse_node(new_path)
          end

          return new_path
        end

        -- Arquivo com conteúdo inline: nome: ```...```
        if i <= len and input:sub(i, i) == ":" then
          i = i + 1
          skip_whitespace()
          local body = parse_content_ref()
          create_file(current_path, name, body or "")
          return
        end

        -- Arquivo simples (corpo vindo de file_contents, se houver)
        create_file(current_path, name, file_contents[name])
      end

      -- Normaliza espaços e remove comentários de linha inteira
      -- (os blocos <<<TAG...TAG já foram protegidos acima).
      -- As 3 primeiras variantes (^...) cobrem o caso de comentário
      -- logo na primeira linha do manifesto (sem newline antes dele).
      local clean = input
        :gsub("\r\n", "\n")
        :gsub("^%s*//[^\n]*", "")
        :gsub("^%s*#[^\n]*", "")
        :gsub("^%s*%-%-[^\n]*", "")
        :gsub("\n%s*//[^\n]*", "")
        :gsub("\n%s*#[^\n]*", "")
        :gsub("\n%s*%-%-[^\n]*", "")
        :gsub("%s+", " ")
        :gsub("^%s+", "")
        :gsub("%s+$", "")

      input = clean
      i = 1
      len = #input

      local last_created = base_path
      local ok, err = pcall(function()
        while i <= len do
          skip_whitespace()
          if i > len then
            break
          end
          last_created = parse_node(base_path) or last_created
          skip_whitespace()
          if i <= len and input:sub(i, i) == "," then
            i = i + 1
          end
        end
      end)

      if not ok then
        vim.notify("Erro no parsing da estrutura: " .. tostring(err), vim.log.levels.ERROR)
        return nil
      end

      return last_created
    end

    ---------------------------------------------------------------
    -- 6) Compactação / Descompactação / Envio
    ---------------------------------------------------------------
    local function current_target()
      local path = vim.fn.expand("%:p")
      if path == "" then
        path = vim.fn.getcwd()
      end
      return path
    end

    local function compress_zip()
      local src = current_target()
      local out = vim.fn.input("Salvar .zip como: ", vim.fn.fnamemodify(src, ":r") .. ".zip")
      if out == "" then
        return
      end
      local dir = vim.fn.fnamemodify(src, ":h")
      local base = vim.fn.fnamemodify(src, ":t")
      run_async({ "zip", "-r", out, base }, dir, "Compactar (zip): " .. base)
    end

    local function compress_targz()
      local src = current_target()
      local out = vim.fn.input("Salvar .tar.gz como: ", vim.fn.fnamemodify(src, ":r") .. ".tar.gz")
      if out == "" then
        return
      end
      local dir = vim.fn.fnamemodify(src, ":h")
      local base = vim.fn.fnamemodify(src, ":t")
      run_async({ "tar", "-czf", out, base }, dir, "Compactar (tar.gz): " .. base)
    end

    local function decompress()
      local src = vim.fn.input("Arquivo para descompactar: ", current_target())
      if src == "" then
        return
      end
      local dir = vim.fn.fnamemodify(src, ":h")
      local base = vim.fn.fnamemodify(src, ":t")

      if base:match("%.zip$") then
        run_async({ "unzip", "-o", base }, dir, "Descompactar: " .. base)
      elseif base:match("%.tar%.gz$") or base:match("%.tgz$") then
        run_async({ "tar", "-xzf", base }, dir, "Descompactar: " .. base)
      elseif base:match("%.tar$") then
        run_async({ "tar", "-xf", base }, dir, "Descompactar: " .. base)
      else
        vim.notify("Formato não reconhecido (use .zip, .tar ou .tar.gz)", vim.log.levels.WARN)
      end
    end

    local function send_file()
      local src = current_target()
      local dest = vim.fn.input("Destino (usuario@host:/caminho/ ou /caminho/local): ")
      if dest == "" then
        return
      end
      if dest:match("^[%w_.%-]+@[%w_.%-]+:") then
        run_async({ "scp", "-r", src, dest }, nil, "Enviar via scp: " .. src .. " → " .. dest)
      else
        run_async({ "cp", "-r", src, dest }, nil, "Copiar: " .. src .. " → " .. dest)
      end
    end

    ---------------------------------------------------------------
    -- 7) Função principal
    ---------------------------------------------------------------
    local function apply_template_or_manifest()
      -- Zera o cache de variáveis nomeadas a cada nova execução
      named_var_cache = {}

      local starter_buf = vim.api.nvim_get_current_buf()
      local ft = vim.bo.filetype
      if ft == "" then
        ft = "cpp"
      end

      local template_dir = vim.fn.stdpath("config") .. "/templates/" .. ft
      if vim.fn.isdirectory(template_dir) == 0 then
        vim.notify("Nenhum diretório de templates para: " .. ft, vim.log.levels.WARN)
        return
      end

      local files = vim.tbl_filter(function(f)
        return f ~= "." and f ~= ".."
      end, vim.fn.readdir(template_dir) or {})

      if #files == 0 then
        vim.notify("Nenhum arquivo encontrado em: " .. template_dir, vim.log.levels.WARN)
        return
      end

      vim.ui.select(files, {
        prompt = "Selecione o template [" .. ft .. "]:",
      }, function(choice)
        if not choice then
          return
        end

        local template_path = template_dir .. "/" .. choice
        local f = io.open(template_path, "r")
        if not f then
          vim.notify("Não foi possível abrir o template: " .. choice, vim.log.levels.ERROR)
          return
        end
        local content = f:read("*all")
        f:close()

        local current_dir = vim.fn.expand("%:p:h")
        local file_name = vim.fn.expand("%:t")

        if file_name ~= "" then
          -- Aplica o conteúdo e variáveis diretamente no buffer atual
          local processed_content = expand_template_vars(content, file_name)
          local lines = vim.split(processed_content, "\n")
          vim.api.nvim_buf_set_lines(starter_buf, 0, -1, false, lines)
          vim.notify("Template '" .. choice .. "' aplicado com sucesso!", vim.log.levels.INFO)
        else
          -- Estrutura de pastas/manifesto
          process_structure(content, current_dir, {})
        end
      end)
    end

    ---------------------------------------------------------------
    -- 8) Keymaps
    ---------------------------------------------------------------
    opts.spec = opts.spec or {}
    vim.list_extend(opts.spec, {
      { "<leader>t", group = "Uteis" },
      { "<leader>tt", apply_template_or_manifest, desc = "Aplicar Template / Estrutura", mode = "n" },
      { "<leader>tx", prompt_run_command, desc = "Executar comando", mode = "n" },
      { "<leader>tv", prompt_check_dependency, desc = "Verificar dependência", mode = "n" },
      { "<leader>tc", group = "Compactar" },
      { "<leader>tcz", compress_zip, desc = "Compactar (.zip)", mode = "n" },
      { "<leader>tcg", compress_targz, desc = "Compactar (.tar.gz)", mode = "n" },
      { "<leader>td", decompress, desc = "Descompactar", mode = "n" },
      { "<leader>te", send_file, desc = "Enviar (scp/cp)", mode = "n" },
    })

    return opts
  end,
}
