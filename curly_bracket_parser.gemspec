# coding: utf-8
lib = File.expand_path('../lib', __FILE__)
$LOAD_PATH.unshift(lib) unless $LOAD_PATH.include?(lib)
require 'curly_bracket_parser/version'

Gem::Specification.new do |spec|
  spec.name          = "curly_bracket_parser"
  spec.version       = CurlyBracketParser::VERSION
  spec.authors       = ["Matthäus Beyrle"]
  spec.email         = ["curly_bracket_parser.gemspec@mail.magynhard.de"]

  spec.summary       = %q{Simple parser to replace variables inside templates/strings and files}
  spec.homepage      = "https://github.com/magynhard/curly_bracket_parser"
  spec.license       = "MIT"

  spec.required_ruby_version = '>= 2.7.0'

  # Prevent pushing this gem to RubyGems.org. To allow pushes either set the 'allowed_push_host'
  # to allow pushing to a single host or delete this section to allow pushing to any host.
  if spec.respond_to?(:metadata)
    spec.metadata['allowed_push_host'] = "https://rubygems.org"
    spec.metadata['source_code_uri']   = "https://github.com/magynhard/curly_bracket_parser"
    spec.metadata['changelog_uri']     = "https://github.com/magynhard/curly_bracket_parser/blob/master/CHANGELOG.md"
    spec.metadata['bug_tracker_uri']   = "https://github.com/magynhard/curly_bracket_parser/issues"
    spec.metadata['documentation_uri'] = "https://www.rubydoc.info/gems/curly_bracket_parser"
  else
    raise "RubyGems 2.0 or newer is required to protect against " \
      "public gem pushes."
  end

  spec.files = `git ls-files -z`.split("\x0").reject do |f|
    f.match(%r{^(test|spec|features)/}) || f == 'AGENTS.md'
  end
  spec.bindir        = 'exe'
  spec.executables   = spec.files.grep(%r{^exe/}) { |f| File.basename(f) }
  spec.require_paths = ['lib']

  spec.add_runtime_dependency 'lucky_case', '>= 0.2.2'

  spec.add_development_dependency 'bundler',  '>= 2.0'
  spec.add_development_dependency 'rake',     '>= 13.0'
  spec.add_development_dependency 'rspec',    '>= 3.0'
end
