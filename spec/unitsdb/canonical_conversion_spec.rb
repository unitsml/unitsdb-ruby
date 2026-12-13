# frozen_string_literal: true

require "spec_helper"

RSpec.describe Unitsdb::CanonicalConversion do
  # Data v2.2.3 (percent, permille, permyriad, parts_per_billion, karat):
  # a dimensionless target carries an empty root_units composition. The
  # schema requires the key, so the model must render it, not drop it.
  it "renders the required empty root_units composition" do
    conversion = described_class.from_yaml(
      <<~YAML,
        factor: "1/100"
        root_units: []
      YAML
    )
    expect(conversion.to_yaml).to match(/^root_units: \[\]/)
  end
end
