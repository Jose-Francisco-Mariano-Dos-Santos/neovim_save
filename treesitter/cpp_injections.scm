; Override enxuto das injeções de C++ (substitui a do nvim-treesitter por completo).
; Motivo: compilar a query original custa ~180ms na 1ª abertura de um .cpp;
; esta versão custa ~50ms.
; Removido em relação ao original: injeção de "printf" (realce de %d, %s... em
; printf/sprintf/snprintf...) e "re2c". Para restaurar, apague este arquivo e lua/plugins/treesitter.lua.

((preproc_arg) @injection.content
  (#set! injection.self))

((comment) @injection.content
  (#set! injection.language "comment"))

((comment) @injection.content
  (#lua-match? @injection.content "/[*/][!*/]<?[^a-zA-Z]")
  (#set! injection.language "doxygen"))

(raw_string_literal
  delimiter: (raw_string_delimiter) @injection.language
  (raw_string_content) @injection.content)
