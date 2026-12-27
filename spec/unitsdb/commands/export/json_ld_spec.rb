# frozen_string_literal: true

require "spec_helper"
require "json"
require "tempfile"
require "unitsdb/commands/export"

RSpec.describe Unitsdb::Commands::Export::JsonLd do
  let(:graph) { Unitsdb::Commands::Export::QudtGraph.new(Unitsdb::Database.from_db("data")) }
  let(:document) { JSON.parse(described_class.render(graph.statements, graph)) }

  it "carries the prefix map and one node per subject" do
    expect(document["@context"]).to include("qudt" => "http://qudt.org/schema/qudt/")
    expect(document["@graph"].size).to eq(graph.statements.map(&:subject).uniq.size)
  end

  it "renders the kelvin node with typed, language-tagged and IRI values" do
    node = document["@graph"].find { |n| n["@id"].end_with?("/unit/u:kelvin") }

    expect(node["@type"]).to eq("qudt:Unit")
    expect(node["qudt:symbol"]).to eq(["K", "degK"])
    expect(node["qudt:conversionMultiplier"])
      .to eq("@value" => "1", "@type" => "xsd:decimal")
    expect(node["rdfs:label"]).to include("@value" => "kelvin", "@language" => "en")
    expect(node["qudt:hasQuantityKind"]).to include(
      "@id" => "https://unitsml.org/unitsdb/quantitykind/q:temperature",
    )
  end
end
