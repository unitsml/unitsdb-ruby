# frozen_string_literal: true

require "simplecov"
SimpleCov.start do
  skip "/spec/"
end

require_relative "../lib/unitsdb"
require "stringio"

Dir[File.join(__dir__, "support", "**", "*.rb")].each { |file| require file }

RSpec.configure do |config|
  # Enable flags like --only-failures and --next-failure
  config.example_status_persistence_file_path = ".rspec_status"

  # Disable RSpec exposing methods globally on `Module` and `main`
  config.disable_monkey_patching!

  config.expect_with :rspec do |c|
    c.syntax = :expect
  end
end

require "canon"

# units.yaml is a trusted register that legitimately exceeds Canon's default
# untrusted-input node limit of 10,000 nodes (498 units with references as of
# UnitsDB v2.2.13; the full collection round-trip compares the whole file).
Canon::Config.instance.yaml.diff.max_node_count = 100_000

# Define a helper method for capturing standard output/error
def capture_output
  original_stdout = $stdout
  original_stderr = $stderr
  $stdout = StringIO.new
  $stderr = StringIO.new
  yield
  { output: $stdout.string, error: $stderr.string }
ensure
  $stdout = original_stdout
  $stderr = original_stderr
end

require "lutaml/model"
# Configure LutaML adapters
Lutaml::Model::Config.configure do |config|
  config.xml_adapter_type = :moxml
  config.yaml_adapter_type = :standard_yaml
end
