------------------------------------------------------------------
-- ESTE PC (<leader>kh): deixar outro aparelho da REDE LOCAL entrar neste PC
-- por SSH — só com chave, sem root, com prazo. Ligar/desligar/endurecer.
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
local function ask_key(cb)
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
      vim.ui.input({ prompt = "Chave pública (conteúdo do .pub): " }, function(text)
        if not text or vim.trim(text) == "" then
          return
        end
        local key, why = Sistema.parse_pubkey(text)
        if not key then
          return notify("Chave recusada: " .. why, vim.log.levels.WARN)
        end
        Receber.confirm_key(key, nil, cb)
      end)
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
  local D = require("custom.deploy")
  if vim.env.SSH_CONNECTION then
    notify("Você está conectado por SSH agora: desligar derruba esta sessão", vim.log.levels.WARN)
  end
  local script, admin = Sistema.ssh_disable_script()
  D.confirm_run(nil, "Desligar SSH deste PC", script, function(code)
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

--- <leader>kh: ligar/desligar o acesso SSH a este PC
function M.local_ssh()
  local D = require("custom.deploy")
  Varredura.scan(function(r)
    if r.ssh and r.ssh.on then
      local extra = r.ssh.password and " — ACEITA SENHA (risco alto)" or " — só com chave"
      return vim.ui.select({
        "Desligar SSH deste PC",
        "Endurecer (só chave, sem root)",
        "Autorizar a chave de outro aparelho",
        "Chaves autorizadas (ver, adicionar, remover)",
        "Manter como está",
      }, {
        prompt = "SSH deste PC está LIGADO" .. extra,
      }, function(choice)
        if choice == "Desligar SSH deste PC" then
          M.ssh_disable()
        elseif choice == "Chaves autorizadas (ver, adicionar, remover)" then
          require("custom.servidores.este_pc.chaves").open()
        elseif choice == "Autorizar a chave de outro aparelho" and not O.is_win then
          ask_key(function(key)
            if key then
              Receber.authorize_key(key) -- só o arquivo: o SSH já está ligado
            end
          end)
        elseif choice == "Endurecer (só chave, sem root)" or choice == "Autorizar a chave de outro aparelho" then
          ask_key(function(key)
            local script, admin = Sistema.ssh_enable_script(key_for_script(key), user(), lan_ip())
            D.confirm_run(nil, "SSH deste PC", script, nil, nil, { admin = admin })
          end)
        end
      end)
    end
    D.explain("SSH deste PC", {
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
      "> Pela internet (fora da sua rede) **não** é recomendado abrir o SSH do PC de casa:",
      "> use uma VPS (`<leader>kw`) ou compartilhe só uma pasta/app (`<leader>ke`).",
    })
    ask_key(function(key)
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
          D.confirm_run(nil, "Ligar SSH deste PC", script, function(code)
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
