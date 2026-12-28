# Error raised when `CurlyBracketParser.process_default_var` is called with a
# name that is not a registered default variable.
#
# @example Handling an invalid default variable
#   begin
#     CurlyBracketParser.process_default_var('unknown_var')
#   rescue InvalidVariableError => e
#     e.message # => "Invalid default variable 'unknown_var'. Valid registered default variables are: ..."
#   end
class InvalidVariableError < StandardError
end
