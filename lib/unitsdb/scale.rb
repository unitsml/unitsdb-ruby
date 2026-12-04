# frozen_string_literal: true

module Unitsdb
  class Scale < Lutaml::Model::Serializable
    include Unitsdb::LocalizedNames

    attribute :identifiers, Identifier, collection: true
    attribute :names, LocalizedString, collection: true
    attribute :description, LocalizedString, collection: true
    attribute :short, :string
    attribute :properties, ScaleProperties
    attribute :operations, :string, collection: true
  end

  Config.register_model(Scale, id: :scale)
end
