------------------------------------------------------------------
-- ESTE PC (<leader>kh): deixar outro aparelho da REDE LOCAL entrar neste PC
-- por SSH — só com chave, sem root, com prazo. Ligar/desligar/endurecer.
-- De outra rede: link temporário pela porta 443 (../compartilhar/link_pinggy.lua).
--
-- Partes (lua/custom/servidores/este_pc/):
--   init.lua           esta tela (ligar, desligar, prazo)
--   receber_chave.lua  receber a chave do outro aparelho por curl e conferir
--   chaves_ssh.lua     <leader>kA: quem pode entrar (~/.ssh/authorized_keys)
--   servidor_ssh.lua   o servidor SSH em Linux, macOS e Windows (scripts)
-- O prazo e o aviso ao vencer ficam em ../seguranca/acessos_abertos.lua.
------------------------------------------------------------------
local M = {}
local O = require("custom.base.sistema_operacional") -- Linux / macOS / Windows
local Sistema = require("custom.servidores.este_pc.servidor_ssh")
local Receber = require("custom.servidores.este_pc.receber_chave")
local Registro = require("custom.servidores.seguranca.acessos_abertos")
local notify = require("custom.base.avisos_e_perguntas").notifier("SSH deste PC")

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

--- Pergunta a chave e monta o script → cb(script, admin). A chave entra no próprio
--- script: cancelar a prévia não deixa nada gravado.
local function build_script(opts, cb)
  M.ask_key(function(key)
    Receber.plan(key, function(p)
      cb(Sistema.ssh_enable_script(key and key.line or "", user(), lan_ip(), {
        ligado = opts.ligado,
        remover = p.remover,
      }))
    end)
  end)
end

function M.ssh_disable(after)
  local Exec = require("custom.servidores.executar_com_previa")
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

--- SSH deste PC a partir de OUTRA rede: um menu de caminhos ordenados por quanto
--- bloqueio cada um atravessa (Tailscale, link 443, serviço oculto Tor, chisel).
--- A lógica mora em este_pc/acesso_remoto.lua.
--- ssh_info: resultado da varredura (recusa se o SSH aceitar senha)
function M.remote_ssh(ssh_info)
  require("custom.servidores.este_pc.acesso_remoto").open(ssh_info)
end

--- <leader>kh: ligar/desligar o acesso SSH a este PC
function M.local_ssh()
  local Exec = require("custom.servidores.executar_com_previa")
  -- só o SSH: a varredura inteira esperaria o Docker, que pode não responder
  Sistema.ssh_server_status(function(ssh)
    local r = { ssh = ssh }
    if ssh.err then
      notify(ssh.err .. ". Se o SSH já estiver ligado, esta tela não sabe.", vim.log.levels.WARN)
    end
    if r.ssh.on then
      local extra = r.ssh.password and " — ACEITA SENHA (risco alto)"
        or r.ssh.password == false and " — só com chave"
        or " — não deu para ver se aceita senha"
      if r.ssh.port and r.ssh.port ~= 22 then
        extra = (" na porta %d"):format(r.ssh.port) .. extra
      end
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
          require("custom.servidores.este_pc.chaves_ssh").open()
        elseif choice == "Autorizar a chave de outro aparelho" and not O.is_win then
          M.ask_key(function(key)
            if key then
              Receber.plan(key, function(p)
                Receber.authorize_key(key, p.manter) -- só o arquivo: o SSH já está ligado
              end)
            end
          end)
        elseif choice == "Endurecer (só chave, sem root)" or choice == "Autorizar a chave de outro aparelho" then
          build_script({ ligado = true }, function(script, admin)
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
      "> **De outra rede, ou numa rede que bloqueia/isola** (faculdade, empresa,",
      "> Wi-Fi público): depois de ligar, abra `<leader>kh` de novo → **Acesso de",
      "> outra rede**. Lá há vários caminhos, ordenados por quanto bloqueio cada um",
      "> fura — do **Tailscale** (passa em quase tudo) ao **serviço oculto Tor**",
      "> (fura o mais pesado). A própria tela explica qual usar. Para algo que fique",
      "> sempre no ar com domínio, prefira uma VPS (`<leader>kw`).",
    })
    build_script({}, function(script, admin)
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
