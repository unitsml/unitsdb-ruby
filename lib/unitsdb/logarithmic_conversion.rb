# frozen_string_literal: true

module Unitsdb
  # units schema 2.3.0: the logarithmic level of a unit relative to a linear
  # reference, L = coefficient * log_base(x / x0), x = x0 *
  # base^(L / coefficient), with x0 = reference_value * reference_unit (a
  # dimensionless ratio when reference_unit is absent).
  class LogarithmicConversion < Lutaml::Model::Serializable
    attribute :base, :string
    attribute :kind, :string
    attribute :coefficient, :string
    attribute :reference_unit, UnitReference
    attribute :reference_value, :string
  end

  Config.register_model(LogarithmicConversion, id: :logarithmic_conversion)
end
