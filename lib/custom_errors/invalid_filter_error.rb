# Error raised when `CurlyBracketParser.process_filter` is called with an
# unknown filter name.
#
# @example Handling an invalid filter
#   begin
#     CurlyBracketParser.process_filter('unknown_filter', 'hello')
#   rescue InvalidFilterError => e
#     e.message # => "Invalid filter 'unknown_filter'. Valid filters are: ..."
#   end
class InvalidFilterError < StandardError
end
