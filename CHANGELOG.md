# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.4.0] - 2026-12-28

### Added

- Feature parity with JS `curly-bracket-parser@1.4.0`:
  - Dot-separated variable trees (`{{user.profile.name}}`) with mixed String/Symbol keys and flat dotted key precedence.
  - `CircularReferenceError` raised on direct, indirect, tree, and default-variable cycles (while supporting acyclic reuse and diamond DAGs).
  - `InvalidTreeVariableStringError` and `TreeVariableNotFoundError`.
  - `CurlyBracketParser.register_filter` options `raise_on_exist: false` (idempotent no-op) and `overwrite: true`, plus `CurlyBracketParser.register_filter!` and `CurlyBracketParser.unregister_filter`.
  - `overwrite: true` keyword option on `CurlyBracketParser.register_default_var`.
- Optional RBS type signatures in `sig/` (`curly_bracket_parser.rbs` and all 8 `custom_errors/*.rbs` files), validated via `spec/rbs_spec.rb` and `bundle exec rake rbs`.
- Complete YARD documentation with runnable Ruby `@example` blocks across `CurlyBracketParser`, `CurlyBracketParser::VERSION`, and all 8 custom error classes.
- Project logo in `doc/_assets/` (`logo.png` and `logo.svg`) centered in `README.md`.
- Expanded RSpec test suite covering RCE prevention, frozen strings/options, `false`/`nil`/`NaN`/`Infinity`, `gsub!` backreferences, cycles vs. diamonds, filter ordering, tree variables, multi-pipe tokens, filter/default-var options, non-String filter values, and RBS validation.

### Changed

- Replaced `@@registered_filters` / `@@registered_default_vars` class variables with module instance variables `@registered_filters` / `@registered_default_vars` to avoid class-variable overtaking when included.
- Made `variables` optional on `parse_file` / `parse_file!` and supported both positional options hashes and keyword options (`unresolved_vars:`, `replace_pattern:`) across `parse`, `parse_file`, and `parse_file!`.
- Froze `VALID_DEFAULT_FILTERS`, deduplicated `valid_filters`, made `valid_filter?` and `registered_default_var?` accept both `String` and `Symbol` (case-insensitive for built-in LuckyCase filters), and validated `unresolved_vars:` and required blocks with `ArgumentError` (and non-String `string` with `TypeError`).
- Added `required_ruby_version = '>= 2.7.0'`, gemspec metadata URLs, and excluded `AGENTS.md` from packaged gem files.

### Fixed

- **Security (Critical):** Eliminated arbitrary code execution via `eval()` and `^`/`$` regex anchors in `number_string?` and `parse` (replaced with strict `\A`/`\z`-anchored regexes and `Integer`/`Float`).
- **Critical:** Fixed `FrozenError` on `# frozen_string_literal: true` callers by using `string.dup` instead of `string.clone`, and stopped mutating the caller's `options` hash.
- **Critical:** Fixed infinite loops on circular references, `false`/`nil` variable values, and `gsub!` backreference injection (`\&`, `\0`, `\'`, `` \` ``, `\1`, `\\`) via block-form `gsub` and per-branch `active_vars` tracking.
- Fixed `process_default_var` crashing with `NoMethodError` (`.keys` on `Array`) instead of raising `InvalidVariableError`.
- Fixed filter + nested variable ordering (nested variables now expand before outer filters run; unresolved nested vars raise before filtering under `:raise`).
- Fixed early loop termination on nested default variables and embedded literals.
- Fixed quadratic backtracking in `VARIABLE_DECODER_REGEX` on Ruby <= 3.1, multi-pipe `{{a|b|c}}` `NoMethodError`, single unclosed quote literals (`{{'}}`, `{{"}}`), and untrimmed `\1`/`\2` in `:replace` mode.
- Fixed `false`/`nil` in `variables` failing to override registered default vars, and default vars returning `false`/`nil` raising `UnresolvedVariablesError`.
- Fixed non-String values crashing built-in LuckyCase filters (now passed via `value.to_s`, with empty-string guard for `lucky_case 1.1.0` `camel_case`/`mixed_case`).
- Fixed non-String/Symbol keys in `variables` and `includes_one_variable_of` crashing on `.to_sym`.
- Fixed missing block checks in `register_filter` / `register_default_var` and zombie `nil` entries in `unregister_default_var`.
- Fixed `README.md` typos and updated `.gitignore` to keep `doc/_assets/`.

[1.4.0]: https://github.com/magynhard/curly_bracket_parser/compare/v1.1.6...v1.4.0
