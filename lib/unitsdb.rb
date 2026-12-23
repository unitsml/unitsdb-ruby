# frozen_string_literal: true

require "lutaml/model"

module Unitsdb
  # Shared Ractor helpers. `Thread.current[]` storage is fiber-local and
  # isolated per Ractor, so per-thread caches stay private to a Ractor
  # without sharing mutable state between worker Ractors.
  module RactorCompat
    module_function

    # True in the main Ractor (or when Ractor is unavailable).
    def main_ractor?
      !defined?(Ractor) || Ractor.current == Ractor.main
    end

    # Per-thread and per-Ractor local hash slot.
    def local(slot)
      Thread.current[slot] ||= {}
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
  autoload :Errors, "unitsdb/errors"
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

  # Per-Ractor/per-thread memo storage. Class instance variables cannot be
  # written from a non-main Ractor, while Thread.current[] is isolated per
  # Ractor and per thread.
  CACHE_SLOT = :__unitsdb_module_cache__

  class << self
    # Returns the path to the bundled data directory containing YAML files.
    # UNITSDB_DATA_DIR points at another checkout instead — a data pull
    # request's CI sweeps its own YAML through the released model.
    def data_dir
      cache[:data_dir] ||= ENV["UNITSDB_DATA_DIR"] || File.join(gem_dir, "data")
    end

    # Forgets the resolved data directory so the next read follows
    # UNITSDB_DATA_DIR again (a switched checkout; specs).
    def reset_data_dir!
      Thread.current[CACHE_SLOT]&.delete(:data_dir)
    end

    # Returns a pre-loaded Database instance from the bundled data
    def database(context: Config.context_id)
      context_id = context.to_sym
      if Config.main_ractor?
        Config.ensure_default_context! if context_id == Config.context_id
        klass = Config.resolve_type(:database, context: context_id)
      else
        klass = Config.registered_models[:database] || Unitsdb::Database
      end
      databases[context_id] ||= klass.from_db(data_dir, context: context_id)
    end

    # Drop the memoized Database instances so the next `database` call
    # reloads from disk. Specs use this between examples.
    def reset_database_cache!
      Thread.current[CACHE_SLOT]&.delete(:databases)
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

    def cache
      RactorCompat.local(CACHE_SLOT)
    end

    def model_id_for(klass)
      klass.name.split("::").last
        .gsub(/([A-Z]+)([A-Z][a-z])/, '\1_\2')
        .gsub(/([a-z\d])([A-Z])/, '\1_\2')
        .downcase
        .to_sym
    end

    def databases
      cache[:databases] ||= {}
    end

    def gem_dir
      cache[:gem_dir] ||= File.dirname(__dir__)
    end
  end
end
