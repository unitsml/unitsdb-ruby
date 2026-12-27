# frozen_string_literal: true

require "spec_helper"
require "json"
require "tempfile"
require "unitsdb/commands/export"

RSpec.describe Unitsdb::Commands::Export::Qudt do
  def command(options)
    described_class.new({ database: "data" }.merge(options))
  end

  it "prints the Turtle graph to stdout" do
    expect { command(format: "turtle").run }.to output(
      /@prefix qudt: <http:\/\/qudt\.org\/schema\/qudt\/> \..*<https:\/\/unitsml\.org\/unitsdb\/unit\/u:kelvin>/m,
    ).to_stdout
  end

  it "writes JSON-LD to the file named by --output" do
    Tempfile.create(["qudt-export", ".jsonld"]) do |file|
      expect { command(format: "jsonld", output: file.path).run }
        .to output(/Wrote #{Regexp.escape(file.path)} \(\d+ statements\)/).to_stdout

      expect(JSON.parse(File.read(file.path))["@graph"]).not_to be_empty
    end
  end

  it "refuses an unknown format" do
    expect { command(format: "rdfxml").run }.to raise_error(
      Unitsdb::Errors::CLIRuntimeError, /unknown export format "rdfxml"/
    )
  end
end
