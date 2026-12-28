------------------------------------------------------------------
-- CÓDIGO · DOCKER (local): gestão de containers deste PC fora do Kubernetes —
-- Compose (up/down/logs/ps/build), build de um Dockerfile e limpeza (prune).
-- O painel de containers em si (logs, start/stop/remover) fica em
-- custom/servidores/servicos.lua (docker); aqui ficam as ações de projeto.
-- Atalhos em <leader>kd* (lua/plugins/kubernetes.lua).
------------------------------------------------------------------
local M = {}
local ui = require("custom.base.avisos_e_perguntas")
local notify = ui.notifier("Docker")

local function runner()
  return require("custom.codigo.executar_projeto")
end

-- `docker compose` (plugin novo) ou `docker-compose` (antigo), o que existir
local function compose_cmd()
  if vim.fn.executable("docker") == 1 then
    -- o plugin "compose" vem junto do docker moderno; testa rápido
    vim.fn.system({ "docker", "compose", "version" })
    if vim.v.shell_error == 0 then
      return "docker compose"
    end
  end
  if vim.fn.executable("docker-compose") == 1 then
    return "docker-compose"
  end
end

--- pasta do compose mais próxima (acima do arquivo atual). Com o foco no terminal
--- ou no explorer, volta antes para o código: o "arquivo atual" é o dele
local function compose_root()
  runner().focus_code()
  return vim.fs.root(0, { "compose.yaml", "compose.yml", "docker-compose.yml", "docker-compose.yaml" })
end

function M.compose()
  local root = compose_root()
  if not root then
    return notify("Nenhum compose.yaml/docker-compose.yml acima deste arquivo", vim.log.levels.WARN)
  end
  local cc = compose_cmd()
  if not cc then
    return notify("Docker Compose não encontrado (instale o docker com o plugin compose)", vim.log.levels.ERROR)
  end
  local actions = {
    { "up", "Subir em segundo plano (up -d)", cc .. " up -d" },
    { "upbuild", "Subir reconstruindo (up -d --build)", cc .. " up -d --build" },
    { "down", "Derrubar (down)", cc .. " down" },
    { "logs", "Logs ao vivo (logs -f)", cc .. " logs -f --tail=100" },
    { "ps", "Status (ps)", cc .. " ps" },
    { "restart", "Reiniciar (restart)", cc .. " restart" },
    { "build", "Só construir (build)", cc .. " build" },
  }
  ui.select(actions, "Compose em " .. vim.fn.fnamemodify(root, ":~"), function(a)
    return a[2]
  end, function(a)
    runner().exec(a[3], root, { own = "docker" })
  end)
end

function M.build()
  runner().focus_code()
  local root = vim.fs.root(0, "Dockerfile") or vim.fn.getcwd()
  if vim.fn.filereadable(root .. "/Dockerfile") == 0 then
    return notify("Nenhum Dockerfile em " .. vim.fn.fnamemodify(root, ":~"), vim.log.levels.WARN)
  end
  local default = "meu-app:latest"
  ui.input("Nome:tag da imagem: ", default, function(tag)
    if tag == "" then
      return
    end
    runner().exec(("docker build -t %s ."):format(vim.fn.shellescape(tag)), root, { own = "docker" })
  end)
end

--- imagens locais: o painel kdd é só de containers; aqui lista e remove imagens
function M.images()
  if vim.fn.executable("docker") == 0 then
    return notify("Docker não encontrado neste PC", vim.log.levels.ERROR)
  end
  local fmt = "{{.Repository}}:{{.Tag}}\t{{.ID}}\t{{.Size}}"
  vim.system(
    { "docker", "images", "--format", fmt },
    { text = true },
    vim.schedule_wrap(function(res)
      if res.code ~= 0 then
        return notify("docker images: " .. (res.stderr or ""), vim.log.levels.ERROR)
      end
      local list = {}
      for line in (res.stdout or ""):gmatch("[^\n]+") do
        local name, id, size = line:match("^(.-)\t(.-)\t(.*)$")
        if id then
          list[#list + 1] = { name = name, id = id, size = size }
        end
      end
      if #list == 0 then
        return notify("Nenhuma imagem local")
      end
      ui.select(list, "Imagens Docker (" .. #list .. ")", function(c)
        return ("%-40s %-14s %s"):format(c.name, c.id, c.size)
      end, function(c)
        ui.select(
          {
            { "rm", "Remover (rmi)", ("docker rmi %s"):format(c.id) },
            { "rmf", "Remover forçado (rmi -f)", ("docker rmi -f %s"):format(c.id) },
            { "id", "Copiar ID", nil },
          },
          c.name,
          function(a)
            return a[2]
          end,
          function(a)
            if a[1] == "id" then
              vim.fn.setreg("+", c.id)
              return notify("Copiado: " .. c.id)
            end
            require("custom.servidores.executar_com_previa").confirm_run(nil, "Docker " .. a[1], a[3], function(code)
              if code == 0 then
                notify("Removida: " .. c.name)
              end
            end)
          end
        )
      end)
    end)
  )
end

function M.prune()
  local function menu(reclaimable)
    ui.select(
      {
        {
          "safe",
          "Limpar o que não está em uso (prune -f)",
          "docker system prune -f",
          "Isso remove containers parados, redes sem uso e imagens sem nome.",
        },
        {
          "volumes",
          "Limpar também volumes órfãos (prune -f --volumes)",
          "docker system prune -f --volumes",
          "Isso remove containers parados, redes sem uso, imagens sem nome e os VOLUMES sem container, com os dados deles"
            .. " (Docker 23 ou mais novo: só os sem nome; em versões antigas, também os com nome, como o de um banco parado).",
        },
        {
          "all",
          "Limpar TUDO que não está em uso, inclusive imagens (prune -af)",
          "docker system prune -af",
          "Isso remove containers parados, redes sem uso e TODAS as imagens sem container (terão de ser baixadas ou construídas de novo).",
        },
      },
      "Liberar espaço do Docker" .. (reclaimable and (" · recuperável: " .. reclaimable) or ""),
      function(x)
        return x[2]
      end,
      function(x)
        ui.ask_yes(x[4] .. " Continuar?", function()
          require("custom.servidores.executar_com_previa").confirm_run(nil, "Docker prune", x[3], function(code)
            if code == 0 then
              notify("Limpeza concluída")
            end
          end)
        end, true)
      end
    )
  end
  -- mostra antes quanto dá para recuperar (docker system df) — sem isso o usuário
  -- limpa às cegas. Se o df falhar, segue sem o número.
  vim.system(
    { "docker", "system", "df", "--format", "{{.Type}}: {{.Reclaimable}}" },
    { text = true },
    vim.schedule_wrap(function(res)
      local parts = {}
      for l in (res.stdout or ""):gmatch("[^\n]+") do
        parts[#parts + 1] = vim.trim(l)
      end
      menu(#parts > 0 and table.concat(parts, " · ") or nil)
    end)
  )
end

return M
