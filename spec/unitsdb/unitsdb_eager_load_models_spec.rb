# frozen_string_literal: true

require "spec_helper"

RSpec.describe Unitsdb do
  around do |example|
    Unitsdb::Config.with_isolated_config do
      example.run
    end
  end

  it "lists Currency and CanonicalConversion in MODELS" do
    expect(Unitsdb::MODELS).to include(:Currency, :CanonicalConversion)
  end

  it "eager-loads and registers every model in MODELS" do
    # Start from an empty registry: eager_load_models! must be able to
    # rebuild every registration from scratch (including the models only
    # reached through optional collections such as Currency).
    Unitsdb::Config.restore_state(
      registered_models: {},
      explicit_registers: {},
      context_id: nil,
    )

    described_class.eager_load_models!

    registered = Unitsdb::Config.registered_models
    Unitsdb::MODELS.each do |name|
      klass = described_class.const_get(name)
      expect(klass).to be_a(Class)
      next unless klass < Lutaml::Model::Serializable

      expect(registered.values).to include(klass)
    end
    expect(registered[:currency]).to be(Unitsdb::Currency)
    expect(registered[:canonical_conversion]).to be(Unitsdb::CanonicalConversion)
  end
end
