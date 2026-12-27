# frozen_string_literal: true

require "spec_helper"
require "json"
require "tempfile"
require "unitsdb/commands/export"

RSpec.describe Unitsdb::Commands::Export::Turtle do
  let(:graph) { Unitsdb::Commands::Export::QudtGraph.new(Unitsdb::Database.from_db("data")) }
  let(:turtle) { described_class.render(graph.statements, graph) }
  let(:prefixes) { Unitsdb::Commands::Export::QudtGraph::PREFIXES }

  it "declares the prefixes and the kelvin unit" do
    expect(turtle).to start_with("@prefix qudt: <http://qudt.org/schema/qudt/> .\n")
    expect(turtle).to include("<https://unitsml.org/unitsdb/unit/u:kelvin>\n")
    expect(turtle).to include('qudt:conversionMultiplier "1"^^xsd:decimal ;')
    expect(turtle).to include('rdfs:label "kelvin"@en')
    expect(turtle).to include("rdf:type qudt:Unit")
  end

  it "escapes literal quotes and backslashes" do
    label = Unitsdb::Commands::Export::QudtGraph::RDFS_LABEL
    statement = Unitsdb::Commands::Export::QudtGraph::Statement.new(
      "https://example.org/s", label, 'a "b" \\ c', nil, nil
    )
    rendered = described_class.render([statement], graph)

    expect(rendered).to end_with(
      "<https://example.org/s>\n  " \
      "rdfs:label \"a \\\"b\\\" \\\\ c\" .\n\n",
    )
    expect(rendered).to start_with("@prefix qudt: <#{prefixes['qudt']}> .")
    expect(rendered).to include("@prefix rdfs: <#{prefixes['rdfs']}> .")
  end

  it "matches the committed export (regenerate with rake qudt_export:fixture)" do
    expect(turtle).to eq(File.read("spec/fixtures/qudt-export.turtle"))
  end
end
