# frozen_string_literal: true

require "spec_helper"

RSpec.describe Unitsdb::Global do
  around do |example|
    Unitsdb.reset_database_cache!
    example.run
  ensure
    Unitsdb.reset_database_cache!
  end

  def ractor_value(ractor)
    Ractor.method_defined?(:value) ? ractor.value : ractor.take
  end

  describe ".raw_database" do
    it "publishes one shareable raw dataset" do
      raw = described_class.raw_database
      expect(raw).to be_frozen
      expect(Ractor.shareable?(raw)).to be(true) if defined?(Ractor)
      expect(raw["units"].length).to eq(Unitsdb.database.units.length)
    end

    it "is read by a worker Ractor without reloading the YAML" do
      raw = described_class.raw_database
      skip "Ractor is required" unless defined?(Ractor) && Ractor.respond_to?(:new)

      expect(ractor_value(Ractor.new(raw) { |data| data["units"].length }))
        .to eq(raw["units"].length)
    end

    it "builds typed databases from the shared raw data" do
      raw = described_class.raw_database

      expect(Unitsdb.database.units.length).to eq(raw["units"].length)
    end
  end
end
