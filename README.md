<div align="center">
  <img src="doc/_assets/logo.png" alt="curly_bracket_parser logo" width="160">
</div>

# curly_bracket_parser
[![Gem](https://img.shields.io/gem/v/curly_bracket_parser?color=default&style=plastic&logo=ruby&logoColor=red)](https://rubygems.org/gems/curly_bracket_parser)
![downloads](https://img.shields.io/gem/dt/curly_bracket_parser?color=blue&style=plastic)
[![License: MIT](https://img.shields.io/badge/License-MIT-gold.svg?style=plastic&logo=mit)](LICENSE)

> Ruby gem providing a simple parser to replace curly brackets `{{like_this}}` inside strings like URLs, texts, or even files easily.

I also created a JavaScript port for Node.js and browsers named [curly-bracket-parser](https://github.com/magynhard/curly-bracket-parser).

Additional support for built-in filters and custom filters makes them more powerful: `{{example|my_filter}}`

Using [LuckyCase](https://github.com/magynhard/lucky_case), all its case formats are supported as filters by default.

Supports dot-separated variable trees (`{{user.profile.name}}`) and detects circular references (`CircularReferenceError`).





# Contents

* [Installation](#installation)
* [Usage examples](#usage)
* [Optional RBS Type Signatures](#optional-rbs-type-signatures)
* [Documentation](#documentation)
* [Contributing](#contributing)




<a name="installation"></a>
## Installation

Add this line to your application's Gemfile:

```ruby
gem 'curly_bracket_parser'
```

And then execute:

    $ bundle install

Or install it yourself as:

    $ gem install curly_bracket_parser


<a name="usage"></a>
## Usage examples

You can either parse variables inside strings or directly in files.

### Basic

```ruby
url = "https://my-domain.com/items/{{item_id}}"
final_url = CurlyBracketParser.parse(url, { item_id: 123 })
# => "https://my-domain.com/items/123"
```

Nested variables and variable trees are supported as well:
```ruby
tmpl = "This is my template with {{my_nested_variable}} for {{user.name}}"
my_nested_variable = "my {{nested}} variable"
parsed_tmpl = CurlyBracketParser.parse(tmpl, {
  my_nested_variable: my_nested_variable,
  nested: 'pizza',
  user: { name: 'Alice' }
})
# => "This is my template with my pizza variable for Alice"
```

Circular variable references raise `CircularReferenceError`.



### Filters

```ruby
url = "https://my-domain.com/catalog/{{item_name|snake_case}}"
final_url = CurlyBracketParser.parse(url, { item_name: 'MegaSuperItem' })
# => "https://my-domain.com/catalog/mega_super_item"
```

For a list of built-in filters visit [LuckyCase](https://github.com/magynhard/lucky_case).

#### Define your custom filter

```ruby
CurlyBracketParser.register_filter('7times') do |string|
  string.to_s * 7
end

text = "Paul went out and screamed: A{{scream|7times}}h"
final_text = CurlyBracketParser.parse(text, { scream: 'a' })
# => "Paul went out and screamed: Aaaaaaaah"
```

By default, registering an already existing filter raises `FilterAlreadyRegisteredError`:
- Pass `raise_on_exist: false` for idempotent registration (keeps the existing filter without raising).
- Pass `overwrite: true` (or call `CurlyBracketParser.register_filter!`) to replace an existing filter.
- Call `CurlyBracketParser.unregister_filter(name)` to remove a custom filter.


### Value variables

For special cases you can directly define or set variables inside the template — usually most useful when combined with custom filters.

You can use quotes to define a string or numbers (integer, underscore-separated, floating point, or hex) directly.

Empty values are possible as well and evaluate to an empty string.

```ruby
tmpl = "This is a {{'string'|pascal_case}} and her girlfriend's name is {{girl|pascal_case}}, age {{16|double_number}}."
parsed = CurlyBracketParser.parse(tmpl, { girl: 'anna' })
```


### Files

<ins>test.html</ins>
```html
<h1>{{title|sentence_case}}</h1>
```

```ruby
parsed_file = CurlyBracketParser.parse_file('./test.html', { title: 'WelcomeAtHome' })
# => "<h1>Welcome at home</h1>"
```

The `variables` argument is optional and both keyword options (`unresolved_vars: :keep`) and positional option hashes are accepted. Use `#parse_file!` instead to write the parsed string directly into the file!

### Default variables

You can define default variables, which will be replaced automatically without passing them as parameters, and can be overridden with parameters.

Because of providing blocks, your variables can dynamically depend on runtime state (e.g. current date).

```ruby
CurlyBracketParser.register_default_var('version') do
  '1.0.2'
end

text = "You are running version {{version}}"
CurlyBracketParser.parse(text)
# => "You are running version 1.0.2"
CurlyBracketParser.parse(text, { version: '0.7.0' })
# => "You are running version 0.7.0"
```

Pass `overwrite: true` (or call `#register_default_var!`) to explicitly overwrite an existing default variable.




<a name="optional-rbs-type-signatures"></a>
## Optional RBS Type Signatures

`curly_bracket_parser` ships optional [RBS](https://github.com/ruby/rbs) type signatures in `sig/` covering `CurlyBracketParser` and all 8 custom error classes.

Validate them locally with:

```bash
bundle exec rake rbs
# or directly:
rbs -I sig validate
```




<a name="documentation"></a>
## Documentation
Check out the doc at RubyDoc:
[https://www.rubydoc.info/gems/curly_bracket_parser](https://www.rubydoc.info/gems/curly_bracket_parser)





<a name="contributing"></a>
## Contributing

Bug reports and pull requests are welcome on GitHub at https://github.com/magynhard/curly_bracket_parser. This project is intended to be a safe, welcoming space for collaboration, and contributors are expected to adhere to the [Contributor Covenant](http://contributor-covenant.org) code of conduct.
