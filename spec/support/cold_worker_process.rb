# frozen_string_literal: true

require "open3"
require "json"
require "rbconfig"

# Runs the cold-worker probe in a fresh process.
#
# The cold-start contract is about a process whose main Ractor loaded
# nothing: no model, no dataset, no context. An in-process example cannot
# reconstruct that once the suite has run — the worker examples in
# `spec/unitsdb/database_ractor_spec.rb` warm `Unitsdb.database` in their
# main Ractor first — so the probe is a fresh interpreter reporting what its
# worker Ractor did before the main Ractor touched the database.
#
# One probe run: it pays two dataset loads, and every example reads the same
# report.
module ColdWorkerProcess
  DEFAULT_TIMEOUT = 600

  # Reports, as a Hash:
  #
  # * "cold" — what one cold worker built and answered, plus the two facts
  #   that make it a cold worker: it found no published raw dataset
  #   ("shared_raw"), and how long its own load took ("seconds");
  # * "expected" — the main Ractor's database and query results, built after
  #   the worker finished, for comparison.
  PROBE = <<~RUBY
    require "json"
    require "unitsdb"

    # Defined before the worker starts: a worker Ractor can call a method
    # the main Ractor defined (methods are global read-only content), so
    # both Ractors report through one description.
    module ColdWorkerReport
      def self.describe_database(database)
        {
          "classes" => {
            "database" => database.class.name,
            "unit" => database.units.first.class.name,
            "prefix" => database.prefixes.first.class.name,
          },
          "schema_version" => database.schema_version,
          "version" => database.version,
          "counts" => {
            "units" => database.units.length,
            "prefixes" => database.prefixes.length,
            "quantities" => database.quantities.length,
            "dimensions" => database.dimensions.length,
            "unit_systems" => database.unit_systems.length,
            "currencies" => database.currencies.length,
            "scales" => database.scales.length,
          },
        }
      end

      def self.describe_queries(database)
        meter = database.find_by_type(id: "NISTu1", type: :units)
        {
          "meter_short" => meter&.short,
          "meter_names" => meter&.names&.map(&:value),
          "by_id" => database.get_by_id(id: "NISTu1")&.short,
          "by_symbol" => database.find_by_symbol("m", :units).map(&:short).sort,
          "search" => database.search(text: "kelvin").map(&:short).sort,
          "currency_alpha" => currency_ids(database.find_by_code(:eur)),
          "currency_numeric" => currency_ids(database.find_by_numeric(978)),
        }
      end

      # Currencies carry no short name: their ISO 4217 identifiers do.
      def self.currency_ids(currency)
        currency&.identifiers&.map(&:id)
      end
    end

    value = lambda do |ractor|
      Ractor.method_defined?(:value) ? ractor.value : ractor.take
    end

    # The worker runs before any other main-Ractor call, so the only state
    # behind it is what `require "unitsdb"` published.
    cold = value.call(Ractor.new do
      shared = Unitsdb::Global.raw_database
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      database = Unitsdb.database
      {
        "shared_raw" => !shared.nil?,
        "seconds" => Process.clock_gettime(Process::CLOCK_MONOTONIC) - started,
        "database" => ColdWorkerReport.describe_database(database),
        "queries" => ColdWorkerReport.describe_queries(database),
      }
    end)

    main_database = Unitsdb.database
    puts JSON.generate(
      "cold" => cold,
      "expected" => {
        "database" => ColdWorkerReport.describe_database(main_database),
        "queries" => ColdWorkerReport.describe_queries(main_database),
      },
    )
  RUBY

  module_function

  # The probe report, launching the fresh process once. A failure is
  # remembered too: the probe's timeout is minutes long, and the examples
  # after the first must not each repay it.
  def report(timeout: DEFAULT_TIMEOUT)
    raise @failure if @failure

    @report ||= launch(timeout: timeout)
  rescue StandardError => e
    @failure = e
    raise
  end

  def launch(timeout:)
    Open3.popen3(RbConfig.ruby, "-I", lib_dir, "-e", PROBE) do |stdin, stdout, stderr, wait|
      stdin.close
      capture(stdout, stderr, wait, timeout)
    end
  end

  def capture(stdout, stderr, wait, timeout)
    output = Thread.new { stdout.read }
    errors = Thread.new { stderr.read }
    finish(wait, timeout)
    verify!(output.value, errors.value, wait)
    JSON.parse(output.value.lines.last)
  end

  def finish(wait, timeout)
    return if wait.join(timeout)

    Process.kill("KILL", wait.pid)
    raise "cold worker probe timed out after #{timeout}s"
  end

  def verify!(output, errors, wait)
    return if wait.value.success?

    raise "cold worker probe failed:\n#{output}\n#{errors}"
  end

  def lib_dir
    File.expand_path("../../lib", __dir__)
  end
end
