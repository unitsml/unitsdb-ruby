# frozen_string_literal: true

require "spec_helper"

RSpec.describe Unitsdb do
  describe ".data_dir" do
    around do |example|
      previous = ENV.delete("UNITSDB_DATA_DIR")
      described_class.reset_data_dir!
      example.run
    ensure
      ENV["UNITSDB_DATA_DIR"] = previous
      described_class.reset_data_dir!
    end

    it "defaults to the gem's bundled data" do
      expect(described_class.data_dir).to end_with("/data")
      expect(File).to exist(File.join(described_class.data_dir, "units.yaml"))
    end

    it "follows UNITSDB_DATA_DIR to another checkout" do
      ENV["UNITSDB_DATA_DIR"] = "/tmp/other-checkout"
      expect(described_class.data_dir).to eq("/tmp/other-checkout")
    end
  end
end
