# frozen_string_literal: true

require "spec_helper"
require "fileutils"
require "json"
require "open3"
require "rbconfig"
require "tmpdir"

RSpec.describe Unitsdb::Global do
  around do |example|
    Unitsdb.reset_database_cache!
    example.run
  ensure
    Unitsdb.reset_database_cache!
  end

  def ractor_value(ractor)
    Ractor.method_defined?(:value) ? ractor.value : ractor.take
  end

  # Publication is process-wide state, so a cold main/worker ordering can
  # only be observed in a process that has not warmed the dataset yet.
  def run_fresh_ruby(script)
    lib = File.expand_path("../../lib", __dir__)
    Open3.capture3(RbConfig.ruby, "-I", lib, "-e", script)
  end

  def fresh_ruby_json(script)
    stdout, stderr, status = run_fresh_ruby(script)
    raise "fresh-process probe failed:\n#{stderr}" unless status.success?

    JSON.parse(stdout)
  end

  def warmup_order_probe
    fresh_ruby_json(<<~RUBY)
      require "json"
      require "unitsdb"

      value = ->(ractor) { Ractor.method_defined?(:value) ? ractor.value : ractor.take }

      cold_raw = value.call(Ractor.new { Unitsdb::Global.raw_database })
      cold_units = value.call(Ractor.new { Unitsdb.database.units.length })

      published = Unitsdb::Global.raw_database
      warm = value.call(Ractor.new(published) do |entry|
        [Unitsdb::Global.raw_database.equal?(entry), entry["units"].length]
      end)

      puts JSON.generate(
        cold_raw_nil: cold_raw.nil?,
        cold_units: cold_units,
        warm_shared: warm[0],
        warm_units: warm[1],
      )
    RUBY
  end

  def concurrent_publication_probe
    run_fresh_ruby(<<~RUBY)
      require "json"
      require "unitsdb"

      threads = Array.new(4) { Thread.new { Unitsdb::Global.raw_database } }
      datasets = threads.map(&:value)

      puts JSON.generate(
        identical: datasets.map(&:object_id).uniq.length == 1,
        frozen: datasets.all?(&:frozen?),
        shareable: datasets.all? { |dataset| Ractor.shareable?(dataset) },
        unit_count: datasets.first["units"].length,
      )
    RUBY
  end

  def worker_shares_published?(raw)
    ractor_value(Ractor.new(raw) do |published|
      Unitsdb::Global.raw_database.equal?(published)
    end)
  end

  # Copies the dataset to a different path and returns the dataset loaded
  # for that path plus the published dataset afterwards.
  def load_other_path
    Dir.mktmpdir do |dir|
      other_path = File.join(dir, "unitsdb-data")
      FileUtils.cp_r(Unitsdb.data_dir, other_path)
      [described_class.raw_database(other_path), described_class.raw_database]
    end
  end

  describe ".raw_database" do
    it "publishes one shareable raw dataset" do
      raw = described_class.raw_database
      expect(raw).to be_frozen
      expect(Ractor.shareable?(raw)).to be(true) if defined?(Ractor)
      expect(raw["units"].length).to eq(Unitsdb.database.units.length)
    end

    it "is read by a worker Ractor without reloading the YAML" do
      raw = described_class.raw_database
      skip "Ractor is required" unless defined?(Ractor) && Ractor.respond_to?(:new)

      expect(ractor_value(Ractor.new(raw) { |data| data["units"].length }))
        .to eq(raw["units"].length)
    end

    it "builds typed databases from the shared raw data" do
      raw = described_class.raw_database

      expect(Unitsdb.database.units.length).to eq(raw["units"].length)
    end

    it "stores the path and dataset as one frozen shareable entry" do
      raw = described_class.raw_database
      entry = described_class.const_get(:RAW_DATABASE)

      expect(entry).to be_frozen
      expect(entry[0]).to eq(File.expand_path(Unitsdb.data_dir.to_s))
      expect(entry[1]).to equal(raw)
      expect(Ractor.shareable?(entry)).to be(true) if defined?(Ractor)
    end

    it "reuses the published entry on later calls" do
      first = described_class.raw_database

      expect(described_class.raw_database).to equal(first)
    end

    it "keeps the first published entry when main loads another path" do
      first = described_class.raw_database
      other, published = load_other_path

      expect(other).not_to equal(first)
      expect(published).to equal(first)
      expect(described_class.const_get(:RAW_DATABASE)[1]).to equal(first)
    end

    it "shares the published dataset with a worker spawned after warmup" do
      raw = described_class.raw_database
      skip "Ractor is required" unless defined?(Ractor) && Ractor.respond_to?(:new)

      expect(worker_shares_published?(raw)).to be(true)
    end

    it "gives a worker spawned before main warmup nil, then shares data" do
      skip "Ractor is required" unless defined?(Ractor) && Ractor.respond_to?(:new)

      result = warmup_order_probe
      units = described_class.raw_database["units"].length

      expect(result).to eq(
        "cold_raw_nil" => true, "cold_units" => units,
        "warm_shared" => true, "warm_units" => units
      )
    end

    it "publishes once for concurrent main first calls without warnings" do
      skip "Ractor is required" unless defined?(Ractor)

      stdout, stderr, status = concurrent_publication_probe
      expect(status).to be_success
      expect(stderr).not_to include("already initialized constant")
      expect(JSON.parse(stdout)).to eq(
        "identical" => true, "frozen" => true, "shareable" => true,
        "unit_count" => described_class.raw_database["units"].length
      )
    end
  end
end
