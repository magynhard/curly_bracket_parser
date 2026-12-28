# Error raised when attempting to register a filter whose name already exists
# (custom filter or built-in LuckyCase filter) without `overwrite: true` or
# `raise_on_exist: false`.
#
# @example Handling a duplicate filter registration
#   begin
#     CurlyBracketParser.register_filter('snake_case') { |v| v }
#   rescue FilterAlreadyRegisteredError => e
#     e.message # => "The given filter name 'snake_case' is already registered"
#   end
class FilterAlreadyRegisteredError < StandardError
end
