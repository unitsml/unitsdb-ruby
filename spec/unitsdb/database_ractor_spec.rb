# frozen_string_literal: true

require "spec_helper"

RSpec.describe Unitsdb::Database do
  # Publication and the raw dataset are process-wide state, so every
  # example starts from an empty database cache.
  around do |example|
    Unitsdb.reset_database_cache!
    example.run
  ensure
    Unitsdb.reset_database_cache!
  end

  context "with worker Ractors" do
    before do
      skip_unsupported_worker_ractor!
    end

    it "loads and queries the database in worker Ractors" do
      expected_units = Unitsdb.database.units.length
      expected_prefixes = Unitsdb.database.prefixes.length

      results = Array.new(2) do |index|
        ractor_value(
          Ractor.new(index) do |position|
            database = Unitsdb.database
            meter = database.units.find do |unit|
              unit.identifiers.any? { |identifier| identifier.id == "NISTu1" }
            end
            first_identifier = meter&.identifiers&.first
            [
              position,
              database.units.length,
              database.prefixes.length,
              first_identifier&.id,
            ]
          end,
        )
      end

      expect(results).to eq(
        [
          [0, expected_units, expected_prefixes, "NISTu1"],
          [1, expected_units, expected_prefixes, "NISTu1"],
        ],
      )
    end

    it "does not share mutable model registries across Ractors" do
      results = Array.new(2) do |index|
        ractor_value(
          Ractor.new(index) do |position|
            registry = Unitsdb::Config.registered_models
            registry[:ractor_probe] = Unitsdb::Unit if position.zero?
            [
              position,
              registry.key?(:ractor_probe),
            ]
          end,
        )
      end

      expect(results).to eq(
        [
          [0, true],
          [1, false],
        ],
      )
    end
  end

  context "with an explicit context in a worker Ractor" do
    before do
      skip_unsupported_worker_ractor!
    end

    around do |example|
      Unitsdb::Config.with_isolated_config { example.run }
    end

    let(:database_path) { Unitsdb.data_dir }

    # The externally managed context shape (`GlobalContext.create_context`):
    # a registry that maps :database to another model class. Model classes
    # are global read-only content, so this is configuration a worker can
    # honor — it substitutes nothing.
    def publish_context_with_database(id, database_class)
      Unitsdb.eager_load_models!
      registry = Lutaml::Model::TypeRegistry.new
      Unitsdb::Config.registered_models.each do |name, klass|
        registry.register(name, name == :database ? database_class : klass)
      end
      Lutaml::Model::GlobalContext.create_context(
        id: id, registry: registry, fallback_to: [:default], substitutions: [],
      )
    end

    def worker_database(context_id)
      ractor_value(
        Ractor.new(context_id) do |id|
          database = Unitsdb.database(context: id)
          meter = database.units.find do |unit|
            unit.identifiers.any? { |identifier| identifier.id == "NISTu1" }
          end
          { "class" => database.class.name, "units" => database.units.length,
            "meter" => meter&.short }
        end,
      )
    end

    # The error a worker raises for `context_id`, reported as a plain Hash.
    def worker_refusal(context_id)
      ractor_value(
        Ractor.new(context_id) do |id|
          Unitsdb.database(context: id)
          nil
        rescue Unitsdb::Errors::WorkerContextError => e
          { "class" => e.class.name, "message" => e.message }
        end,
      )
    end

    it "honors a context whose model classes the main Ractor published" do
      custom_class = Class.new(described_class)
      stub_const("WorkerContextDatabase", custom_class)
      publish_context_with_database(:worker_context, custom_class)

      main_database = Unitsdb.database(context: :worker_context)

      expect(worker_database(:worker_context)).to eq(
        "class" => "WorkerContextDatabase",
        "units" => main_database.units.length,
        "meter" => "meter",
      )
    end

    it "refuses a context that declares model type substitutions" do
      custom_unit = Class.new(Unitsdb::Unit)
      stub_const("WorkerSubstitutedUnit", custom_unit)
      Unitsdb::Config.register_model(Unitsdb::Unit, id: :unit)
      Unitsdb::Config.register_model(custom_unit, id: :worker_substituted_unit)
      Unitsdb::Config.populate_context(
        id: :worker_substituting,
        fallback_to: [Unitsdb::Config.context_id],
        substitutions: [{ from_type: :unit, to_type: :worker_substituted_unit }],
      )
      Unitsdb::Config.populate_register(
        id: :worker_substituting, fallback_to: [Unitsdb::Config.context_id],
      )

      # The main Ractor materializes the substituted model; the worker
      # cannot, so it says so instead of materializing the declared one.
      main_database = described_class.from_db(database_path,
                                              context: :worker_substituting)
      expect(main_database.units.first).to be_a(custom_unit)

      refusal = worker_refusal(:worker_substituting)
      expect(refusal.fetch("class")).to eq("Unitsdb::Errors::WorkerContextError")
      expect(refusal.fetch("message")).to include(
        "declares model type substitutions",
        "Unitsdb::Unit => WorkerSubstitutedUnit",
      )
    end

    it "refuses an explicit context the main Ractor has not published" do
      refusal = worker_refusal(:worker_unpublished)

      expect(refusal.fetch("class")).to eq("Unitsdb::Errors::WorkerContextError")
      expect(refusal.fetch("message")).to include("has not published it")
    end
  end
end
