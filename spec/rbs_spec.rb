require 'spec_helper'
require 'json'
require 'open3'
require 'curly_bracket_parser'

RSpec.describe 'RBS type signatures' do
  let(:root_dir) { File.expand_path('..', __dir__) }
  let(:sig_dir) { File.join(root_dir, 'sig') }

  def run_unbundled(cmd)
    if defined?(Bundler) && Bundler.respond_to?(:with_unbundled_env)
      Bundler.with_unbundled_env { Open3.capture3(*cmd) }
    else
      Open3.capture3(*cmd)
    end
  end

  def inspect_rbs(sig_path)
    script = <<~RUBY
      require 'json'
      require 'pathname'
      require 'rbs'
      loader = RBS::EnvironmentLoader.new
      loader.add(path: Pathname(ARGV[0]))
      env = RBS::Environment.from_loader(loader).resolve_type_names
      builder = RBS::DefinitionBuilder.new(env: env)
      cbp_type = RBS::TypeName.new(name: :CurlyBracketParser, namespace: RBS::Namespace.root)
      cbp_singleton = builder.build_singleton(cbp_type)
      consts = %i[VERSION VARIABLE_DECODER_REGEX VARIABLE_REGEX VALID_DEFAULT_FILTERS].select do |c|
        env.constant_decls.key?(RBS::TypeName.new(name: c, namespace: cbp_type.to_namespace))
      end
      error_names = %i[
        CircularReferenceError
        FilterAlreadyRegisteredError
        InvalidFilterError
        InvalidTreeVariableStringError
        InvalidVariableError
        TreeVariableNotFoundError
        UnresolvedVariablesError
        VariableAlreadyRegisteredError
      ]
      classes = error_names.select do |c|
        env.class_decls.key?(RBS::TypeName.new(name: c, namespace: RBS::Namespace.root))
      end
      puts JSON.generate({
        methods: cbp_singleton.methods.keys.map(&:to_s),
        consts: consts.map(&:to_s),
        classes: classes.map(&:to_s)
      })
    RUBY

    stdout, stderr, status = run_unbundled(['ruby', '-rrbs', '-e', script, sig_path])
    expect(status.success?).to be(true), "RBS inspection failed: #{stderr}#{stdout}"
    JSON.parse(stdout)
  end

  it 'validates sig/ and declares every public method, constant, and error class' do
    stdout, stderr, status = run_unbundled(['rbs', '-I', sig_dir, 'validate'])
    expect(status.success?).to be(true), "rbs validate failed: #{stderr}#{stdout}"

    info = inspect_rbs(sig_dir)
    private_helpers = %w[
      _parse_recursive
      _parse_number_literal
      _normalize_empty_value
      _lookup_flat_key
      _tree_variable_string?
      _lookup_tree_property
      _extract_tree_variable
      _has_tree_property?
    ]
    public_methods = CurlyBracketParser.singleton_methods(false).map(&:to_s) - private_helpers
    public_methods.each do |method|
      expect(info['methods']).to include(method), "Missing RBS signature for CurlyBracketParser.#{method}"
    end

    expect(info['consts']).to match_array(%w[VERSION VARIABLE_DECODER_REGEX VARIABLE_REGEX VALID_DEFAULT_FILTERS])
    expect(info['classes']).to match_array(%w[
      CircularReferenceError
      FilterAlreadyRegisteredError
      InvalidFilterError
      InvalidTreeVariableStringError
      InvalidVariableError
      TreeVariableNotFoundError
      UnresolvedVariablesError
      VariableAlreadyRegisteredError
    ])

    private_helpers.each do |private_method|
      expect(info['methods']).not_to include(private_method)
    end
  end
end
