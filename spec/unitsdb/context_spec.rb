# frozen_string_literal: true

require "spec_helper"

RSpec.describe Unitsdb::Context do
  def ractor_value(ractor)
    ractor.respond_to?(:value) ? ractor.value : ractor.take
  end

  around do |example|
    Unitsdb::Config.with_isolated_config do
      example.run
    end
  ensure
    Unitsdb.reset_database_cache!
  end

  it "returns one Context per thread" do
    main = described_class.current
    other = Thread.new { described_class.current }.value

    expect(described_class.current).to equal(main)
    expect(other).not_to equal(main)
    expect(other.registered_models).not_to equal(main.registered_models)
  end

  it "shares the thread Context across fibers" do
    main = described_class.current

    expect(Fiber.new { described_class.current }.resume).to equal(main)
  end

  it "gives each worker Ractor its own Context" do
    skip "Ractor is required" unless defined?(Ractor) && Ractor.respond_to?(:new)

    results = Array.new(2) do |index|
      ractor_value(
        Ractor.new(index, described_class) do |position, context_class|
          context = context_class.current
          context.registered_models[:context_probe] = position if position.zero?
          [
            position,
            context.equal?(context_class.current),
            context.registered_models.key?(:context_probe),
          ]
        end,
      )
    end

    expect(results).to eq([[0, true, true], [1, true, false]])
    expect(described_class.current.registered_models).not_to have_key(:context_probe)
  end

  it "owns the memoized database and path caches" do
    context = described_class.current

    expect(context.databases).to be_a(Hash)
    expect(context.data_dir).to eq(Unitsdb.data_dir)
    expect(context.gem_dir).to eq(File.expand_path("../..", __dir__))

    context.databases[:probe] = :probe
    context.reset_database_cache!
    expect(context.databases).to be_empty
  end

  it "backs Config state with the current Context" do
    context = described_class.current

    expect(Unitsdb::Config.registered_models).to equal(context.registered_models)
    expect(Unitsdb::Config.explicit_registers).to equal(context.explicit_registers)
    expect(Unitsdb::Config.context_id).to eq(context.context_id)
  end
end
