# Error raised when a string is not a valid dot-separated tree variable path
# (for example `'no_dots'`, `'.leading'`, `'trailing.'`, or `'a..b'`).
#
# @example Handling an invalid tree variable string
#   begin
#     CurlyBracketParser.send(:_tree_variable_string?, 'invalid..path', raise_on_false: true)
#   rescue InvalidTreeVariableStringError => e
#     e.message # => "invalid..path"
#   end
class InvalidTreeVariableStringError < StandardError
end
