# Error raised when variable references form a cycle (for example `a -> "{{a}}"`
# or `a -> "{{b}}"` with `b -> "{{a}}"`).
#
# @example Handling a circular reference
#   begin
#     CurlyBracketParser.parse('{{a}}', { a: '{{a}}' })
#   rescue CircularReferenceError => e
#     e.message # => "Circular reference: {{a}}"
#   end
class CircularReferenceError < StandardError
end
