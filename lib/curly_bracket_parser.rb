require 'set'
require 'lucky_case'

require 'curly_bracket_parser/version'
require_relative 'custom_errors/circular_reference_error'
require_relative 'custom_errors/filter_already_registered_error'
require_relative 'custom_errors/invalid_filter_error'
require_relative 'custom_errors/invalid_tree_variable_string_error'
require_relative 'custom_errors/invalid_variable_error'
require_relative 'custom_errors/tree_variable_not_found_error'
require_relative 'custom_errors/unresolved_variables_error'
require_relative 'custom_errors/variable_already_registered_error'

#
# CurlyBracketParser
#
# Parse variables with curly brackets within templates/strings or files.
# Supports variable trees (`{{user.name}}`), embedded literals, default variables,
# and built-in (LuckyCase) or custom filters.
#
module CurlyBracketParser
  # Matches `{{variable_name|optional_filter}}` in linear time on all Ruby versions.
  VARIABLE_DECODER_REGEX = /\{\{([^{}\|]*)(?:\|([^{}\|]*))?\}\}/

  # Matches any raw `{{...}}` placeholder without nested braces.
  VARIABLE_REGEX = /\{\{[^{}]*\}\}/

  # Single anchored placeholder decoder used during parsing and `:replace`.
  SINGLE_VARIABLE_DECODER_REGEX = /\A\{\{([^{}\|]*)(?:\|([^{}\|]*))?\}\}\z/m

  # Valid default filter names provided by `LuckyCase`.
  VALID_DEFAULT_FILTERS = LuckyCase::CASES.keys.map(&:to_s).freeze

  @registered_filters = {}
  @registered_default_vars = {}

  #----------------------------------------------------------------------------------------------------

  # Parse the given string and replace all resolvable placeholders with their values.
  #
  # Nested variables are expanded recursively before any outer filter is applied.
  # Sentinel values `nil`, `Float::NAN`, and positive `Float::INFINITY` render as `""`.
  # Numeric values (`0`, `3`, `7.5`) and `false` preserve their values for custom filters
  # and render as `"0"`, `"3"`, `"7.5"`, and `"false"`.
  #
  # @example Basic replacement
  #   CurlyBracketParser.parse('Hello {{name}}!', { name: 'World' }) # => "Hello World!"
  #
  # @example Built-in LuckyCase filter
  #   CurlyBracketParser.parse('{{item|snake_case}}', { item: 'MegaSuperItem' }) # => "mega_super_item"
  #
  # @example Tree variable
  #   CurlyBracketParser.parse('Hi {{user.name}}', { user: { name: 'Alice' } }) # => "Hi Alice"
  #
  # @example Keeping or replacing unresolved variables
  #   CurlyBracketParser.parse('Hi {{missing}}', {}, unresolved_vars: :keep) # => "Hi {{missing}}"
  #   CurlyBracketParser.parse('Hi {{missing|upper}}', {}, unresolved_vars: :replace, replace_pattern: '##\1:\2##') # => "Hi ##missing:upper##"
  #
  # @param string [String] template string to parse (frozen strings are supported)
  # @param variables [Hash, nil] variable mapping (String or Symbol keys, supports nested Hashes)
  # @param options [Hash, nil] optional positional options hash (never mutated)
  # @param unresolved_vars [Symbol, nil] `:raise` (default), `:keep`, or `:replace`
  # @param replace_pattern [String, nil] replacement pattern for `:replace` (`\1` = var name, `\2` = filter name)
  # @return [String] parsed string
  # @raise [TypeError] if `string` is not a `String`
  # @raise [ArgumentError] if `unresolved_vars` is not `:raise`, `:keep`, or `:replace`
  # @raise [CircularReferenceError] if variable references form a cycle
  # @raise [UnresolvedVariablesError] if `unresolved_vars` is `:raise` and placeholders remain unresolved
  def self.parse(string, variables = {}, options = nil, unresolved_vars: nil, replace_pattern: nil)
    unless string.is_a?(String)
      raise TypeError, "Given parameter 'string' must be of type String, got #{string.class.name}"
    end

    opts = { unresolved_vars: :raise, replace_pattern: '##\1##' }
    if options.is_a?(Hash)
      options.each do |key, val|
        opts[key] = val unless val.nil?
      end
    end
    opts[:unresolved_vars] = unresolved_vars unless unresolved_vars.nil?
    opts[:replace_pattern] = replace_pattern unless replace_pattern.nil?

    unless %i[raise keep replace].include?(opts[:unresolved_vars])
      raise ArgumentError, "Invalid unresolved_vars option: #{opts[:unresolved_vars].inspect}. Valid options are :raise, :keep, :replace."
    end

    return string.dup unless any_variable_included?(string)

    result_string = _parse_recursive(string.dup, variables || {}, opts, Set.new)

    case opts[:unresolved_vars]
    when :raise
      if any_variable_included?(result_string)
        raise UnresolvedVariablesError, "There are unresolved variables in the given string: #{variables(result_string)}"
      end
    when :replace
      result_string = result_string.gsub(VARIABLE_REGEX) do |match|
        dm = SINGLE_VARIABLE_DECODER_REGEX.match(match)
        if dm
          var_name = dm[1].strip
          filter_name = (dm[2] || '').strip
          opts[:replace_pattern].gsub(/\\[12]/) { |tok| tok == '\1' ? var_name : filter_name }
        else
          match
        end
      end
    end

    result_string
  end

  #----------------------------------------------------------------------------------------------------

  # Parse the content of the file at `path` with `.parse` and return the result.
  # The original file remains unmodified.
  #
  # @example Parsing a template file
  #   CurlyBracketParser.parse_file('template.html', { title: 'WelcomeAtHome' }) # => "<h1>Welcome at home</h1>"
  #
  # @param path [String, Pathname] path to the template file
  # @param variables [Hash, nil] variable mapping
  # @param options [Hash, nil] optional positional options hash
  # @param unresolved_vars [Symbol, nil] `:raise` (default), `:keep`, or `:replace`
  # @param replace_pattern [String, nil] replacement pattern for `:replace` (`\1` = var name, `\2` = filter name)
  # @return [String] parsed file content
  # @raise [UnresolvedVariablesError] if `unresolved_vars` is `:raise` and placeholders remain unresolved
  def self.parse_file(path, variables = {}, options = nil, unresolved_vars: nil, replace_pattern: nil)
    file_content = File.read(path)
    parse(file_content, variables, options, unresolved_vars: unresolved_vars, replace_pattern: replace_pattern)
  end

  # Parse the content of the file at `path` with `.parse`, overwrite the file,
  # and return the parsed result.
  #
  # @example Parsing and overwriting a template file
  #   CurlyBracketParser.parse_file!('template.html', { title: 'WelcomeAtHome' }) # => "<h1>Welcome at home</h1>"
  #
  # @param path [String, Pathname] path to the template file
  # @param variables [Hash, nil] variable mapping
  # @param options [Hash, nil] optional positional options hash
  # @param unresolved_vars [Symbol, nil] `:raise` (default), `:keep`, or `:replace`
  # @param replace_pattern [String, nil] replacement pattern for `:replace` (`\1` = var name, `\2` = filter name)
  # @return [String] parsed file content written back to `path`
  # @raise [UnresolvedVariablesError] if `unresolved_vars` is `:raise` and placeholders remain unresolved
  def self.parse_file!(path, variables = {}, options = nil, unresolved_vars: nil, replace_pattern: nil)
    parsed_file = parse_file(path, variables, options, unresolved_vars: unresolved_vars, replace_pattern: replace_pattern)
    File.write(path, parsed_file)
    parsed_file
  end

  #----------------------------------------------------------------------------------------------------

  # Register a custom filter block.
  #
  # - By default raises `FilterAlreadyRegisteredError` if `filter` already exists (custom or built-in).
  # - Pass `raise_on_exist: false` for idempotent registration (keeps the existing filter without raising).
  # - Pass `overwrite: true` (or call `.register_filter!`) to replace an existing filter without raising.
  #
  # @example Registering a custom filter
  #   CurlyBracketParser.register_filter('shout') { |v| "#{v.to_s.upcase}!" }
  #   CurlyBracketParser.parse('{{word|shout}}', { word: 'hi' }) # => "HI!"
  #
  # @example Idempotent registration and explicit overwrite
  #   CurlyBracketParser.register_filter('shout', raise_on_exist: false) { |v| v }
  #   CurlyBracketParser.register_filter('shout', overwrite: true) { |v| "#{v}!!!" }
  #
  # @param filter [String, Symbol] filter name used in templates (e.g. `{{var|filter}}`)
  # @param raise_on_exist [Boolean] raise `FilterAlreadyRegisteredError` if filter already exists (ignored when `overwrite: true`)
  # @param overwrite [Boolean] overwrite an existing filter without raising
  # @yield [value] transformation block called with the resolved variable value
  # @return [Proc, nil] the stored block, or `nil` when skipped via `raise_on_exist: false`
  # @raise [ArgumentError] if no block is given
  # @raise [FilterAlreadyRegisteredError] if filter already exists and neither `overwrite: true` nor `raise_on_exist: false` is set
  def self.register_filter(filter, raise_on_exist: true, overwrite: false, &block)
    raise ArgumentError, 'A filter block is required' unless block_given?

    filter_str = filter.to_s
    if valid_filter?(filter_str)
      if overwrite
        @registered_filters[filter_str] = block
      elsif raise_on_exist
        raise FilterAlreadyRegisteredError, "The given filter name '#{filter_str}' is already registered"
      end
    else
      @registered_filters[filter_str] = block
    end
  end

  # Register a custom filter, explicitly overwriting any existing filter with the same name.
  #
  # @example Overwriting a filter
  #   CurlyBracketParser.register_filter!('shout') { |v| "#{v}!" }
  #
  # @param filter [String, Symbol] filter name
  # @yield [value] transformation block
  # @return [Proc] the stored block
  # @raise [ArgumentError] if no block is given
  def self.register_filter!(filter, &block)
    register_filter(filter, overwrite: true, &block)
  end

  # Unregister / remove a previously registered custom filter.
  #
  # @example Removing a custom filter
  #   CurlyBracketParser.register_filter('temp') { |v| v }
  #   CurlyBracketParser.unregister_filter('temp') # => true
  #   CurlyBracketParser.unregister_filter('temp') # => false
  #
  # @param name [String, Symbol] custom filter name
  # @return [Boolean] `true` if the filter existed and was removed, `false` otherwise
  def self.unregister_filter(name)
    name_str = name.to_s
    if @registered_filters.key?(name_str)
      @registered_filters.delete(name_str)
      true
    else
      false
    end
  end

  #----------------------------------------------------------------------------------------------------

  # Process the given value with the specified filter.
  #
  # Custom filter blocks receive the raw typed `value` (e.g. `Integer`). Built-in
  # LuckyCase filters receive `value.to_s` (returning `""` for empty strings).
  #
  # @example Applying a built-in filter
  #   CurlyBracketParser.process_filter('snake_case', 'HelloWorld') # => "hello_world"
  #
  # @param filter [String, Symbol] filter name
  # @param value [Object] value to transform
  # @return [Object] transformed value
  # @raise [InvalidFilterError] if `filter` is not registered or built-in
  def self.process_filter(filter, value)
    filter_str = filter.to_s
    if @registered_filters.key?(filter_str)
      @registered_filters[filter_str].call(value)
    elsif VALID_DEFAULT_FILTERS.include?(filter_str.downcase) && LuckyCase.valid_case_type?(filter_str.downcase)
      str = value.to_s
      return '' if str.empty?

      LuckyCase.convert_case(str, filter_str.downcase)
    else
      message = "Invalid filter '#{filter_str}'. Valid filters are: #{valid_filters.join(' ')}"
      raise InvalidFilterError, message
    end
  end

  #----------------------------------------------------------------------------------------------------

  # Retrieve a deduplicated array of all valid filter names (built-in LuckyCase and custom).
  #
  # @example Listing valid filters
  #   CurlyBracketParser.valid_filters.include?('snake_case') # => true
  #
  # @return [Array<String>] valid filter names
  def self.valid_filters
    (VALID_DEFAULT_FILTERS + @registered_filters.keys).uniq
  end

  #----------------------------------------------------------------------------------------------------

  # Check if a given filter name is valid (custom filter or case-insensitive LuckyCase filter).
  #
  # @example Checking filter names
  #   CurlyBracketParser.valid_filter?('snake_case') # => true
  #   CurlyBracketParser.valid_filter?(:Snake_Case)  # => true
  #   CurlyBracketParser.valid_filter?('unknown')    # => false
  #
  # @param name [String, Symbol] filter name
  # @return [Boolean]
  def self.valid_filter?(name)
    name_str = name.to_s
    @registered_filters.key?(name_str) || VALID_DEFAULT_FILTERS.include?(name_str.downcase)
  end

  #----------------------------------------------------------------------------------------------------

  # Register a default variable whose block is evaluated when not overridden in `variables`.
  #
  # @example Registering a default variable
  #   CurlyBracketParser.register_default_var('app_version') { '1.0.0' }
  #   CurlyBracketParser.parse('v{{app_version}}') # => "v1.0.0"
  #
  # @example Explicitly overwriting a default variable
  #   CurlyBracketParser.register_default_var('app_version', overwrite: true) { '2.0.0' }
  #
  # @param name [String, Symbol] name of the default variable
  # @param overwrite [Boolean] overwrite an existing default variable without raising
  # @yield block returning the variable value
  # @return [Proc] the stored block
  # @raise [ArgumentError] if no block is given
  # @raise [VariableAlreadyRegisteredError] if variable already exists and `overwrite` is `false`
  def self.register_default_var(name, overwrite: false, &block)
    raise ArgumentError, 'A default variable block is required' unless block_given?

    name_str = name.to_s
    if registered_default_var?(name_str) && !overwrite
      raise VariableAlreadyRegisteredError, "The given variable name '#{name_str}' is already registered. If you want to override that variable explicitly, call #register_default_var! instead!"
    end

    @registered_default_vars[name_str] = block
  end

  # Register a default variable, explicitly overwriting any existing one with the same name.
  #
  # @example Overwriting a default variable
  #   CurlyBracketParser.register_default_var!('env') { 'staging' }
  #
  # @param name [String, Symbol] name of the default variable
  # @yield block returning the variable value
  # @return [Proc] the stored block
  # @raise [ArgumentError] if no block is given
  def self.register_default_var!(name, &block)
    register_default_var(name, overwrite: true, &block)
  end

  #----------------------------------------------------------------------------------------------------

  # Evaluate and return the value of a registered default variable.
  #
  # @example Evaluating a default variable
  #   CurlyBracketParser.register_default_var('greeting') { 'hello' }
  #   CurlyBracketParser.process_default_var('greeting') # => "hello"
  #
  # @param name [String, Symbol] name of the registered default variable
  # @return [Object] value returned by the registered block
  # @raise [InvalidVariableError] if `name` is not registered
  def self.process_default_var(name)
    name_str = name.to_s
    if @registered_default_vars.key?(name_str)
      @registered_default_vars[name_str].call
    else
      message = "Invalid default variable '#{name_str}'. Valid registered default variables are: #{registered_default_vars.join(' ')}"
      raise InvalidVariableError, message
    end
  end

  #----------------------------------------------------------------------------------------------------

  # Unregister / remove an existing default variable.
  #
  # @example Removing a default variable
  #   CurlyBracketParser.register_default_var('temp') { 'val' }
  #   CurlyBracketParser.unregister_default_var('temp') # => true
  #   CurlyBracketParser.unregister_default_var('temp') # => false
  #
  # @param name [String, Symbol] name of the variable
  # @return [Boolean] `true` if the variable existed and was removed, `false` otherwise
  def self.unregister_default_var(name)
    name_str = name.to_s
    if @registered_default_vars.key?(name_str)
      @registered_default_vars.delete(name_str)
      true
    else
      false
    end
  end

  #----------------------------------------------------------------------------------------------------

  # Return an array of registered default variable names.
  #
  # @example Listing registered default variables
  #   CurlyBracketParser.register_default_var('env') { 'prod' }
  #   CurlyBracketParser.registered_default_vars # => ["env"]
  #
  # @return [Array<String>]
  def self.registered_default_vars
    @registered_default_vars.keys.dup
  end

  #----------------------------------------------------------------------------------------------------

  # Check if the given variable name is a registered default variable.
  #
  # @example Checking registration
  #   CurlyBracketParser.register_default_var('env') { 'prod' }
  #   CurlyBracketParser.registered_default_var?(:env)  # => true
  #   CurlyBracketParser.registered_default_var?('env') # => true
  #
  # @param name [String, Symbol] name of the variable
  # @return [Boolean]
  def self.registered_default_var?(name)
    @registered_default_vars.key?(name.to_s)
  end

  #----------------------------------------------------------------------------------------------------

  # Decode the first variable placeholder in `variable` into `{ name:, filter: }`.
  #
  # @example Decoding a variable token
  #   CurlyBracketParser.decode_variable('{{var_name|filter_name}}') # => { name: "var_name", filter: "filter_name" }
  #   CurlyBracketParser.decode_variable('plain text')               # => nil
  #
  # @param variable [String] variable token string to decode
  # @return [Hash{Symbol => String, nil}, nil] decoded `{ name:, filter: }` hash, or `nil` if none matched
  def self.decode_variable(variable)
    decoded_variables(variable).first
  end

  #----------------------------------------------------------------------------------------------------

  # Scan `string` for placeholders matching `{{var|optional_filter}}`.
  #
  # @example Decoding all placeholders in a string
  #   CurlyBracketParser.decoded_variables('The {{my_var|my_filter}} is here')
  #   # => [{ name: "my_var", filter: "my_filter" }]
  #
  # @param string [String] string to scan
  # @return [Array<Hash{Symbol => String, nil}>] array of `{ name:, filter: }` hashes
  def self.decoded_variables(string)
    string.scan(VARIABLE_DECODER_REGEX).map do |name_part, filter_part|
      filter = (filter_part || '').strip
      { name: name_part.strip, filter: filter.empty? ? nil : filter }
    end
  end

  #----------------------------------------------------------------------------------------------------

  # Scan `string` for raw variable placeholders matching `{{...}}`.
  #
  # @example Extracting raw placeholders
  #   CurlyBracketParser.variables('Hello {{name|pascal_case}} and {{age}}')
  #   # => ["{{name|pascal_case}}", "{{age}}"]
  #
  # @param string [String] string to scan
  # @return [Array<String>] raw variable placeholder strings
  def self.variables(string)
    string.scan(VARIABLE_REGEX)
  end

  #----------------------------------------------------------------------------------------------------

  # Check if any variable placeholder is included in `string`.
  #
  # @example Checking for placeholders
  #   CurlyBracketParser.any_variable_included?('Hello {{name}}') # => true
  #   CurlyBracketParser.any_variable_included?('Hello world')    # => false
  #
  # @param string [String] string to inspect
  # @return [Boolean]
  def self.any_variable_included?(string)
    VARIABLE_REGEX.match?(string)
  end

  #----------------------------------------------------------------------------------------------------

  # Check if at least one of `variable_names` is included in `string`.
  #
  # @example Checking candidate variable names
  #   CurlyBracketParser.includes_one_variable_of(['name', 'id'], 'Hello {{name}}') # => true
  #   CurlyBracketParser.includes_one_variable_of(['age'], 'Hello {{name}}')        # => false
  #
  # @param variable_names [Array<String, Symbol>] candidate variable names
  # @param string [String] string to inspect
  # @return [Boolean]
  def self.includes_one_variable_of(variable_names, string)
    target_names = variable_names.map(&:to_s).to_set
    decoded_variables(string).any? { |dvar| target_names.include?(dvar[:name]) }
  end

  #----------------------------------------------------------------------------------------------------

  # Check if `name` is a valid numeric literal (decimal integer, float, or hex)
  # using strict `\A`/`\z` regex anchors without `eval`.
  #
  # @example Valid and invalid numeric strings
  #   CurlyBracketParser.number_string?('200')     # => true
  #   CurlyBracketParser.number_string?('500_000') # => true
  #   CurlyBracketParser.number_string?('25.75')   # => true
  #   CurlyBracketParser.number_string?('0x1fF')   # => true
  #   CurlyBracketParser.number_string?('3_')      # => false
  #   CurlyBracketParser.number_string?('010')     # => false
  #
  # @param name [Object] candidate string
  # @return [Boolean]
  def self.number_string?(name)
    return false unless name.is_a?(String)

    /\A0[xX][0-9A-Fa-f]+\z/.match?(name) ||
      /\A(?:0|[1-9](?:_?[0-9])*)\z/.match?(name) ||
      /\A(?:0|[1-9](?:_?[0-9])*)\.[0-9](?:_?[0-9])*\z/.match?(name)
  end

  #----------------------------------------------------------------------------------------------------

  # Single-pass recursive parser tracking active variables per branch for cycle detection.
  # Block form of `gsub` eliminates backreference injection (`\&`, `\'`, `\0`, `\1`).
  def self._parse_recursive(str, variables, opts, active_vars)
    return str unless any_variable_included?(str)

    str.gsub(VARIABLE_REGEX) do |match|
      dm = SINGLE_VARIABLE_DECODER_REGEX.match(match)
      next match unless dm

      raw_name = dm[1].strip
      raw_filter = (dm[2] || '').strip
      filter = raw_filter.empty? ? nil : raw_filter
      name = raw_name.empty? ? "''" : raw_name

      value = nil
      resolved = false
      cycle_key = nil

      if name.length >= 2 && ((name.start_with?("'") && name.end_with?("'")) || (name.start_with?('"') && name.end_with?('"')))
        value = name[1...-1]
        resolved = true
      elsif number_string?(name)
        value = _parse_number_literal(name)
        resolved = true
      elsif (flat = _lookup_flat_key(variables, name))[0]
        cycle_key = name
        value = _normalize_empty_value(flat[1])
        resolved = true
      elsif _tree_variable_string?(name) && (tree = _lookup_tree_property(variables, name))[0]
        cycle_key = name
        value = _normalize_empty_value(tree[1])
        resolved = true
      elsif registered_default_var?(name)
        cycle_key = name
        value = _normalize_empty_value(process_default_var(name))
        resolved = true
      end

      next match unless resolved

      if cycle_key
        if active_vars.include?(cycle_key)
          raise CircularReferenceError, "Circular reference: #{match}"
        end

        if value.is_a?(String) && any_variable_included?(value)
          active_vars.add(cycle_key)
          begin
            value = _parse_recursive(value, variables, opts, active_vars)
          ensure
            active_vars.delete(cycle_key)
          end
          if opts[:unresolved_vars] == :raise && any_variable_included?(value)
            raise UnresolvedVariablesError, "There are unresolved variables in the given string: #{variables(value)}"
          end
        end
      end

      value = process_filter(filter, value) if filter
      _normalize_empty_value(value).to_s
    end
  end

  def self._parse_number_literal(name)
    if /\A0[xX]/.match?(name)
      Integer(name, 16)
    elsif name.include?('.')
      Float(name)
    else
      Integer(name, 10)
    end
  end

  def self._normalize_empty_value(value)
    return '' if value.nil?
    return '' if value.is_a?(Float) && (value.nan? || value.infinite? == 1)

    value
  end

  def self._lookup_flat_key(variables, name)
    return [true, variables[name]] if variables.key?(name)

    sym = name.to_sym
    return [true, variables[sym]] if variables.key?(sym)

    [false, nil]
  end

  def self._tree_variable_string?(name, raise_on_false: false)
    is_valid = /\A[^.]+(\.[^.]+)+\z/.match?(name.to_s.strip)
    raise InvalidTreeVariableStringError, name.to_s if !is_valid && raise_on_false

    is_valid
  end

  def self._lookup_tree_property(variables, name)
    trimmed = name.to_s.strip
    _tree_variable_string?(trimmed, raise_on_false: true)
    dig_value = variables
    trimmed.split('.').each do |segment|
      return [false, nil] unless dig_value.is_a?(Hash)

      if dig_value.key?(segment)
        dig_value = dig_value[segment]
      elsif dig_value.key?(segment.to_sym)
        dig_value = dig_value[segment.to_sym]
      else
        return [false, nil]
      end
    end
    [true, dig_value]
  end

  def self._extract_tree_variable(variables, name)
    found, value = _lookup_tree_property(variables, name)
    raise TreeVariableNotFoundError, "Tree variable not found: '#{name}'" unless found

    value
  end

  def self._has_tree_property?(variables, name)
    _lookup_tree_property(variables, name)[0]
  end

  private_class_method :_parse_recursive,
                       :_parse_number_literal,
                       :_normalize_empty_value,
                       :_lookup_flat_key,
                       :_tree_variable_string?,
                       :_lookup_tree_property,
                       :_extract_tree_variable,
                       :_has_tree_property?
end
