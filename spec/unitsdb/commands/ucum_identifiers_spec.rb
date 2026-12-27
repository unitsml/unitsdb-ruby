# frozen_string_literal: true

require "spec_helper"
require "fileutils"
require "tmpdir"
require "yaml"
require "unitsdb"
require "unitsdb/commands/ucum_identifiers"

RSpec.describe Unitsdb::Commands::UcumIdentifiers do
  let(:dir) { Dir.mktmpdir }
  let(:units_yaml) do
    <<~YAML
      schema_version: "2.2.0"
      units:
      - identifiers:
        - type: nist
          id: NISTu1
        - type: unitsml
          id: u:meter
        names:
        - value: metre
          lang: en
        references:
        - type: informative
          authority: ucum
          uri: ucum:base-unit:code:m
      - identifiers:
        - type: nist
          id: NISTu2
        names:
        - value: second
          lang: en
    YAML
  end
  let(:prefixes_yaml) do
    <<~YAML
      # yaml-language-server: $schema=schemas/prefixes-schema.yaml
      ---
      schema_version: "2.2.0"
      prefixes:
      - base: 10
        identifiers:
        - type: nist
          id: NISTp10_3
        names:
        - value: kilo
          lang: en
        references:
        - type: informative
          authority: ucum
          uri: ucum:prefix:code:k
    YAML
  end

  before do
    File.write(File.join(dir, "units.yaml"), units_yaml)
    File.write(File.join(dir, "prefixes.yaml"), prefixes_yaml)
  end

  after { FileUtils.remove_entry(dir) }

  it "adds the ucum identifier derived from the reference and nothing else" do
    expect { described_class.new(database: dir).run }
      .to output(/units: 1 UCUM.*\nprefixes: 1 UCUM/).to_stdout

    expect(File.read(File.join(dir, "units.yaml"))).to eq(
      units_yaml.sub(
        "    id: u:meter\n",
        "    id: u:meter\n  - type: ucum\n    id: m\n",
      ),
    )
    prefix = File.read(File.join(dir, "prefixes.yaml"))
    expect(prefix).to start_with(
      "# yaml-language-server: $schema=schemas/prefixes-schema.yaml\n---\n",
    )
    expect(YAML.safe_load(prefix)["prefixes"][0]["identifiers"]).to include(
      "type" => "ucum", "id" => "k",
    )
  end

  it "adds nothing on a second run" do
    described_class.new(database: dir).run

    expect { described_class.new(database: dir).run }
      .to output(/units: 0 UCUM.*\nprefixes: 0 UCUM/).to_stdout
  end
end
