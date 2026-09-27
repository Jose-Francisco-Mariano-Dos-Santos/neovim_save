-- Templates gráficos de C/C++: cria pelo motor de templates, compila e roda
-- 4 s numa tela virtual. Só dentro do container de tests/graficos.sh.
local H = dofile("/cfg/tests/helpers.lua")
local ok, section = H.ok, H.section
local T = require("custom.projetos.templates")

local TEMPLATES = { "jogo-raylib", "jogo-raylib-raygui", "opengl-glfw", "vulkan-triangulo" }

local function sh(cmd, cwd)
  local r = vim.system({ "bash", "-c", cmd }, { text = true, cwd = cwd }):wait(900000)
  return r.code, (r.stdout or "") .. (r.stderr or "")
end

local function tail(s, n)
  local ls = vim.split(vim.trim(s), "\n")
  return table.concat(vim.list_slice(ls, math.max(1, #ls - (n or 15))), "\n      ")
end

for _, name in ipairs(TEMPLATES) do
  if vim.env.SO_UM == "" or vim.env.SO_UM == nil or vim.env.SO_UM == name then
    section(name)
    local path = "/cfg/templates/cpp/" .. name .. ".tree"
    if vim.uv.fs_stat(path) then
      local base = H.tmp .. "/" .. name
      vim.fn.input = function()
        return "Jogo" -- nome do projeto ({{_ask:Projeto_}})
      end
      T.process_structure(io.open(path):read("*a"), base)
      local dir = base .. "/Jogo"
      ok(vim.uv.fs_stat(dir .. "/CMakeLists.txt"), "projeto criado pelo template")
      local c1, o1 = sh("cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Debug", dir)
      ok(c1 == 0, "cmake configura (baixa as dependências)", tail(o1))
      local c2, o2 = sh("cmake --build build", dir)
      ok(c2 == 0, "compila sem erro", tail(o2))
      if c2 == 0 then
        -- timeout = 124: o programa continuou rodando (sem travar nem fechar com erro)
        local c3, o3 = sh("xvfb-run -a -s '-screen 0 1024x768x24' timeout 4 ./build/Jogo", dir)
        local bad = o3:find("Erro") or o3:find("VUID") or o3:find("Validation Error") or o3:find("Segmentation")
        ok(c3 == 124 and not bad, "roda 4 s numa tela virtual sem erro", "código " .. c3 .. "\n      " .. tail(o3))
        local warn = select(2, o2:gsub("warning:", ""))
        ok(warn == 0, "compila sem avisos (-Wall -Wextra)", tail(o2, 30))
      end
    else
      ok(false, "template existe", path)
    end
  end
end

io.stdout:write(("\n%d ok, %d falha(s)\n"):format(H.pass, H.fail))
os.exit(H.fail > 0 and 1 or 0)
