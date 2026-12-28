# Error raised when a nested dot-separated tree variable path cannot be found
# in the provided variables hash.
#
# @example Handling a missing tree variable
#   begin
#     CurlyBracketParser.send(:_extract_tree_variable, { a: {} }, 'a.missing')
#   rescue TreeVariableNotFoundError => e
#     e.message # => "Tree variable not found: 'a.missing'"
#   end
class TreeVariableNotFoundError < StandardError
end
