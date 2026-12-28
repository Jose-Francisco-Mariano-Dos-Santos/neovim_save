------------------------------------------------------------------
-- SEGURANÇA · VARREDURA: o que está aberto neste PC POR FORA do Neovim
-- (apps em 0.0.0.0, containers publicados, SSH do sistema), com a idade.
------------------------------------------------------------------
local M = {}
local O = require("custom.base.sistema_operacional") -- Linux / macOS / Windows
local Sistema = require("custom.servidores.este_pc.servidor_ssh")

---------------------------------------------------------------
-- Varredura deste PC (o que está aberto por fora do Neovim)
---------------------------------------------------------------
local SYSTEM_PROCS = {
  ["systemd-resolve"] = true,
  cupsd = true,
  ["cups-browsed"] = true,
  containerd = true,
  ["avahi-daemon"] = true,
  dnsmasq = true,
  systemd = true,
  sshd = true,
  ["kdeconnectd"] = true,
  ["docker-proxy"] = true,
  dockerd = true,
  -- macOS / Windows
  rapportd = true,
  ControlCenter = true,
  launchd = true,
  mDNSResponder = true,
  sharingd = true,
  System = true,
  svchost = true,
  lsass = true,
  wininit = true,
  services = true,
  spoolsv = true,
}

--- cb({ports, containers, ssh}) — tudo assíncrono
function M.scan(cb)
  local out, pending = { ports = {}, containers = {}, ssh = nil }, 3
  local function done()
    pending = pending - 1
    if pending == 0 then
      cb(out)
    end
  end
  -- portas abertas na rede por programas do usuário (+ há quanto tempo)
  O.listening_ports(function(all)
    local list = {}
    for _, e in ipairs(all) do
      -- "nvim" = compartilhamentos/Live Server do próprio Neovim (já aparecem acima)
      if
        e.proto == "tcp"
        and e.exp ~= "local"
        and e.port >= 1024
        and e.proc
        and e.proc ~= "nvim"
        and not SYSTEM_PROCS[e.proc]
      then
        list[#list + 1] = e
      end
    end
    local pids = {}
    for _, e in ipairs(list) do
      pids[#pids + 1] = e.pid
    end
    O.process_ages(pids, function(age)
      for _, e in ipairs(list) do
        e.age = age[e.pid]
        out.ports[#out.ports + 1] = e
      end
      done()
    end)
  end)
  -- containers deste PC com porta publicada na rede (sem shell: igual nos três sistemas)
  local ok_docker = pcall(
    vim.system,
    { "docker", "ps", "--format", "{{.Names}}\t{{.RunningFor}}\t{{.Ports}}" },
    { text = true },
    vim.schedule_wrap(function(res)
      if res.code == 0 then
        for line in (res.stdout or ""):gmatch("[^\r\n]+") do
          local name, age, ports = line:match("^([^\t]+)\t([^\t]*)\t?(.*)$")
          if name then
            local public = ports:find("0%.0%.0%.0:") or ports:find(":::")
            out.containers[#out.containers + 1] = { name = name, age = age, ports = ports, public = public ~= nil }
          end
        end
      end
      done()
    end)
  )
  if not ok_docker then
    done() -- sem docker neste PC
  end
  -- SSH deste PC: ligado? aceita senha?
  Sistema.ssh_server_status(function(ssh)
    out.ssh = ssh
    done()
  end)
end

--- nível de risco de cada coisa encontrada
function M.risk_of_ssh(ssh)
  return ssh.password and "alto" or "medio"
end

return M
