# Error raised when `unresolved_vars: :raise` (the default) is active and one
# or more placeholders remain unresolved after parsing.
#
# @example Handling unresolved variables
#   begin
#     CurlyBracketParser.parse('Hello {{missing}}', {})
#   rescue UnresolvedVariablesError => e
#     e.message # => "There are unresolved variables in the given string: [\"{{missing}}\"]"
#   end
class UnresolvedVariablesError < StandardError
end
