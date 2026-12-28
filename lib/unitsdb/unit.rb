# frozen_string_literal: true

module Unitsdb
  class Unit < Lutaml::Model::Serializable
    include Unitsdb::LocalizedNames

    attribute :identifiers, Identifier, collection: true
    attribute :short, :string
    # "historic" marks a dated realization of a unit that carries the
    # symbol of the unit in force; absent means current.
    attribute :status, :string
    attribute :root, :boolean
    attribute :prefixed, :boolean
    attribute :dimension_reference, DimensionReference
    attribute :unit_system_reference, UnitSystemReference, collection: true
    attribute :names, LocalizedString, collection: true
    attribute :symbols, SymbolPresentations, collection: true
    attribute :quantity_references, QuantityReference, collection: true
    attribute :si_derived_bases, SiDerivedBase, collection: true
    attribute :root_units, RootUnitReference, collection: true
    attribute :references, ExternalReference, collection: true
    attribute :canonical_conversion, CanonicalConversion
    attribute :logarithmic_conversion, LogarithmicConversion
    attribute :scale_reference, ScaleReference
  end

  Config.register_model(Unit, id: :unit)
end
