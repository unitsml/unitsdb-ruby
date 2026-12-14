# frozen_string_literal: true

require "spec_helper"
require "unitsdb/cli"

StubDatabase = Struct.new(:units)

RSpec.describe Unitsdb::Commands::Validate::Symbols do
  def unit(short, tokens, status: nil)
    symbols = tokens.map do |token|
      Unitsdb::SymbolPresentations.new(id: token, ascii: token)
    end
    Unitsdb::Unit.new(short: short, status: status, symbols: symbols)
  end

  def audit(*units)
    described_class.new(database: "unused").audit(units)
  end

  it "reports a token two current units claim" do
    collisions, = audit(unit("stere", %w[st]), unit("stone", %w[st]))

    expect(collisions).to eq("st" => %w[stere stone])
  end

  it "reports a historic unit claiming a current unit's token" do
    _, contested, current, historic = audit(
      unit("meter", %w[m]), unit("meter_1983", %w[m], status: "historic")
    )

    expect(contested).to eq("m" => "meter_1983")
    expect(current.map(&:short)).to eq(["meter"])
    expect(historic.map(&:short)).to eq(["meter_1983"])
  end

  it "leaves a token only a historic unit claims out of the report" do
    collisions, contested = audit(
      unit("kelvin", %w[K]), unit("kelvin_1967", %w[K degK], status: "historic")
    )

    expect(collisions).to be_empty
    expect(contested).to eq("K" => "kelvin_1967")
  end

  it "exits non-zero under --strict only when a current collision exists" do
    loading = lambda do |units|
      Class.new(described_class) do
        define_method(:load_database) { |_path = nil| StubDatabase.new(units) }
      end
    end

    collided = loading.call([unit("stere", %w[st]), unit("stone", %w[st])])
      .new(database: "unused", strict: true)
    expect { collided.run }.to raise_error(Unitsdb::Errors::ValidationError,
                                           /claimed by more than one current unit/)

    clean = loading.call([unit("meter", %w[m]), unit("meter_1983", %w[m], status: "historic")])
      .new(database: "unused", strict: true)
    expect { clean.run }.not_to raise_error
  end
end
