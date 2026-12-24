# frozen_string_literal: true

require "spec_helper"

RSpec.describe Unitsdb::Config do
  let(:database_path) { File.join(__dir__, "../../data") }

  around do |example|
    described_class.with_isolated_config do
      example.run
    end
  ensure
    %i[custom_unitsdb custom_unitsdb_with_register].each do |id|
      Lutaml::Model::GlobalRegister.unregister(id)
    rescue StandardError
      nil
    end
    Unitsdb.reset_database_cache!
  end

  it "builds a custom context without implicitly using it as a register" do
    stub_const("CustomContextUnit", Class.new(Unitsdb::Unit))

    described_class.register_model(Unitsdb::Unit, id: :unit)
    described_class.register_model(CustomContextUnit, id: :custom_unit)

    described_class.populate_context(
      id: :custom_unitsdb,
      fallback_to: [described_class.context_id],
      substitutions: [
        { from_type: :unit, to_type: :custom_unit },
      ],
    )

    db = Unitsdb::Database.from_db(database_path, context: :custom_unitsdb)
    context = described_class.context(:custom_unitsdb)

    expect(context).not_to be_nil
    expect(context.substitutions.length).to eq(1)
    expect(described_class.register_id_for(:custom_unitsdb)).to be_nil
    expect(db.units.first).to be_a(Unitsdb::Unit)
    expect(db.units.first).not_to be_a(CustomContextUnit)
    expect(db.get_by_id(id: "NISTu1")).to be_a(Unitsdb::Unit)
  end

  it "uses a custom context as a register after explicit register population" do
    stub_const("CustomContextUnitWithRegister", Class.new(Unitsdb::Unit))

    described_class.register_model(Unitsdb::Unit, id: :unit)
    described_class.register_model(CustomContextUnitWithRegister,
                                   id: :custom_unit_with_register)

    described_class.populate_context(
      id: :custom_unitsdb_with_register,
      fallback_to: [described_class.context_id],
      substitutions: [
        { from_type: :unit, to_type: :custom_unit_with_register },
      ],
    )

    described_class.populate_register(
      id: :custom_unitsdb_with_register,
      fallback_to: [described_class.context_id],
    )

    db = Unitsdb::Database.from_db(database_path,
                                   context: :custom_unitsdb_with_register)

    expect(described_class.register_id_for(:custom_unitsdb_with_register)).not_to be_nil
    expect(db.units.first).to be_a(CustomContextUnitWithRegister)
  end

  describe "compatibility" do
    it "uses eagerly loaded core models without a bootstrap manifest" do
      expect(described_class.const_defined?(:CORE_MODEL_CONSTANTS, false)).to be(false)
      expect(Unitsdb.respond_to?(:load_core_models!)).to be(false)
      expect(described_class.build_registry).to be_a(Lutaml::Model::TypeRegistry)
      expect(described_class.registered_models[:database]).to be(Unitsdb::Database)
      expect(described_class.context).not_to be_nil
      expect(described_class.resolve_type(:database)).to be(Unitsdb::Database)
    end

    it "keeps the legacy model registration interface available on Config" do
      stub_const("LegacyConfiguredUnit", Class.new(Unitsdb::Unit))

      described_class.models = { unit: LegacyConfiguredUnit }

      expect(described_class.model_for(:unit)).to be(LegacyConfiguredUnit)
      expect(described_class.registered_models[:unit]).to be(LegacyConfiguredUnit)
    end
  end

  describe ".context" do
    it "rebuilds an existing context when re-populated" do
      initial_context = described_class.context
      rebuilt_context = described_class.populate_context(id: described_class.context_id)

      expect(rebuilt_context).not_to equal(initial_context)
      expect(described_class.find_context(described_class.context_id)).to equal(rebuilt_context)
    end
  end

  describe "worker context policy" do
    it "honors a context that declares no substitution" do
      described_class.populate_context(
        id: :worker_plain_context, fallback_to: [described_class.context_id],
      )

      expect(described_class.worker_honors_context?(:worker_plain_context)).to be(true)
      expect { described_class.verify_worker_context!(:worker_plain_context) }
        .not_to raise_error
    end

    it "honors the default context before the main Ractor publishes it" do
      # A cold worker's own default context: nothing is published yet, and
      # the worker still has to be able to load.
      expect(described_class.worker_honors_context?(described_class.context_id))
        .to be(true)
    end

    it "refuses a context that declares model type substitutions" do
      stub_const("PolicySubstitutedUnit", Class.new(Unitsdb::Unit))
      described_class.register_model(Unitsdb::Unit, id: :unit)
      described_class.register_model(PolicySubstitutedUnit, id: :policy_substituted_unit)
      described_class.populate_context(
        id: :policy_substituting,
        fallback_to: [described_class.context_id],
        substitutions: [{ from_type: :unit, to_type: :policy_substituted_unit }],
      )

      expect(described_class.worker_honors_context?(:policy_substituting)).to be(false)
      expect { described_class.verify_worker_context!(:policy_substituting) }
        .to raise_error(
          Unitsdb::Errors::WorkerContextError,
          /declares model type substitutions \(Unitsdb::Unit => PolicySubstitutedUnit\)/,
        )
    end

    it "refuses an explicit context the main Ractor has not published" do
      expect { described_class.verify_worker_context!(:policy_unpublished) }
        .to raise_error(
          Unitsdb::Errors::WorkerContextError,
          /has not published it/,
        )
    end

    it "refuses the default context once it declares substitutions" do
      # Substituting the default context makes even `Unitsdb.database` in a
      # worker unhonorable: the main Ractor would build other models.
      stub_const("DefaultSubstitutedUnit", Class.new(Unitsdb::Unit))
      described_class.register_model(Unitsdb::Unit, id: :unit)
      described_class.register_model(DefaultSubstitutedUnit, id: :default_substituted_unit)
      described_class.populate_context(
        id: described_class.context_id,
        fallback_to: [:default],
        substitutions: [{ from_type: :unit, to_type: :default_substituted_unit }],
      )

      expect(described_class.worker_honors_context?(described_class.context_id))
        .to be(false)
    end
  end

  describe ".database integration" do
    it "does not auto-create third-party contexts" do
      expect(described_class).not_to receive(:context).with(:unitsml_ruby)
      allow(described_class).to receive(:resolve_type)
        .with(:database, context: :unitsml_ruby)
        .and_return(Unitsdb::Database)
      allow(Unitsdb::Database).to receive(:from_db).and_return(:foreign_context_db)

      expect(Unitsdb.database(context: :unitsml_ruby)).to eq(:foreign_context_db)
    end

    it "loads bundled data through a pre-populated custom context" do
      stub_const("CustomDatabaseUnit", Class.new(Unitsdb::Unit))

      described_class.register_model(CustomDatabaseUnit, id: :custom_database_unit)
      described_class.populate_context(
        id: :custom_unitsdb_database,
        fallback_to: [described_class.context_id],
        substitutions: [
          { from_type: :unit, to_type: :custom_database_unit },
        ],
      )
      described_class.populate_register(
        id: :custom_unitsdb_database,
        fallback_to: [described_class.context_id],
      )

      db = Unitsdb.database(context: :custom_unitsdb_database)

      expect(db).to be_a(Unitsdb::Database)
      expect(db.units.first).to be_a(CustomDatabaseUnit)
    end
  end
end
