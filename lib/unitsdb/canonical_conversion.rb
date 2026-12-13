module Unitsdb
  class CanonicalConversion < Lutaml::Model::Serializable
    attribute :factor, :string
    attribute :offset, :string
    attribute :root_units, RootUnitReference, collection: true

    # The schema requires root_units on every canonical conversion; a
    # dimensionless target (percent, permille) carries an empty
    # composition, which the default mapping would drop on output.
    key_value do
      map :factor, to: :factor
      map :offset, to: :offset
      map :root_units, to: :root_units, render_empty: :as_empty
    end
  end

  Config.register_model(CanonicalConversion, id: :canonical_conversion)
end
