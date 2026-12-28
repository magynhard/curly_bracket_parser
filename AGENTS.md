# AGENTS.md

## Overview

Ruby gem providing a curly-bracket template parser (`{{var|filter}}`) with built-in LuckyCase filters, custom filters, default variables, and dot-separated variable trees. Runtime dependency: `lucky_case`.

## Commands

```bash
bundle install          # install deps
bundle exec rspec       # run all specs (including RBS validation)
bundle exec rspec --order rand                  # run specs in random order
bundle exec rspec spec/curly_bracket_parser_spec.rb
bundle exec rspec spec/rbs_spec.rb
bundle exec rake rbs    # validate sig/
rake build              # build .gem into pkg/
rake release            # release to rubygems
```

## Structure

- `lib/curly_bracket_parser.rb` — main module implementation
- `lib/curly_bracket_parser/version.rb` — gem version constant
- `lib/custom_errors/` — 8 custom exception classes in top-level namespace
- `sig/` — optional RBS type signatures
- `doc/_assets/` — project logo (`logo.svg`, `logo.png`)

## Conventions

- Never use `eval()` for numeric literal parsing; keep strict `\A`/`\z` regexes + `Integer`/`Float`.
- Keep `string.dup` (not `string.clone`) and block-form `gsub` to preserve frozen-string safety and prevent backreference injection.
- Internal helper methods are private via `private_class_method` and called with implicit receivers inside `module CurlyBracketParser`.
- Cycle detection uses a per-branch `active_vars` `Set` so acyclic reuse and diamond DAGs keep working.
- Version lives in `lib/curly_bracket_parser/version.rb`.
- `.gem` files in root are build artifacts, not tracked intentionally — do not commit new ones.
