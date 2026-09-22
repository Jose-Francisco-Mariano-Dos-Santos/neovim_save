; Caminho do print-debug do refactoring.nvim para Go (o plugin não traz esta query)
(if_statement
  (#set! text if)) @debug_path_segment

(for_statement
  (#set! text for)) @debug_path_segment

(expression_switch_statement
  (#set! text switch)) @debug_path_segment

(function_declaration
  name: (identifier) @_name
  (#set! text @_name)) @debug_path_segment

(method_declaration
  name: (field_identifier) @_name
  (#set! text @_name)) @debug_path_segment
