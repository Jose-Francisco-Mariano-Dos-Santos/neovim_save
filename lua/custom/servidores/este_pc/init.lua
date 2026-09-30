------------------------------------------------------------------
-- ESTE PC (<leader>kh): deixar outro aparelho da REDE LOCAL entrar neste PC
-- por SSH — só com chave, sem root, com prazo. Ligar/desligar/endurecer.
-- De outra rede: link temporário pela porta 443 (../compartilhar/pinggy.lua).
--
-- Partes (lua/custom/servidores/este_pc/):
--   init.lua           esta tela (ligar, desligar, prazo)
--   receber_chave.lua  receber a chave do outro aparelho por curl e conferir
--   chaves.lua         <leader>kA: quem pode entrar (~/.ssh/authorized_keys)
--   sistema.lua        o servidor SSH em Linux, macOS e Windows (scripts)
-- O prazo e o aviso ao vencer ficam em ../seguranca/registro.lua.
------------------------------------------------------------------
local M = {}
local O = require("custom.base.os") -- Linux / macOS / Windows
local Sistema = require("custom.servidores.este_pc.sistema")
local Receber = require("custom.servidores.este_pc.receber_chave")
local Registro = require("custom.servidores.seguranca.registro")
local Varredura = require("custom.servidores.seguranca.varredura")
local notify = require("custom.base.ui").notifier("SSH deste PC")

---------------------------------------------------------------
-- SSH deste PC (permitir que outro aparelho da rede acesse este PC)
---------------------------------------------------------------
local function lan_ip()
  return O.lan_ip() or "IP-DESTE-PC"
end

local function user()
  return vim.env.USER or vim.env.USERNAME or "usuario"
end

--- Pede a chave do outro aparelho → cb(key) ou cb(nil) = nenhuma nova.
--- Cancelar não chama cb.
function M.ask_key(cb)
  vim.ui.select({
    "Receber do celular/notebook (curl, sem digitar)",
    "Colar a chave",
    "Nenhuma nova (só as já autorizadas)",
  }, { prompt = "Chave pública do outro aparelho" }, function(choice, idx)
    if not choice then
      return
    elseif idx == 1 then
      Receber.receive_key(cb)
    elseif idx == 2 then
      Receber.paste_key(cb)
    else
      cb(nil)
    end
  end)
end

--- Linux/macOS: grava a chave agora. Windows: vai dentro do script (admin).
--- → chave que ainda precisa ir para o script
local function key_for_script(key)
  if not key then
    return ""
  end
  if O.is_win then
    return key.line
  end
  Receber.authorize_key(key)
  return ""
end

function M.ssh_disable(after)
  local Exec = require("custom.servidores.executar")
  if vim.env.SSH_CONNECTION then
    notify("Você está conectado por SSH agora: desligar derruba esta sessão", vim.log.levels.WARN)
  end
  local script, admin = Sistema.ssh_disable_script()
  Exec.confirm_run(nil, "Desligar SSH deste PC", script, function(code)
    if code == 0 then
      local st = Registro.read_state()
      st.ssh_until = nil
      Registro.write_state(st)
      Registro.items["ssh-local"] = nil
      notify("Fechado: SSH deste PC")
    elseif Registro.items["ssh-local"] then
      Registro.items["ssh-local"].closing = false -- falhou: o prazo volta a perguntar
    end
    if after then
      after()
    end
  end, nil, { admin = admin })
end

--- SSH deste PC a partir de OUTRA rede: túnel tls do pinggy.io pela porta 443
--- (passa por redes que bloqueiam a 22 e isolam os aparelhos). Máx. 1 h.
--- ssh_info: resultado da varredura (recusa se o SSH aceitar senha)
function M.remote_ssh(ssh_info)
  local Pinggy = require("custom.servidores.compartilhar.pinggy")
  if ssh_info and ssh_info.password then
    return notify(
      "O SSH deste PC ainda aceita SENHA: pela internet qualquer um poderia tentar adivinhar."
        .. " Escolha antes “Endurecer (só chave, sem root)”.",
      vim.log.levels.ERROR
    )
  end
  if Registro.items["ssh-remoto"] then
    return notify("O acesso de outra rede já está aberto: veja em <leader>kz", vim.log.levels.WARN)
  end
  vim.ui.select({ "Abrir por 1 hora", "Cancelar" }, {
    prompt = "Abrir o SSH deste PC para outra rede (só com chave, link muda a cada vez, máx. 1 h)?",
  }, function(c)
    if c ~= "Abrir por 1 hora" then
      return
    end
    notify("Criando o link temporário pela porta 443 (uns 5 a 10 segundos)...")
    local proc
    proc = Pinggy.tunnel(22, "tls", function(url, err)
      if not url then
        pcall(function()
          proc:kill(15)
        end)
        return notify("Não consegui abrir: " .. tostring(err), vim.log.levels.ERROR)
      end
      local cmd = Pinggy.ssh_command(user(), (url:gsub("^tls://", "")))
      Registro.register({
        id = "ssh-remoto",
        label = "SSH deste PC (outra rede)",
        audience = "internet",
        risk = "alto",
        url = cmd,
        ttl = Pinggy.MAX,
        close = function()
          pcall(function()
            proc:kill(15)
          end)
        end,
      })
      vim.fn.setreg("+", cmd)
      notify(
        "SSH deste PC aberto para outra rede por 1 h. No OUTRO computador rode (copiado):\n\n"
          .. cmd
          .. "\n\n(precisa da chave autorizada e do openssl; no Windows use o Git Bash."
          .. " Fechar antes: <leader>kz)"
      )
    end)
  end)
