# Error raised when attempting to register a default variable that already
# exists without `overwrite: true` (or `#register_default_var!`).
#
# @example Handling a duplicate default variable
#   CurlyBracketParser.register_default_var('env') { 'prod' }
#   begin
#     CurlyBracketParser.register_default_var('env') { 'dev' }
#   rescue VariableAlreadyRegisteredError => e
#     e.message # => "The given variable name 'env' is already registered. If you want to override that variable explicitly, call #register_default_var! instead!"
#   end
class VariableAlreadyRegisteredError < StandardError
end
