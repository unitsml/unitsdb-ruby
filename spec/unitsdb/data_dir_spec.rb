# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Unitsdb.data_dir" do
  around do |example|
    previous = ENV.delete("UNITSDB_DATA_DIR")
    Unitsdb.reset_data_dir!
    example.run
  ensure
    ENV["UNITSDB_DATA_DIR"] = previous
    Unitsdb.reset_data_dir!
  end

  it "defaults to the gem's bundled data" do
    expect(Unitsdb.data_dir).to eq(File.join(Unitsdb.gem_dir, "data"))
  end

  it "follows UNITSDB_DATA_DIR to another checkout" do
    ENV["UNITSDB_DATA_DIR"] = "/tmp/other-checkout"
    expect(Unitsdb.data_dir).to eq("/tmp/other-checkout")
  end
end
