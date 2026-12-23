# Contributing

Contributions to `unitsdb-ruby` are welcome.

## Development

```bash
bundle install
bundle exec rake          # specs + rubocop
bundle exec rspec         # specs only
bundle exec rspec spec/unitsdb/commands/normalize_spec.rb
```

The `data/` directory is a git submodule pinned to a `unitsml/unitsdb`
release tag. Initialize it with `git submodule update --init --recursive`
before running the test suite.

## Pull Requests

- Branch from `main`; never commit or push directly to `main`.
- Keep changes focused and add or update specs for behavior changes.
- Run `bundle exec rake` and make sure it passes.
- Do not change gem dependency requirements without maintainer agreement.

By contributing, you agree to follow the project's
[Code of Conduct](CODE_OF_CONDUCT.md).