end

--- <leader>kh: ligar/desligar o acesso SSH a este PC
function M.local_ssh()
  local Exec = require("custom.servidores.executar")
  Varredura.scan(function(r)
    if r.ssh and r.ssh.on then
      local extra = r.ssh.password and " — ACEITA SENHA (risco alto)" or " — só com chave"
      return vim.ui.select({
        "Desligar SSH deste PC",
        "Endurecer (só chave, sem root)",
        "Autorizar a chave de outro aparelho",
        "Chaves autorizadas (ver, adicionar, remover)",
        "Acesso de outra rede (link temporário, 1 h)",
        "Manter como está",
      }, {
        prompt = "SSH deste PC está LIGADO" .. extra,
      }, function(choice)
        if choice == "Desligar SSH deste PC" then
          M.ssh_disable()
        elseif choice == "Acesso de outra rede (link temporário, 1 h)" then
          M.remote_ssh(r.ssh)
        elseif choice == "Chaves autorizadas (ver, adicionar, remover)" then
          require("custom.servidores.este_pc.chaves").open()
        elseif choice == "Autorizar a chave de outro aparelho" and not O.is_win then
          M.ask_key(function(key)
            if key then
              Receber.authorize_key(key) -- só o arquivo: o SSH já está ligado
            end
          end)
        elseif choice == "Endurecer (só chave, sem root)" or choice == "Autorizar a chave de outro aparelho" then
          M.ask_key(function(key)
            local script, admin = Sistema.ssh_enable_script(key_for_script(key), user(), lan_ip())
            Exec.confirm_run(nil, "SSH deste PC", script, nil, nil, { admin = admin })
          end)
        end
      end)
    end
    Exec.explain("SSH deste PC", {
      "# Permitir que outro aparelho acesse este PC por SSH",
      "",
      "Útil para usar este PC a partir do notebook/celular **na mesma rede**:",
      "terminal remoto, copiar arquivos (scp/rsync), rodar programas.",
      "",
      "O que será feito (com prévia antes):",
      "- instala/liga o servidor SSH (Linux: openssh-server · macOS: Login Remoto ·",
      "  Windows: OpenSSH Server, numa janela de administrador);",
      "- **só chave** (sem senha, sem root) — quem não tiver a chave não entra;",
      "- libera a porta 22 **só para a rede local** (ufw no Linux, Firewall do Windows);",
      "- fica ligado pelo **prazo** que você escolher; ao vencer, o Neovim pergunta se desliga.",
      "",
      "No outro aparelho, gere a chave (`ssh-keygen -t ed25519`). Para mandá-la,",
      "escolha **Receber**: o Neovim mostra um comando `curl` para rodar lá",
      "(sem digitar a chave: um caractere trocado = acesso negado) e a",
      "impressão digital para conferir com `ssh-keygen -lf ~/.ssh/id_ed25519.pub`.",
      "",
      "> **De outra rede** (ou numa rede que isola os aparelhos): depois de ligar,",
      "> abra `<leader>kh` de novo → **Acesso de outra rede**. Cria um link temporário",
      "> pela porta 443 (pinggy.io, máx. 1 h, só com chave) e copia o comando para o",
      "> outro computador. Para algo fixo, prefira uma VPS (`<leader>kw`).",
    })
    M.ask_key(function(key)
      vim.ui.select(
        { { 3600, "1 hora" }, { 4 * 3600, "4 horas" }, { 24 * 3600, "1 dia" }, { false, "Até eu desligar" } },
        {
          prompt = "Por quanto tempo deixar o SSH ligado?",
          format_item = function(x)
            return x[2]
          end,
        },
        function(dur)
          if not dur then
            return
          end
          local script, admin = Sistema.ssh_enable_script(key_for_script(key), user(), lan_ip())
          Exec.confirm_run(nil, "Ligar SSH deste PC", script, function(code)
            if code ~= 0 then
              return
            end
            local st = Registro.read_state()
            st.ssh_until = dur[1] and (os.time() + dur[1]) or nil
            Registro.write_state(st)
            Registro.register({
              id = "ssh-local",
              kind = "ssh-local",
              manual_close = true, -- desligar precisa de confirmação + sudo
              label = "SSH deste PC",
              audience = "rede local",
              risk = "medio",
              url = ("ssh %s@%s"):format(user(), lan_ip()),
              ttl = dur[1] or nil,
              close = function()
                M.ssh_disable()
              end,
            })
          end, nil, { admin = admin })
        end
      )
    end)
  end)
end

return M
