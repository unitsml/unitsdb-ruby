# frozen_string_literal: true

require "spec_helper"
require "unitsdb"
require "unitsdb/commands/ucum"

RSpec.describe Unitsdb::Commands::Ucum::Matcher do
  let(:ucum_file) { "spec/fixtures/ucum/ucum-essence.xml" }
  let(:database) { Unitsdb::Database.from_db("data") }
  let(:entities) do
    ucum = Unitsdb::Commands::Ucum::XmlParser.parse_ucum_file(ucum_file)
    Unitsdb::Commands::Ucum::XmlParser.get_entities_from_ucum("units", ucum)
  end

  it "matches an Array of UnitsDB units to UCUM entities" do
    matches, missing, unmatched = described_class.match_db_to_ucum(
      "units", entities, database.units
    )

    expect(matches.size + missing.size + unmatched.size)
      .to eq(database.units.size)
  end
end
