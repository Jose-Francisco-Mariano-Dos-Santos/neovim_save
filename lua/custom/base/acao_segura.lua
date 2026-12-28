------------------------------------------------------------------
-- BASE · AÇÃO SEGURA: envolve um comando que mexe na rede para que, no pior
-- caso, ele não valha. A volta é agendada ANTES (fora do Neovim: sobrevive a
-- fechar ou travar), depois a internet é conferida e, se caiu, tudo é desfeito.
--
--   Segura.script({ fazer = "...", desfazer = "...", sudo?, prazo?, confirmar? }) → script bash
--   Segura.gravar(caminho, texto) → true | nil, erro   troca um arquivo seu só com o novo inteiro no disco
--   Segura.terminou("Título", após?) → função(código) para o fim do terminal
--
-- Códigos de saída: 3 = nada mudou · 4 = foi desfeito.
-- A volta agendada usa o systemd (Linux). Sem ele: confere e desfaz só enquanto o terminal vive.
------------------------------------------------------------------
local M = {}
local O = require("custom.base.sistema_operacional")
local ui = require("custom.base.avisos_e_perguntas")

M.NADA_MUDOU, M.DESFEITO = 3, 4

--- `sudo`: a volta precisa de administrador (vira temporizador do sistema, pedido junto com o comando)
--- `ja`: teste (shell) de que isso já está ligado: não roda, senão desfazer derrubaria o que já funcionava
--- `confirmar`: a queda da internet é esperada; quem decide é você, digitando ok dentro do prazo
---@param a {fazer:string, desfazer:string, ja?:string, sudo?:boolean, prazo?:integer, confirmar?:boolean}
function M.script(a)
  if O.is_win then
    return a.fazer
  end
  local prazo = a.prazo or 90
  local sd = a.sudo and "sudo systemd-run" or "systemd-run --user"
  local ctl = a.sudo and "sudo systemctl" or "systemctl --user"
  local ver = a.sudo and "systemctl" or ctl -- só olhar não pede senha
  local L = {
    "[ -n \"$BASH_VERSION\" ] || { echo 'Precisa do bash para rodar protegido: nada mudou.'; exit 3; }",
    "# PROTEGIDO: se a internet cair, o comando falhar ou esta janela fechar, desfaz sozinho.",
    "internet() { for u in https://www.cloudflare.com/cdn-cgi/trace https://www.google.com/generate_204; do",
    "  curl --noproxy '*' -sf -m 5 -o /dev/null \"$u\" && return 0; done; return 1; }",
    "desfazer() { " .. a.desfazer .. "; }",
    "volta=nvim-volta-$$; agendada=",
    'cancelar() { [ -z "$agendada" ] || ' .. ctl .. ' stop "$volta.timer" 2>/dev/null; }',
    "voltar() { trap '' INT TERM HUP; echo; echo \"Desfazendo: $1\"",
    "  if desfazer; then cancelar; echo 'Desfeito: a rede voltou a ser como antes.'",
    "  else echo 'O comando de volta falhou aqui; se foi agendado, ele ainda tenta no prazo.'; fi; exit 4; }",
    "command -v curl >/dev/null || { echo 'Falta o curl para conferir a internet: nada mudou.'; exit 3; }",
    a.ja and ("if " .. a.ja .. "; then echo 'Isto já está ligado: nada mudou.'; exit 3; fi") or "",
    "tinha=; internet && tinha=1",
  }
  if O.is_linux then
    vim.list_extend(L, {
      "# a volta fica marcada antes de mudar qualquer coisa",
      ('if %s --quiet --collect --unit="$volta" --on-active=%d --timer-property=AccuracySec=1s sh -c %s'):format(
        sd,
        prazo,
        vim.fn.shellescape(a.desfazer)
      ),
      "then agendada=1; else echo 'Não consegui agendar a volta automática: nada mudou.'; exit 3; fi",
    })
  end
  vim.list_extend(L, {
    "trap 'voltar interrompido' INT TERM HUP",
    "{ " .. a.fazer .. "; } || voltar 'o comando falhou'",
  })
  local ask = {
    ("r=; read -t %d -rp 'Tudo certo? Digite ok em até %d s (senão, desfaz): ' r"):format(prazo - 30, prazo - 30),
    'case "$r" in ok|OK|Ok) ;; *) voltar "sem confirmação" ;; esac',
  }
  if a.confirmar then
    vim.list_extend(L, ask)
  else
    vim.list_extend(L, {
      'if [ -n "$tinha" ]; then',
      "  tem=; for i in 1 2 3; do internet && { tem=1; break; }; sleep 2; done",
      "  [ -n \"$tem\" ] || voltar 'ficou sem internet'",
      "else echo 'Já estava sem internet antes: não dá para comparar, a mudança fica.'; fi",
      "# por SSH, só você sabe se a conexão sobreviveu",
      'if [ -n "$SSH_CONNECTION" ]; then',
      "  " .. ask[1],
      "  " .. ask[2],
      "fi",
    })
  end
  vim.list_extend(L, {
    "# demorou mais que o prazo? então a volta já rodou: não dizer que deu certo",
    'if [ -n "$agendada" ] && ! ' .. ver .. ' is-active -q "$volta.timer"; then voltar "o prazo venceu"; fi',
    "trap - INT TERM HUP; cancelar",
    "echo 'Pronto: conferido.'",
  })
  return table.concat(L, "\n")
end

--- Grava só para você ler (600). O arquivo antigo só sai quando o novo está inteiro no disco:
--- com disco cheio ou queda no meio, fica o de antes. Segue link simbólico (dotfiles).
function M.gravar(path, text)
  local uv = vim.uv
  local file = uv.fs_realpath(path) or path
  local tmp = ("%s.%d.tmp"):format(file, uv.os_getpid())
  local fd, err = uv.fs_open(tmp, "w", tonumber("600", 8))
  if not fd then
    return nil, err
  end
  local n, werr = uv.fs_write(fd, text)
  local ok = n == #text
  if ok then
    ok, werr = uv.fs_fsync(fd)
  end
  uv.fs_close(fd)
  if ok then
    pcall(uv.fs_chmod, tmp, tonumber("600", 8))
    ok, werr = uv.fs_rename(tmp, file)
  end
  if not ok then
    uv.fs_unlink(tmp)
    return nil, werr or "disco cheio?"
  end
  return true
end

--- aviso do fim, separando "não rodou" e "foi desfeito" de um erro comum
function M.terminou(titulo, apos)
  local notify = ui.notifier(titulo)
  return function(code)
    if code == M.NADA_MUDOU then
      notify("Não rodou: nada mudou (motivo no terminal)", vim.log.levels.WARN)
    elseif code == M.DESFEITO then
      notify("Foi desfeito para não te deixar sem rede (motivo no terminal)", vim.log.levels.WARN)
    elseif code == 0 then
      notify("Concluído")
    else
      notify(("Terminou com erro (código %d): veja o terminal"):format(code), vim.log.levels.WARN)
    end
    if apos then
      apos(code == 0)
    end
  end
end

return M
