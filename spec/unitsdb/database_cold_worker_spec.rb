# frozen_string_literal: true

require "spec_helper"

# The cold-start contract, in a fresh process: a worker Ractor that loads
# `Unitsdb.database` with nothing warmed in the main Ractor — no model, no
# published dataset, no context — builds the same database and answers the
# same queries as the main Ractor does.
#
# Each example reads the same probe report (see ColdWorkerProcess): the
# probe pays two full dataset loads once per process.
RSpec.describe Unitsdb::Database do
  before do
    skip_unsupported_cold_worker!
  end

  let(:report) { ColdWorkerProcess.report }

  it "loads the database in a cold worker Ractor" do
    expect(report.dig("cold", "database")).to eq(report.dig("expected", "database"))
  end

  it "answers database queries in a cold worker Ractor" do
    expect(report.dig("cold", "queries")).to eq(report.dig("expected", "queries"))
  end

  it "reads no dataset published by the main Ractor" do
    # The worker ran before any main-Ractor load, so it found nothing
    # published and loaded the YAML itself — that is what makes this a
    # cold worker rather than a warm one.
    expect(report.dig("cold", "shared_raw")).to be(false)
  end

  it "loads in bounded time" do
    expect(report.dig("cold", "seconds")).to be < 120
  end
end
