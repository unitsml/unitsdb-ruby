# frozen_string_literal: true

require "spec_helper"
require "unitsdb"
require "unitsdb/commands/ucum"

RSpec.describe Unitsdb::Commands::Ucum::Check do
  let(:ucum_file) { "spec/fixtures/ucum/ucum-essence.xml" }
  let(:options) do
    { database: "data", ucum_file: ucum_file, direction: "to_ucum",
      entity_type: "units" }
  end

  it "matches UnitsDB units to UCUM entities without raising" do
    expect { described_class.new(options).run }
      .to output(/UnitsDB → UCUM.*Matched: \d+/m).to_stdout
  end

  it "checks the UCUM → UnitsDB direction" do
    command = described_class.new(options.merge(direction: "from_ucum"))

    expect { command.run }
      .to output(/UCUM → UnitsDB.*Matched: \d+/m).to_stdout
  end
end
