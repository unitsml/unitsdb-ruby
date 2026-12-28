# frozen_string_literal: true

require "lutaml/model"

module Unitsdb
  # Shared Ractor helpers. The main-Ractor check is used to keep LutaML's
  # compiled default methods read-only in worker Ractors.
  module RactorCompat
    module_function

    # True in the main Ractor (or when Ractor is unavailable).
    def main_ractor?
      !defined?(Ractor) || Ractor.current == Ractor.main
    end
  end

  # Ruby 4.1 forbids class_eval on classes created by the main Ractor.
  # Lutaml's per-Ractor default-method caches miss the method the main
  # Ractor already compiled and recompile it; reuse the existing method
  # when present so worker Ractors stay read-only.
  module LutamlRactorDefaultsCompat
    def compiled_state_defaults_name!(register_id)
      method_name = :"__init_state_defaults_#{register_id}"
      return method_name if method_defined?(method_name)

      super
    end

    def sparse_state_defaults_name!(register_id)
      method_name = :"__init_sparse_state_defaults_#{register_id}"
      return method_name if method_defined?(method_name)

      super
    end

    def walk_state_defaults_name!(register_id)
      method_name = :"__init_walk_state_defaults_#{register_id}"
      return method_name if method_defined?(method_name)

      super
    end

    def self.prewarm(klass)
      return unless RactorCompat.main_ractor?
      return unless klass.is_a?(Class) &&
        klass <= ::Lutaml::Model::Serializable

      klass.compiled_state_defaults_name!(:default)
      klass.sparse_state_defaults_name!(:default)
      klass.walk_state_defaults_name!(:default)
    end
  end

  Lutaml::Model::Serialize::ClassMethods.prepend(LutamlRactorDefaultsCompat)
  # All model constants are autoloaded from their respective files.
  # Config.build_registry triggers `eager_load_models!` so the type
  # registry is complete before iteration — otherwise autoload would
  # leave unreferenced models (Scale, Qudt*, Ucum*) unregistered.

  autoload :Config, "unitsdb/config"
  autoload :Context, "unitsdb/context"
  autoload :Errors, "unitsdb/errors"
  autoload :Global, "unitsdb/global"
  autoload :Utils, "unitsdb/utils"
  autoload :Database, "unitsdb/database"

  # Leaf models
  autoload :Identifier, "unitsdb/identifier"
  autoload :LocalizedString, "unitsdb/localized_string"
  autoload :LocalizedNames, "unitsdb/localized_names"
  autoload :SymbolPresentations, "unitsdb/symbol_presentations"
  autoload :ScaleProperties, "unitsdb/scale_properties"

  # Reference models
  autoload :UnitReference, "unitsdb/unit_reference"
  autoload :PrefixReference, "unitsdb/prefix_reference"
  autoload :QuantityReference, "unitsdb/quantity_reference"
  autoload :DimensionReference, "unitsdb/dimension_reference"
  autoload :UnitSystemReference, "unitsdb/unit_system_reference"
  autoload :ScaleReference, "unitsdb/scale_reference"
  autoload :ExternalReference, "unitsdb/external_reference"
  autoload :RootUnitReference, "unitsdb/root_unit_reference"
  autoload :CanonicalConversion, "unitsdb/canonical_conversion"
  autoload :LogarithmicConversion, "unitsdb/logarithmic_conversion"
  autoload :SiDerivedBase, "unitsdb/si_derived_base"
  autoload :DimensionDetails, "unitsdb/dimension_details"

  # Entity models
  autoload :Dimension, "unitsdb/dimension"
  autoload :Prefix, "unitsdb/prefix"
  autoload :Currency, "unitsdb/currency"
  autoload :UnitSystem, "unitsdb/unit_system"
  autoload :Quantity, "unitsdb/quantity"
  autoload :Scale, "unitsdb/scale"
  autoload :Unit, "unitsdb/unit"

  # Collection container models
  autoload :Dimensions, "unitsdb/dimensions"
  autoload :Prefixes, "unitsdb/prefixes"
  autoload :Quantities, "unitsdb/quantities"
  autoload :Scales, "unitsdb/scales"
  autoload :UnitSystems, "unitsdb/unit_systems"
  autoload :Units, "unitsdb/units"

  # QUDT vocabulary models — all defined in unitsdb/qudt.rb
  autoload :QudtUnit, "unitsdb/qudt"
  autoload :QudtQuantityKind, "unitsdb/qudt"
  autoload :QudtDimensionVector, "unitsdb/qudt"
  autoload :QudtSystemOfUnits, "unitsdb/qudt"
  autoload :QudtPrefix, "unitsdb/qudt"
  autoload :QudtVocabularies, "unitsdb/qudt"

  # UCUM XML models — all defined in unitsdb/ucum.rb
  autoload :UcumBaseUnit, "unitsdb/ucum"
  autoload :UcumPrefixValue, "unitsdb/ucum"
  autoload :UcumPrefix, "unitsdb/ucum"
  autoload :UcumUnitValueFunction, "unitsdb/ucum"
  autoload :UcumUnitValue, "unitsdb/ucum"
  autoload :UcumUnit, "unitsdb/ucum"
  autoload :UcumNamespace, "unitsdb/ucum"
  autoload :UcumFile, "unitsdb/ucum"

  autoload :Cli, "unitsdb/cli"
  autoload :Commands, "unitsdb/commands"

  # Define the Context and Global classes before worker Ractors start: a
  # worker Ractor cannot define a class inside a module the main Ractor made.
  Context.name
  Global.name

  # Constants eagerly loaded so Lutaml::Model type registrations are
  # complete before Config.build_registry iterates them. Listed
  # explicitly so unreferenced models (Scale, Qudt*, Ucum*) still
  # register themselves via their file-bottom `Config.register_model`
  # calls.
  MODELS = %i[
    Identifier
    LocalizedString
    SymbolPresentations
    ScaleProperties
    UnitReference
    PrefixReference
    QuantityReference
    DimensionReference
    UnitSystemReference
    ScaleReference
    ExternalReference
    RootUnitReference
    CanonicalConversion
    LogarithmicConversion
    SiDerivedBase
    DimensionDetails
    Dimension
    Prefix
    Currency
    UnitSystem
    Quantity
    Scale
    Unit
    Dimensions
    Prefixes
    Quantities
    Scales
    UnitSystems
    Units
    Database
    QudtUnit
    QudtQuantityKind
    QudtDimensionVector
    QudtSystemOfUnits
    QudtPrefix
    QudtVocabularies
    UcumBaseUnit
    UcumPrefixValue
    UcumPrefix
    UcumUnitValueFunction
    UcumUnitValue
    UcumUnit
    UcumNamespace
    UcumFile
  ].freeze

  # Mutable per-thread/per-Ractor state lives in Unitsdb::Context. This
  # module keeps only the global, read-only API surface.
  class << self
    # Returns the path to the bundled data directory containing YAML files.
    # UNITSDB_DATA_DIR points at another checkout instead — a data pull
    # request's CI sweeps its own YAML through the released model.
    def data_dir
      Context.current.data_dir
    end

    # Forgets the resolved data directory so the next read follows
    # UNITSDB_DATA_DIR again (a switched checkout; specs).
    def reset_data_dir!
      Context.current.reset_data_dir!
    end

    # Returns a pre-loaded Database instance from the bundled data
    def database(context: Config.context_id)
      context_id = context.to_sym
      klass = if Config.main_ractor?
                Config.ensure_default_context! if context_id == Config.context_id
                Config.resolve_type(:database, context: context_id)
              else
                worker_database_class(context_id)
              end
      Context.current.databases[context_id] ||=
        klass.from_db(data_dir, context: context_id, raw: Global.raw_database(data_dir))
    end

    # Drop the memoized Database instances so the next `database` call
    # reloads from disk. Specs use this between examples.
    def reset_database_cache!
      Context.current.reset_database_cache!
    end

    # Force every autoloaded model to load AND register itself with
    # Config. The per-file `Config.register_model(Class, id: :foo)`
    # calls at file-bottom run the first time a model loads, but
    # `Config.capture_state` / `restore_state` can wipe those entries
    # between tests. Re-registering here makes the registry
    # self-healing across snapshot/restore cycles.
    def eager_load_models!
      MODELS.each do |sym|
        klass = const_get(sym)
        next unless klass.is_a?(Class) && klass < ::Lutaml::Model::Serializable

        Config.register_model(klass, id: model_id_for(klass))
      end
    end

    private

    # The Database model class a worker Ractor materializes for
    # `context_id`. Model classes are global read-only content, so the
    # context configuration the main Ractor published is honored wherever
    # the worker can read it; otherwise — a cold start, or a Ruby whose
    # workers cannot read published context configuration — the worker
    # falls back to its own registry entry and then to the declared model.
    # A context the worker cannot see is refused later, in
    # `Database.from_db`.
    def worker_database_class(context_id)
      Config.worker_resolved_type(:database, context_id) ||
        Config.registered_models[:database] || Database
    end

    def model_id_for(klass)
      klass.name.split("::").last
        .gsub(/([A-Z]+)([A-Z][a-z])/, '\1_\2')
        .gsub(/([a-z\d])([A-Z])/, '\1_\2')
        .downcase
        .to_sym
    end
  end
end

# Load the Context class in the main Ractor at require time; each thread
# and Ractor still creates its own instance through Context.current.
Unitsdb::Context
