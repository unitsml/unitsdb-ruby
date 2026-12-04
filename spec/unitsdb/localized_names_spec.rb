# frozen_string_literal: true

require "spec_helper"

RSpec.describe Unitsdb::LocalizedNames do
  let(:unit_hash) do
    YAML.safe_load_file(File.join(__dir__, "../../data/units.yaml"))["units"].first
  end

  it "falls back to the first name per language when no primary is flagged" do
    unit = Unitsdb::Unit.from_yaml(unit_hash.to_yaml)
    expect(unit.primary_name("en")).to eq(unit.names_for("en").first)
    expect(unit.primary_name("fr")).to eq(unit.names_for("fr").first)
  end

  it "prefers an explicitly primary name" do
    flagged = Marshal.load(Marshal.dump(unit_hash))
    flagged["names"] = [
      { "value" => "metre", "lang" => "en" },
      { "value" => "meter", "lang" => "en", "primary" => true },
    ]
    unit = Unitsdb::Unit.from_yaml(flagged.to_yaml)
    expect(unit.primary_name("en")&.value).to eq("meter")
    expect(unit.names_for("en").map(&:value)).to contain_exactly("metre", "meter")
  end
end
