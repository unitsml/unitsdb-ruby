# frozen_string_literal: true

# Ruby 3.x exposes Ractor#take; Ruby 4 renames it to Ractor#value.
def ractor_value(ractor)
  Ractor.method_defined?(:value) ? ractor.value : ractor.take
end

def skip_unsupported_worker_ractor!
  skip "Ractor is required" unless defined?(Ractor) && Ractor.respond_to?(:new)
end

# A worker Ractor that has to resolve an autoload raises
# Ractor::UnsafeError ("require by autoload on non-main Ractor is not
# supported") before Ruby 3.4. A cold worker — one that loads the database
# with nothing warmed in the main Ractor — depends on exactly those
# autoloads, so it can only run where a worker may require.
def skip_unsupported_cold_worker!
  skip_unsupported_worker_ractor!
  return if Gem::Version.new(RUBY_VERSION) >= Gem::Version.new("3.4")

  skip "a cold worker Ractor cannot resolve an autoload before Ruby 3.4"
end
