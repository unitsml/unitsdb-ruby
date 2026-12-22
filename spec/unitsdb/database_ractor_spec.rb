# frozen_string_literal: true

require "spec_helper"

RSpec.describe Unitsdb::Database do
  context "with worker Ractors" do
    before do
      skip "Ractor is required" unless defined?(Ractor) && Ractor.respond_to?(:new)
    end

    around do |example|
      Unitsdb.reset_database_cache!
      Lutaml::Model::GlobalContext.reset!
      example.run
    ensure
      Unitsdb.reset_database_cache!
      Lutaml::Model::GlobalContext.reset!
    end

    def ractor_value(ractor)
      ractor.respond_to?(:value) ? ractor.value : ractor.take
    end

    it "loads and queries the database in worker Ractors" do
      expected_units = Unitsdb.database.units.length
      expected_prefixes = Unitsdb.database.prefixes.length

      results = Array.new(2) do |index|
        Ractor.new(index) do |position|
          database = Unitsdb.database
          meter = database.units.find do |unit|
            unit.identifiers.any? { |identifier| identifier.id == "NISTu1" }
          end
          first_identifier = meter&.identifiers&.first
          [
            position,
            database.units.length,
            database.prefixes.length,
            first_identifier&.id,
          ]
        end
      end.map { |ractor| ractor_value(ractor) }

      expect(results).to eq(
        [
          [0, expected_units, expected_prefixes, "NISTu1"],
          [1, expected_units, expected_prefixes, "NISTu1"],
        ],
      )
    end

    it "does not share mutable model registries across Ractors" do
      results = Array.new(2) do |index|
        Ractor.new(index) do |position|
          registry = Unitsdb::Config.registered_models
          registry[:ractor_probe] = Class.new(Unitsdb::Unit) if position.zero?
          [
            position,
            registry.key?(:ractor_probe),
          ]
        end
      end.map { |ractor| ractor_value(ractor) }

      expect(results).to eq(
        [
          [0, true],
          [1, false],
        ],
      )
    end
  end
end
