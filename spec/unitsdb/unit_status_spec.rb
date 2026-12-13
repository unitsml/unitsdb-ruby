# frozen_string_literal: true

require "spec_helper"

RSpec.describe Unitsdb::Unit do
  # Data v2.2.4: a dated realization of a unit carries the symbol of the
  # unit in force and is told apart by `status: historic`; a current unit
  # carries no status at all.
  it "reads the status of a dated realization" do
    unit = described_class.from_yaml(<<~YAML)
      short: meter_1983
      status: historic
      root: true
    YAML
    expect(unit.status).to eq("historic")
    expect(unit.to_yaml).to include("status: historic")
  end

  it "leaves a current unit unmarked" do
    unit = described_class.from_yaml(<<~YAML)
      short: meter
      root: true
    YAML
    expect(unit.status).to be_nil
    expect(unit.to_yaml).not_to include("status")
  end
end
