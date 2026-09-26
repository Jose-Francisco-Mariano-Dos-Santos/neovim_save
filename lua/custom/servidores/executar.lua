------------------------------------------------------------------
-- SERVIDORES · EXECUTAR: todo script que mexe num servidor ou neste PC
-- aparece numa PRÉVIA editável (<CR> executa, q cancela) e roda num
-- terminal que avisa ao terminar. Usado por publicar/, este_pc/,
-- compartilhar/ e pelo painel.
--
--   Exec.confirm_run(servidor|nil, "Título", script, function(código) end, {"nota"}, {admin=true})
--   Exec.explain("Título", linhas_markdown)   janela de explicação (q fecha)
------------------------------------------------------------------
local M = {}
local api = vim.api
local O = require("custom.base.os") -- Linux / macOS / Windows
local ui = require("custom.base.ui")
local float = ui.float
local Ssh = require("custom.servidores.ssh")
local Comum = require("custom.servidores.publicar.comum")
local where = Comum.where
local function where(server)
  return server and (" · " .. server.name) or ""
end
local notify = require("custom.base.ui").notifier("Deploy")

--- Mostra `script` antes de rodar. O texto pode ser editado; <CR> executa o
--- que estiver no buffer, q cancela.
---@param opts {title:string, script:string, run:fun(script:string), note?:string[]}
function M.preview(opts)
  local lines = {}
  for _, l in ipairs(opts.note or {}) do
    lines[#lines + 1] = "# " .. l -- "#" é comentário no bash e no PowerShell
  end
  if #lines > 0 then
    lines[#lines + 1] = ""
  end
  vim.list_extend(lines, vim.split(opts.script, "\n"))
  local buf, close = float(opts.title, lines, opts.ft or "sh", " <CR> executar · q cancelar · dá para editar antes ")
  vim.keymap.set("n", "<CR>", function()
    local text = table.concat(api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
    close()
    opts.run(text)
  end, { buffer = buf, nowait = true })
end

--- Texto explicativo (markdown), para o que precisa ser feito no painel/site
function M.explain(title, lines)
  float(title, lines, "markdown", " q fecha ")
end

---------------------------------------------------------------
-- Execução: terminal com aviso ao terminar
---------------------------------------------------------------
--- comando remoto que roda `script` (qualquer tamanho/aspas) num arquivo temporário
function M.remote_cmd(script)
  return ('f=$(mktemp) && echo %s | base64 -d > "$f" && bash "$f"; rc=$?; rm -f "$f"; exit $rc'):format(
    vim.base64.encode(script)
  )
end

--- Abre um terminal com `cmd` (lista) e chama on_exit(código) ao terminar
function M.terminal(cmd, title, on_exit)
  local buf
  if _G.Snacks and Snacks.terminal then
    local t = Snacks.terminal.open(
      cmd,
      { auto_close = false, win = { position = "float", width = 0.9, height = 0.85, title = " " .. title .. " " } }
    )
    buf = t and t.buf
  else
    vim.cmd.tabnew()
    vim.fn.jobstart(cmd, { term = true })
    buf = api.nvim_get_current_buf()
    vim.cmd.startinsert()
  end
  if buf and on_exit then
    api.nvim_create_autocmd("TermClose", {
      buffer = buf,
      once = true,
      callback = function()
        local code = vim.v.event.status
        vim.schedule(function()
          on_exit(code)
        end)
      end,
    })
  end
end

--- Roda um script no servidor (bash, via ssh) ou local (server=nil) num terminal.
--- Local: bash/sh no Linux/macOS, PowerShell no Windows (admin = janela elevada).
function M.run_script(server, script, title, on_exit, admin)
  local cmd = server and vim.list_extend(Ssh.ssh_base(server, { tty = true }), { M.remote_cmd(script) })
    or O.script_cmd(script, admin)
  M.terminal(cmd, title .. where(server), on_exit)
end

--- Prévia → terminal → on_exit(código). opts.admin: local no Windows como administrador
function M.confirm_run(server, title, script, on_exit, note, opts)
  opts = opts or {}
  M.preview({
    title = title .. where(server),
    script = script,
    note = note,
    ft = (not server and O.is_win) and "ps1" or "sh",
    run = function(s)
      M.run_script(server, s, title, on_exit, opts.admin)
    end,
  })
end

function M.finished(title, after)
  return function(code)
    if code == 0 then
      notify(title .. ": concluído")
    else
      notify(title .. (": terminou com erro (código %d) — veja o terminal"):format(code), vim.log.levels.WARN)
    end
    if after then
      after(code == 0)
    end
  end
end

return M
