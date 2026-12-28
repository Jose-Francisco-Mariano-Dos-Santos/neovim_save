------------------------------------------------------------------
-- PROJETOS · BUSCA: pré-filtro do buscar-e-substituir (<leader>sr,
-- lua/plugins/editor.lua). A busca usa a regex do Vim, arquivo por arquivo; em
-- projeto grande isso trava. O pré-filtro acha um trecho LITERAL que toda linha
-- casada tem de conter e pede ao rg só os arquivos com esse trecho.
--
-- Regra de ouro: na dúvida devolve nil (lê todos os arquivos). Um pré-filtro
-- errado ESCONDE resultados e o :cdo s/// deixa ocorrências sem trocar.
------------------------------------------------------------------
local M = {}

-- "\x" que casa exatamente UM caractere ou uma posição: só separa os trechos
-- (\< \> limites de palavra; \d \w \s... classes; \. \/ \\ \* \[ \] \~ \^ \$ literais)
local SAFE_ESCAPE = {}
for c in ("<>dDwWsSaAlLuUxXhH.\\/*[]~^$"):gmatch(".") do
  SAFE_ESCAPE[c] = true
end

--- O trecho literal mais longo (3+ letras/dígitos/_) que TODA linha casada pela
--- regex do Vim contém, ou nil quando não dá para garantir:
---   alternativa   foo\|bar            (a linha pode ter só um dos lados)
---   quantificador colour*  \=  \?  \{  \+   (a letra anterior pode faltar)
---   classe        [abc]               (as letras de dentro não são texto)
---   maiúsculas    \c                  (o rg --fixed-strings diferencia)
---   modo          \v \m \M \V         (muda o que é especial)
---   grupos e o resto (\( \) \& \@ \% \z \_ ~): fora, por segurança
---@param pattern string
---@return string?
function M.literal_seed(pattern)
  -- uma barra solta no fim é regex inválida/ambígua: não arrisca
  if pattern:gsub("\\.", ""):find("\\", 1, true) then
    return nil
  end
  for esc in pattern:gmatch("\\(.)") do
    if not SAFE_ESCAPE[esc] then
      return nil
    end
  end
  local plain = pattern:gsub("\\.", "\1")
  if plain:find("[%[%*~]") then
    return nil
  end
  local best = ""
  for piece in plain:gmatch("[%w_]+") do
    if #piece > #best then
      best = piece
    end
  end
  return #best >= 3 and best or nil
end

--- texto novo → lado direito do :s///. "&" e "~" são texto (no Vim virariam o trecho
--- encontrado e a troca anterior); o que já vem com "\" fica: \1, \r, \u, \& …
function M.escape_replace(text)
  local out, i = {}, 1
  while i <= #text do
    local c = text:sub(i, i)
    if c == "\\" and i < #text then
      out[#out + 1] = text:sub(i, i + 1)
      i = i + 1
    elseif c == "&" or c == "~" or c == "/" then
      out[#out + 1] = "\\" .. c
    else
      out[#out + 1] = c
    end
    i = i + 1
  end
  return table.concat(out)
end

return M
