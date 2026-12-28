# frozen_string_literal: true

require "spec_helper"

RSpec.describe Unitsdb::LogarithmicConversion do
  it "reads the level relation of a logarithmic unit" do
    conversion = described_class.from_yaml(<<~YAML)
      base: '10'
      kind: power
      coefficient: '10'
      reference_unit:
        type: nist
        id: NISTu14
      reference_value: '0.001'
    YAML

    expect(conversion.base).to eq("10")
    expect(conversion.kind).to eq("power")
    expect(conversion.coefficient).to eq("10")
    expect(conversion.reference_unit.id).to eq("NISTu14")
    expect(conversion.reference_value).to eq("0.001")
  end

  it "leaves the reference out for a ratio of the same quantity" do
    conversion = described_class.from_yaml(<<~YAML)
      base: e
      kind: field
      coefficient: '1'
    YAML

    expect(conversion.base).to eq("e")
    expect(conversion.reference_unit).to be_nil
    expect(conversion.reference_value).to be_nil
  end

  it "is carried on a unit record and round-trips through YAML" do
    unit = Unitsdb::Unit.from_yaml(<<~YAML)
      identifiers:
      - type: unitsml
        id: u:decibel
      names:
      - value: decibel
        lang: en
      logarithmic_conversion:
        base: '10'
        kind: power
        coefficient: '10'
    YAML

    expect(unit.logarithmic_conversion.coefficient).to eq("10")
    expect(unit.to_yaml).to be_yaml_equivalent_to(<<~YAML)
      identifiers:
      - type: unitsml
        id: u:decibel
      names:
      - value: decibel
        lang: en
      logarithmic_conversion:
        base: '10'
        kind: power
        coefficient: '10'
    YAML
  end
end
