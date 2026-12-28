require 'spec_helper'
require 'tmpdir'

RSpec.describe CurlyBracketParser do
  before(:each) do
    CurlyBracketParser.instance_variable_set(:@registered_filters, {})
    CurlyBracketParser.instance_variable_set(:@registered_default_vars, {})
  end

  after(:each) do
    CurlyBracketParser.instance_variable_set(:@registered_filters, {})
    CurlyBracketParser.instance_variable_set(:@registered_default_vars, {})
  end

  def with_temp_file(content)
    Dir.mktmpdir do |dir|
      path = File.join(dir, 'template.txt')
      File.write(path, content)
      yield path
    end
  end

  it 'has a version number' do
    expect(CurlyBracketParser::VERSION).not_to be nil
  end

  it 'freezes VALID_DEFAULT_FILTERS and isolates module state when included' do
    expect(CurlyBracketParser::VALID_DEFAULT_FILTERS).to be_frozen

    demo = Class.new do
      class_variable_set(:@@registered_filters, :host_value)
      include CurlyBracketParser
    end
    expect(demo.class_variable_get(:@@registered_filters)).to eql(:host_value)
  end

  describe '#variables' do
    it 'extracts plain variables without filters' do
      string = 'Today {{one}} person walked {{two  }} times around {{ four_four}}'
      expect(CurlyBracketParser.variables(string)).to match_array(['{{one}}', '{{two  }}', '{{ four_four}}'])
    end

    it 'extracts plain variables with filters' do
      string = 'Today {{one |snake_case}} person walked {{two| camel_case}} times around {{four_four  |  word_case}} big {{    cars  | train_case }}'
      expect(CurlyBracketParser.variables(string)).to match_array([
        '{{one |snake_case}}',
        '{{two| camel_case}}',
        '{{four_four  |  word_case}}',
        '{{    cars  | train_case }}'
      ])
    end

    it 'returns an empty array when no variables are present' do
      expect(CurlyBracketParser.variables('plain text')).to eql([])
    end
  end

  describe '#parse' do
    context 'plain variable parsing' do
      let(:variables) { { one: 'one', two: 'Two', three: 'FURY' } }

      it 'parses plain variables without filters' do
        expect(CurlyBracketParser.parse('Today {{one}} person walked {{two}} times around {{three}}', variables))
          .to eql('Today one person walked Two times around FURY')
      end

      it 'parses plain variables with surrounding whitespace' do
        expect(CurlyBracketParser.parse('Today {{one }} person walked {{  two}} times around {{ three }}', variables))
          .to eql('Today one person walked Two times around FURY')
      end

      it 'parses plain variables with filters' do
        vars = { one: 'one word case', two: 'TwoPascalCase', three: 'UPPER-DASH-CASE' }
        expect(CurlyBracketParser.parse('Today {{one|dash_case}} person walked {{two|snake_case}} times around {{three|camel_case}}', vars))
          .to eql('Today one-word-case person walked two_pascal_case times around upperDashCase')
      end

      it 'parses plain variables with filters and surrounding whitespace' do
        vars = { one: 'one word case', two: 'TwoPascalCase', three: 'UPPER-DASH-CASE' }
        expect(CurlyBracketParser.parse('Today {{one|   dash_case}} person walked {{two    |   snake_case }} times around {{  three|camel_case  }}', vars))
          .to eql('Today one-word-case person walked two_pascal_case times around upperDashCase')
      end

      it 'supports frozen strings and frozen options hashes without mutating options' do
        opts = { unresolved_vars: :keep }.freeze
        expect(CurlyBracketParser.parse('Hello {{name}}'.freeze, { name: 'World' }, opts)).to eql('Hello World')
        expect(CurlyBracketParser.parse('Hello {{missing}}'.freeze, {}, opts)).to eql('Hello {{missing}}')

        mutable_opts = { unresolved_vars: :keep }
        CurlyBracketParser.parse('Hello {{missing}}', {}, mutable_opts)
        expect(mutable_opts).to eql({ unresolved_vars: :keep })

        expect(CurlyBracketParser.parse('Hello {{missing}}'.freeze, {}, unresolved_vars: :replace)).to eql('Hello ##missing##')
      end

      it 'validates string type and unresolved_vars option' do
        expect { CurlyBracketParser.parse(123, {}) }.to raise_error(TypeError)
        expect { CurlyBracketParser.parse('{{a}}', {}, unresolved_vars: :bogus) }.to raise_error(ArgumentError)
      end
    end

    context 'unresolved variable options' do
      let(:variables) { { one: 'one', two: 'Two', three: 'FURY' } }

      it 'raises UnresolvedVariablesError by default' do
        expect { CurlyBracketParser.parse('Today {{one}} {{four}}', variables) }.to raise_error(UnresolvedVariablesError)
      end

      it 'accepts keyword options even when variables argument is omitted' do
        expect(CurlyBracketParser.parse('Hello {{missing}}', unresolved_vars: :keep)).to eql('Hello {{missing}}')
      end

      it 'keeps unresolved variables when unresolved_vars is :keep' do
        expect(CurlyBracketParser.parse('Today {{one}} person walked {{two}} times around {{three}} {{four}}', variables, unresolved_vars: :keep))
          .to eql('Today one person walked Two times around FURY {{four}}')
      end

      it 'replaces unresolved variables with empty string' do
        expect(CurlyBracketParser.parse('Today {{one}} person walked {{two}} times around {{three}} {{four}}', variables, unresolved_vars: :replace, replace_pattern: ''))
          .to eql('Today one person walked Two times around FURY ')
      end

      it 'replaces unresolved variables with \1 pattern' do
        expect(CurlyBracketParser.parse('Today {{one}} person walked {{two}} times around {{three}} {{four}}', variables, unresolved_vars: :replace, replace_pattern: '##\1##'))
          .to eql('Today one person walked Two times around FURY ##four##')
      end

      it 'replaces unresolved variables with trimmed \1 and \2 pattern' do
        expect(CurlyBracketParser.parse('Today {{one}} {{ four | filtered }}', variables, unresolved_vars: :replace, replace_pattern: '##\1:\2##'))
          .to eql('Today one ##four:filtered##')
      end

      it 'handles multi-pipe placeholders without crashing' do
        expect { CurlyBracketParser.parse('{{a|b|c}}', {}) }.to raise_error(UnresolvedVariablesError)
        expect(CurlyBracketParser.parse('{{a|b|c}}', {}, unresolved_vars: :keep)).to eql('{{a|b|c}}')
        expect(CurlyBracketParser.parse('{{a|b|c}}', {}, unresolved_vars: :replace, replace_pattern: '##\1##')).to eql('{{a|b|c}}')
      end
    end

    context 'falsy values, sentinel values, and backreference safety' do
      it 'renders false, 0, empty string, nil, NaN, and Infinity without looping' do
        expect(CurlyBracketParser.parse('{{a}}', { a: false })).to eql('false')
        expect(CurlyBracketParser.parse('{{a}}', { a: 0 })).to eql('0')
        expect(CurlyBracketParser.parse('{{a}}', { a: '' })).to eql('')
        expect(CurlyBracketParser.parse('{{a}}', { a: nil })).to eql('')
        expect(CurlyBracketParser.parse('{{a}}', { a: Float::NAN })).to eql('')
        expect(CurlyBracketParser.parse('{{a}}', { a: Float::INFINITY })).to eql('')
      end

      it 'allows false and nil in variables to override registered default vars' do
        CurlyBracketParser.register_default_var('flag') { 'DEFAULT' }
        CurlyBracketParser.register_default_var('empty') { 'DEFAULT' }
        expect(CurlyBracketParser.parse('{{flag}}|{{empty}}', { flag: false, empty: nil })).to eql('false|')
      end

      it 'handles default vars returning false or nil' do
        CurlyBracketParser.register_default_var('f') { false }
        CurlyBracketParser.register_default_var('n') { nil }
        expect(CurlyBracketParser.parse('a{{f}}b{{n}}c')).to eql('afalsebc')
      end

      it 'does not interpret gsub backreferences in replacement values' do
        expect(CurlyBracketParser.parse('pre {{x}} post', { x: 'a\&b' })).to eql('pre a\&b post')
        expect(CurlyBracketParser.parse('pre {{x}} post', { x: 'a\0b' })).to eql('pre a\0b post')
        expect(CurlyBracketParser.parse('pre {{x}} post', { x: "a\\'b" })).to eql("pre a\\'b post")
        expect(CurlyBracketParser.parse('pre {{x}} post', { x: 'a\`b' })).to eql('pre a\`b post')
        expect(CurlyBracketParser.parse('pre {{x}} post', { x: 'a\1b' })).to eql('pre a\1b post')
        expect(CurlyBracketParser.parse('{{p}}', { p: 'C:\\\\dir\\\\file' })).to eql('C:\\\\dir\\\\file')
      end

      it 'handles non-String and non-Symbol keys in variables safely' do
        expect(CurlyBracketParser.parse('{{a}}', { 1 => 'one', nil => 'x', a: 'ok' })).to eql('ok')
      end
    end

    context 'nested variables, filters, and circular reference detection' do
      it 'expands nested variables without endless loops' do
        test_map = {
          'animal' => 'bug',
          'this_animal' => 'This is a {{animal}}',
          'which_animal' => 'Which animal? {{this_animal}}'
        }
        expect(CurlyBracketParser.parse(test_map['animal'], test_map)).to eql('bug')
        expect(CurlyBracketParser.parse(test_map['this_animal'], test_map)).to eql('This is a bug')
        expect(CurlyBracketParser.parse(test_map['which_animal'], test_map)).to eql('Which animal? This is a bug')
      end

      it 'allows acyclic reuse and uneven diamond DAGs' do
        expect(CurlyBracketParser.parse(' {{ok}}+{{ok}} ', { ok: 'OK' })).to eql(' OK+OK ')
        expect(CurlyBracketParser.parse('{{a}} {{b}}', { a: '1', b: '{{a}}' })).to eql('1 1')
        expect(CurlyBracketParser.parse('{{unknown}} {{outer}}', { outer: '{{inner}}', inner: 'ok' }, unresolved_vars: :keep))
          .to eql('{{unknown}} ok')
        expect(CurlyBracketParser.parse('{{a}}', {
          a: '{{b}} {{c}}',
          b: '{{d}}',
          c: '{{e}}',
          e: '{{d}}',
          d: 'leaf'
        })).to eql('leaf leaf')
      end

      it 'expands nested tree variables, default variables, and embedded literals' do
        CurlyBracketParser.register_default_var('app') { 'Demo' }
        CurlyBracketParser.register_filter('double') { |v| v * 2 }
        expect(CurlyBracketParser.parse('{{greeting}}', { greeting: 'Welcome to {{app}}' })).to eql('Welcome to Demo')
        expect(CurlyBracketParser.parse('{{outer}}', { outer: '{{user.name}}', user: { name: 'Alice' } })).to eql('Alice')
        expect(CurlyBracketParser.parse('{{outer}}', { outer: "Cost: {{5|double}} {{'hi'|pascal_case}}" })).to eql('Cost: 10 Hi')
      end

      it 'expands nested variables before applying outer filters' do
        expect(CurlyBracketParser.parse('{{a|pascal_case}}', { a: '{{b}}', b: 'hello_world' })).to eql('HelloWorld')
        expect(CurlyBracketParser.parse('{{a|snake_case}}', { a: 'Hello {{myVar}}', myVar: 'WorldName' })).to eql('hello_world_name')
        expect { CurlyBracketParser.parse('{{a|pascal_case}}', { a: 'Hello {{missing}}' }) }.to raise_error(UnresolvedVariablesError)
      end

      it 'raises CircularReferenceError on direct, indirect, tree, and default-var cycles' do
        expect { CurlyBracketParser.parse('{{a}}', { a: '{{a}}' }) }.to raise_error(CircularReferenceError)
        expect { CurlyBracketParser.parse('{{a}}', { a: '{{ a }}' }) }.to raise_error(CircularReferenceError)
        expect { CurlyBracketParser.parse('{{a}}', { a: '{{b}}', b: '{{a}}' }) }.to raise_error(CircularReferenceError)
        expect { CurlyBracketParser.parse('{{a}}', { a: '{{a}}{{a}}' }) }.to raise_error(CircularReferenceError)
        expect { CurlyBracketParser.parse('{{tree.self}}', { tree: { self: '{{tree.self}}' } }) }.to raise_error(CircularReferenceError)

        CurlyBracketParser.register_default_var('def_cycle') { '{{def_cycle}}' }
        expect { CurlyBracketParser.parse('{{def_cycle}}') }.to raise_error(CircularReferenceError)

        CurlyBracketParser.register_default_var('cross_def') { '{{cross_var}}' }
        expect { CurlyBracketParser.parse('{{cross_var}}', { cross_var: '{{cross_def}}' }) }.to raise_error(CircularReferenceError)
      end
    end

    context 'variable trees and flat dotted keys' do
      it 'resolves nested tree variables with mixed String and Symbol keys' do
        vars = { 'user' => { profile: { 'name' => 'Alice' } } }
        expect(CurlyBracketParser.parse('Hi {{user.profile.name}}', vars)).to eql('Hi Alice')
        expect(CurlyBracketParser.parse('Hi {{user.missing.key}}', vars, unresolved_vars: :keep)).to eql('Hi {{user.missing.key}}')
      end

      it 'prefers flat dotted keys over tree lookup and handles nil/scalar intermediates' do
        expect(CurlyBracketParser.parse('{{a.b}}', { 'a.b' => 'flat', a: { b: 'nested' } })).to eql('flat')
        expect(CurlyBracketParser.parse('{{a.b}}', { a: nil }, unresolved_vars: :keep)).to eql('{{a.b}}')
        expect(CurlyBracketParser.parse('{{a.b}}', { a: 42 }, unresolved_vars: :keep)).to eql('{{a.b}}')
      end

      it 'validates tree paths and raises TreeVariableNotFoundError when extracting missing paths' do
        expect(CurlyBracketParser.send(:_tree_variable_string?, 'a.b.c')).to eql(true)
        expect(CurlyBracketParser.send(:_tree_variable_string?, 'a..b')).to eql(false)
        expect { CurlyBracketParser.send(:_tree_variable_string?, 'no_dots', raise_on_false: true) }
          .to raise_error(InvalidTreeVariableStringError)
        expect { CurlyBracketParser.send(:_extract_tree_variable, { a: {} }, 'a.missing') }
          .to raise_error(TreeVariableNotFoundError)
      end
    end

    context 'embedded value variables and RCE prevention' do
      it 'embeds single and double quoted strings with and without filters' do
        expect(CurlyBracketParser.parse("This is a normal {{variable}} and a {{'embedded'}} one.", { variable: 'variable' }))
          .to eql('This is a normal variable and a embedded one.')
        expect(CurlyBracketParser.parse("This is a normal {{variable}} and a {{'embedded'|pascal_case}} one.", { variable: 'variable' }))
          .to eql('This is a normal variable and a Embedded one.')
        expect(CurlyBracketParser.parse("This is a normal {{variable}} and a {{ 'embedded'   | pascal_case  }} one.", { variable: 'variable' }))
          .to eql('This is a normal variable and a Embedded one.')
        expect(CurlyBracketParser.parse(%Q(This is a normal {{variable}} and a {{"embedded"}} one.), { variable: 'variable' }))
          .to eql('This is a normal variable and a embedded one.')
        expect(CurlyBracketParser.parse(%Q(This is a normal {{variable}} and a {{"embedded"|pascal_case}} one.), { variable: 'variable' }))
          .to eql('This is a normal variable and a Embedded one.')
      end

      it 'treats single unclosed quotes as unresolved' do
        expect { CurlyBracketParser.parse("{{'}}", {}) }.to raise_error(UnresolvedVariablesError)
        expect { CurlyBracketParser.parse('{{"}}', {}) }.to raise_error(UnresolvedVariablesError)
      end

      it 'embeds integers, floats, underscores, and hex literals without eval' do
        CurlyBracketParser.register_filter('double') { |val| val * 2 }
        expect(CurlyBracketParser.parse('Peter is {{3}} years old.')).to eql('Peter is 3 years old.')
        expect(CurlyBracketParser.parse('Peter is {{77}} years old.')).to eql('Peter is 77 years old.')
        expect(CurlyBracketParser.parse('Peter is {{500_000}} years old.')).to eql('Peter is 500000 years old.')
        expect(CurlyBracketParser.parse('Peter is {{3|double}} years old.')).to eql('Peter is 6 years old.')
        expect(CurlyBracketParser.parse('Peter is {{77|double}} years old.')).to eql('Peter is 154 years old.')
        expect(CurlyBracketParser.parse('Peter is {{500_000|double}} years old.')).to eql('Peter is 1000000 years old.')
        expect(CurlyBracketParser.parse('Peter is {{3.000}} years old.')).to eql('Peter is 3.0 years old.')
        expect(CurlyBracketParser.parse('Peter is {{7.5}} years old.')).to eql('Peter is 7.5 years old.')
        expect(CurlyBracketParser.parse('Peter is {{0.8}} years old.')).to eql('Peter is 0.8 years old.')
        expect(CurlyBracketParser.parse('Peter is {{500_0.00}} years old.')).to eql('Peter is 5000.0 years old.')
        expect(CurlyBracketParser.parse('Peter is {{0x111}} years old.')).to eql('Peter is 273 years old.')
        expect(CurlyBracketParser.parse('Peter is {{0xFf}} years old.')).to eql('Peter is 255 years old.')
      end

      it 'blocks arbitrary code execution via newlines in number_string? and parse' do
        $cbp_rce_test = nil
        expect(CurlyBracketParser.number_string?("1\n$cbp_rce_test = :pwned")).to eql(false)
        expect { CurlyBracketParser.parse("{{1\n$cbp_rce_test = :pwned}}") }.to raise_error(UnresolvedVariablesError)
        expect($cbp_rce_test).to be_nil
      ensure
        $cbp_rce_test = nil
      end

      it 'rejects invalid numeric literals and non-strings in number_string?' do
        ['3_', '010', '08', '00.8', "123\n", "\n123", '500__000', nil, 123].each do |invalid|
          expect(CurlyBracketParser.number_string?(invalid)).to eql(false)
        end
        expect { CurlyBracketParser.parse('Peter is {{3_}} years old.') }.to raise_error(UnresolvedVariablesError)
      end

      it 'handles empty quoted strings and empty placeholders' do
        expect(CurlyBracketParser.parse("a {{''}} b", {})).to eql('a  b')
        expect(CurlyBracketParser.parse("a {{' '}} b", {})).to eql('a   b')
        expect(CurlyBracketParser.parse(%Q(a {{""}} b), {})).to eql('a  b')
        expect(CurlyBracketParser.parse(%Q(a {{" "}} b), {})).to eql('a   b')
        expect(CurlyBracketParser.parse("a {{''|pascal_case}} b", {})).to eql('a  b')
        expect(CurlyBracketParser.parse(%Q(a {{""|camel_case}} b), {})).to eql('a  b')
        expect(CurlyBracketParser.parse('a {{|pascal_case}} b', {})).to eql('a  b')
        expect(CurlyBracketParser.parse('a {{}} b', {})).to eql('a  b')
        expect(CurlyBracketParser.parse('a {{|}} b', {})).to eql('a  b')
      end

      it 'coerces non-String values for built-in LuckyCase filters safely (including empty string on lucky_case 1.1.0)' do
        expect(CurlyBracketParser.parse('{{3|snake_case}}')).to eql('3')
        expect(CurlyBracketParser.parse('{{x|pascal_case}}', { x: :hello_world })).to eql('HelloWorld')
        expect(CurlyBracketParser.parse('{{x|upper_snake_case}}', { x: true })).to eql('TRUE')
        expect(CurlyBracketParser.parse('{{x|camel_case}}', { x: nil })).to eql('')
        expect(CurlyBracketParser.parse('{{x|mixed_case}}', { x: '' })).to eql('')
      end
    end
  end

  describe '#parse_file and #parse_file!' do
    let(:variables) { { one: 'one word case', two: 'TwoPascalCase', three: 'UPPER-DASH-CASE' } }
    let(:source) { 'Today {{one|   dash_case}} person walked {{two    |   snake_case }} times around {{  three|camel_case  }}' }
    let(:expected) { 'Today one-word-case person walked two_pascal_case times around upperDashCase' }

    it 'parses a file without modifying it and supports optional variables + keyword/positional options' do
      with_temp_file(source) do |path|
        expect(CurlyBracketParser.parse_file(path, variables)).to eql(expected)
        expect(File.read(path)).to eql(source)
      end

      with_temp_file('Hello {{missing}}') do |path|
        expect(CurlyBracketParser.parse_file(path, unresolved_vars: :keep)).to eql('Hello {{missing}}')
        expect(CurlyBracketParser.parse_file(path, {}, { unresolved_vars: :replace, replace_pattern: '##\1##' })).to eql('Hello ##missing##')
      end
    end

    it 'overwrites the file with parse_file! unless unresolved_vars raises' do
      with_temp_file(source) do |path|
        expect(CurlyBracketParser.parse_file!(path, variables)).to eql(expected)
        expect(File.read(path)).to eql(expected)
      end

      with_temp_file('Today {{one}} {{four}}') do |path|
        expect { CurlyBracketParser.parse_file!(path, { one: '1' }) }.to raise_error(UnresolvedVariablesError)
        expect(File.read(path)).to eql('Today {{one}} {{four}}')
        expect(CurlyBracketParser.parse_file!(path, { one: '1' }, unresolved_vars: :replace, replace_pattern: '##\1##')).to eql('Today 1 ##four##')
        expect(File.read(path)).to eql('Today 1 ##four##')
      end
    end
  end

  describe 'filters' do
    it 'registers, lists, checks (case-insensitive & Symbol), and runs filters' do
      CurlyBracketParser.register_filter('duplicate') { |str| str.to_s * 2 }
      expect(CurlyBracketParser.valid_filters).to include('duplicate')
      expect(CurlyBracketParser.valid_filter?(:snake_case)).to eql(true)
      expect(CurlyBracketParser.valid_filter?('Snake_Case')).to eql(true)
      expect(CurlyBracketParser.process_filter('duplicate', 'hooray')).to eql('hoorayhooray')
      expect(CurlyBracketParser.process_filter('Snake_Case', 'HelloWorld')).to eql('hello_world')

      CurlyBracketParser.register_filter('snake_cake') { |str| LuckyCase.snake_case(str) }
      expect(CurlyBracketParser.process_filter('snake_cake', 'TheSaladTastesSour')).to eql('the_salad_tastes_sour')
    end

    it 'raises FilterAlreadyRegisteredError by default, supports raise_on_exist: false, overwrite: true, register_filter!, and unregister_filter' do
      expect { CurlyBracketParser.register_filter('snake_case') { |s| s } }.to raise_error(FilterAlreadyRegisteredError)
      expect { CurlyBracketParser.register_filter('no_block') }.to raise_error(ArgumentError)

      CurlyBracketParser.register_filter('double') { |s| "#{s}#{s}" }
      expect { CurlyBracketParser.register_filter('double') { |s| s } }.to raise_error(FilterAlreadyRegisteredError)
      expect { CurlyBracketParser.register_filter('double', raise_on_exist: false) { |s| "#{s}!" } }.not_to raise_error
      expect(CurlyBracketParser.parse('{{x|double}}', { x: 'hi' })).to eql('hihi')

      CurlyBracketParser.register_filter('double', overwrite: true) { |s| "#{s}!#{s}" }
      expect(CurlyBracketParser.parse('{{x|double}}', { x: 'hi' })).to eql('hi!hi')

      CurlyBracketParser.register_filter!('snake_case') { |_s| 'CUSTOM' }
      expect(CurlyBracketParser.parse('{{x|snake_case}}', { x: 'HelloWorld' })).to eql('CUSTOM')
      expect(CurlyBracketParser.valid_filters.count('snake_case')).to eql(1)

      expect(CurlyBracketParser.unregister_filter('snake_case')).to eql(true)
      expect(CurlyBracketParser.unregister_filter('snake_case')).to eql(false)
      expect { CurlyBracketParser.process_filter('unknown_filter', 'x') }.to raise_error(InvalidFilterError)
    end
  end

  describe 'default variables' do
    it 'registers, checks (String & Symbol), evaluates, overwrites, and unregisters default vars' do
      expect { CurlyBracketParser.register_default_var('no_block') }.to raise_error(ArgumentError)
      expect { CurlyBracketParser.process_default_var('nope') }.to raise_error(InvalidVariableError)

      CurlyBracketParser.register_default_var(:env) { 'prod' }
      expect(CurlyBracketParser.registered_default_vars).to include('env')
      expect(CurlyBracketParser.registered_default_var?(:env)).to eql(true)
      expect(CurlyBracketParser.registered_default_var?('env')).to eql(true)
      expect(CurlyBracketParser.process_default_var('env')).to eql('prod')
      expect(CurlyBracketParser.parse('Env={{env}}')).to eql('Env=prod')
      expect(CurlyBracketParser.parse('Env={{env}}', { env: 'override' })).to eql('Env=override')

      expect { CurlyBracketParser.register_default_var('env') { 'dev' } }.to raise_error(VariableAlreadyRegisteredError)
      CurlyBracketParser.register_default_var('env', overwrite: true) { 'dev' }
      expect(CurlyBracketParser.parse('Env={{env}}')).to eql('Env=dev')

      CurlyBracketParser.register_default_var!('env') { 'staging' }
      expect(CurlyBracketParser.parse('Env={{env}}')).to eql('Env=staging')

      expect(CurlyBracketParser.unregister_default_var('env')).to eql(true)
      expect(CurlyBracketParser.unregister_default_var('env')).to eql(false)
      expect(CurlyBracketParser.registered_default_vars).not_to include('env')
    end
  end

  describe '#decoded_variables, #decode_variable, and #includes_one_variable_of' do
    it 'decodes variables with and without filters' do
      string = 'This is my {{var1}} super string, containing {{count|filter_some}} variables and a lot of {{fun}}'
      decoded = CurlyBracketParser.decoded_variables(string)
      expect(decoded.map { |e| e[:name] }).to eql(%w[var1 count fun])
      expect(decoded.map { |e| e[:filter] }).to eql([nil, 'filter_some', nil])
      expect(CurlyBracketParser.decode_variable('{{var_name|filter_name}}')).to eql({ name: 'var_name', filter: 'filter_name' })
      expect(CurlyBracketParser.decode_variable('plain text')).to be_nil
    end

    it 'checks includes_one_variable_of safely including non-String/Symbol entries' do
      string = 'This is my {{var2}} super string, containing {{count2|filter_some}} variables and a lot of {{fun3}}'
      expect(CurlyBracketParser.includes_one_variable_of([1, 'var2'], string)).to eql(true)
      expect(CurlyBracketParser.includes_one_variable_of(%i[var count fun], string)).to eql(false)
      expect(CurlyBracketParser.includes_one_variable_of([:count2], string)).to eql(true)
    end
  end
end
