# frozen_string_literal: true

require "spec_helper"
require "json"
require "tempfile"
require "unitsdb/commands/export"

RSpec.describe Unitsdb::Commands::Export::QudtGraph do
  let(:database) { Unitsdb::Database.from_db("data") }
  let(:graph) { described_class.new(database) }
  let(:statements) { graph.statements }
  let(:base) { described_class::DEFAULT_BASE_URI }
  let(:qudt) { described_class::QUDT }
  let(:kelvin) { "#{base}unit/u:kelvin" }

  def values(subject, predicate)
    statements.select do |statement|
      statement.subject == subject && statement.predicate == predicate
    end.map(&:object)
  end

  def unit_uri(unit)
    id = unit.identifiers.find { |identifier| identifier.type == "unitsml" }&.id
    "#{base}unit/#{id || unit.short}"
  end

  describe "#statements" do
    it "declares one resource per unit, quantity and dimension" do
      type = described_class::RDF_TYPE

      expect(statements.count { |s| s.predicate == type && s.object == "#{qudt}Unit" })
        .to eq(database.units.size)
      expect(statements.count { |s| s.predicate == type && s.object == "#{qudt}QuantityKind" })
        .to eq(database.quantities.size)
      expect(statements.count { |s| s.predicate == type && s.object == "#{qudt}DimensionVector" })
        .to eq(database.dimensions.size)
    end

    it "describes the kelvin: symbols, labels, quantity kinds, references" do
      expect(values(kelvin, "#{qudt}symbol")).to include("K", "degK")
      expect(values(kelvin, described_class::RDFS_LABEL)).to include("kelvin")
      expect(values(kelvin, "#{qudt}hasQuantityKind"))
        .to include("#{base}quantitykind/q:temperature")
      expect(values(kelvin, "#{qudt}informativeReference"))
        .to include("http://qudt.org/vocab/unit/K")
    end

    it "reproduces every canonical_conversion exactly and only those" do
      with_conversion = database.units.select(&:canonical_conversion)

      expect(statements.count { |s| s.predicate == "#{qudt}conversionMultiplier" })
        .to eq(with_conversion.size)

      database.units.each do |unit|
        conversion = unit.canonical_conversion
        multipliers = values(unit_uri(unit), "#{qudt}conversionMultiplier")
        offsets = values(unit_uri(unit), "#{qudt}conversionOffset")
        expected_offsets =
          conversion.nil? || conversion.offset.nil? || conversion.offset == "0" ? [] : [conversion.offset]

        expect(multipliers).to eq(conversion ? [conversion.factor] : [])
        expect(offsets).to eq(expected_offsets)
      end
    end

    it "links a unit to the dimension vectors of its quantity kinds" do
      temperature = database.quantities.find do |quantity|
        (quantity.identifiers || []).any? { |i| i.id == "q:temperature" }
      end
      dimension = database.dimensions.find do |candidate|
        (candidate.identifiers || []).any? do |i|
          i.id == temperature.dimension_reference.id
        end
      end
      vector = "#{base}dimensionvector/" \
               "#{dimension.identifiers.find { |i| i.type == 'unitsml' }.id}"

      expect(values(kelvin, "#{qudt}hasDimensionVector")).to include(vector)
    end

    it "lists a dimension vector's exponents under its quantity kind" do
      vector = "#{base}dimensionvector/d:velocity"
      speed = "#{base}quantitykind/q:speed_of_propagation_of_waves"

      expect(values(speed, "#{qudt}hasDimensionVector")).to eq([vector])
      expect(values(vector, "#{qudt}dimensionExponentForLength")).to eq(["1"])
      expect(values(vector, "#{qudt}dimensionExponentForTime")).to eq(["-1"])
      expect(values(vector, "#{qudt}dimensionExponentForMass")).to eq([])
    end

    it "keeps the affine offset of an interval-scale unit" do
      celsius = "#{base}unit/u:degree_Celsius"

      expect(values(celsius, "#{qudt}conversionMultiplier")).to eq(["1"])
      expect(values(celsius, "#{qudt}conversionOffset")).to eq(["273.15"])
    end

    it "records the schema and data versions in the provenance resource" do
      provenance = "#{base}provenance/#{Unitsdb::UNITS_DATA_VERSION}"

      expect(values(provenance, "#{described_class::SCHEMA}schemaVersion"))
        .to eq([database.schema_version])
      expect(values(provenance, "#{described_class::SCHEMA}version"))
        .to eq([Unitsdb::UNITS_DATA_VERSION])
    end

    it "is sorted, so the same database always yields the same graph" do
      expect(statements).to eq(described_class.new(database).statements)
      expect(graph.compact("#{qudt}Unit")).to eq("qudt:Unit")
      expect(graph.compact("#{base}unit/u:kelvin")).to eq("#{base}unit/u:kelvin")
    end
  end
end
