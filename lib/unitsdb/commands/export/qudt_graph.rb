# frozen_string_literal: true

module Unitsdb
  module Commands
    module Export
      # The QUDT graph of a UnitsDB database (unitsml/unitsdb-ruby#90): one
      # `qudt:Unit` per unit, one `qudt:QuantityKind` per quantity and one
      # `qudt:DimensionVector` per dimension, plus a provenance resource
      # carrying the schema and data versions. The graph is a sorted list of
      # statements, so both serializers (Turtle, JSON-LD) are reproducible.
      class QudtGraph
        DEFAULT_BASE_URI = "https://unitsml.org/unitsdb/"

        QUDT = "http://qudt.org/schema/qudt/"
        RDF_TYPE = "http://www.w3.org/1999/02/22-rdf-syntax-ns#type"
        RDFS_LABEL = "http://www.w3.org/2000/01/rdf-schema#label"
        PROV_ENTITY = "http://www.w3.org/ns/prov#Entity"
        SCHEMA = "http://schema.org/"

        PREFIXES = {
          "qudt" => QUDT,
          "rdf" => "http://www.w3.org/1999/02/22-rdf-syntax-ns#",
          "rdfs" => "http://www.w3.org/2000/01/rdf-schema#",
          "prov" => "http://www.w3.org/ns/prov#",
          "xsd" => "http://www.w3.org/2001/XMLSchema#",
        }.freeze

        # UnitsDB dimension attribute → QUDT dimension-vector property.
        DIMENSION_EXPONENTS = {
          length: "dimensionExponentForLength",
          mass: "dimensionExponentForMass",
          time: "dimensionExponentForTime",
          electric_current: "dimensionExponentForElectricCurrent",
          thermodynamic_temperature:
            "dimensionExponentForThermodynamicTemperature",
          amount_of_substance: "dimensionExponentForAmountOfSubstance",
          luminous_intensity: "dimensionExponentForLuminousIntensity",
          plane_angle: "dimensionExponentForPlaneAngle",
        }.freeze

        # One RDF statement. `datatype` is :iri for an IRI object, an XSD
        # type name ("decimal", "integer", "boolean") for a typed literal,
        # or nil for a plain literal (`language` tags it when given).
        Statement = Struct.new(:subject, :predicate, :object, :datatype,
                               :language)

        attr_reader :base_uri

        def initialize(database, base_uri = DEFAULT_BASE_URI)
          @database = database
          @base_uri = base_uri.end_with?("/") ? base_uri : "#{base_uri}/"
          @dimension_iris = identifier_iris(database.dimensions,
                                            "dimensionvector")
          @quantity_iris = identifier_iris(database.quantities, "quantitykind")
          @quantity_dimensions = quantity_dimensions(database.quantities)
        end

        def statements
          @statements ||= begin
            list = []
            @database.units.each { |unit| add_unit(unit, list) }
            @database.quantities.each { |quantity| add_quantity(quantity, list) }
            @database.dimensions.each { |dim| add_dimension(dim, list) }
            list.concat(provenance)
            list.sort_by do |statement|
              [statement.subject, statement.predicate,
               statement.object.to_s, statement.language.to_s]
            end
          end
        end

        # A prefixed name when `iri` is in one of PREFIXES, the IRI itself
        # otherwise.
        def compact(iri)
          PREFIXES.each do |prefix, namespace|
            if iri.start_with?(namespace)
              return "#{prefix}:#{iri.delete_prefix(namespace)}"
            end
          end
          iri
        end

        private

        def add_unit(unit, list)
          subject = "#{base_uri}unit/#{local_id(unit)}"
          list << statement(subject, RDF_TYPE, "#{QUDT}Unit", :iri)
          add_labels(unit, subject, list)
          unit.symbols.each do |symbol|
            list << statement(subject, "#{QUDT}symbol", symbol.ascii) if symbol.ascii
          end
          add_unit_links(unit, subject, list)
          add_conversion(unit, subject, list)
          add_informative_references(unit, subject, list)
        end

        # A unit's quantity kinds, and the dimension vectors they name: the
        # dataset carries dimension_reference on quantities, not on units,
        # so a unit reaches its dimension vector through its quantity kinds.
        def add_unit_links(unit, subject, list)
          vectors = []
          unit.quantity_references.each do |reference|
            quantity_uri = @quantity_iris[reference.id]
            next unless quantity_uri

            list << statement(subject, "#{QUDT}hasQuantityKind", quantity_uri,
                              :iri)
            vectors.concat(@quantity_dimensions[reference.id] || [])
          end
          own = unit.dimension_reference&.id
          vectors << @dimension_iris[own] if own && @dimension_iris[own]
          vectors.uniq.each do |vector|
            list << statement(subject, "#{QUDT}hasDimensionVector", vector, :iri)
          end
        end

        def add_conversion(unit, subject, list)
          conversion = unit.canonical_conversion or return

          list << statement(subject, "#{QUDT}conversionMultiplier",
                            conversion.factor, "decimal")
          offset = conversion.offset
          return if offset.nil? || offset == "0"

          list << statement(subject, "#{QUDT}conversionOffset", offset,
                            "decimal")
        end

        def add_informative_references(unit, subject, list)
          (unit.references || []).each do |reference|
            uri = reference.uri
            next unless uri&.start_with?("http://", "https://")

            list << statement(subject, "#{QUDT}informativeReference", uri, :iri)
          end
        end

        def add_quantity(quantity, list)
          subject = "#{base_uri}quantitykind/#{local_id(quantity)}"
          list << statement(subject, RDF_TYPE, "#{QUDT}QuantityKind", :iri)
          add_labels(quantity, subject, list)
          dimension = quantity.dimension_reference&.id
          uri = @dimension_iris[dimension] and
            list << statement(subject, "#{QUDT}hasDimensionVector", uri, :iri)
          (quantity.references || []).each do |reference|
            uri = reference.uri
            next unless uri&.start_with?("http://", "https://")

            list << statement(subject, "#{QUDT}informativeReference", uri, :iri)
          end
        end

        def add_dimension(dimension, list)
          subject = "#{base_uri}dimensionvector/#{local_id(dimension)}"
          list << statement(subject, RDF_TYPE, "#{QUDT}DimensionVector", :iri)
          add_labels(dimension, subject, list)
          DIMENSION_EXPONENTS.each do |attribute, predicate|
            power = dimension.public_send(attribute)&.power
            next unless power

            list << statement(subject, "#{QUDT}#{predicate}", power.to_s,
                              "integer")
          end
          if dimension.dimensionless
            list << statement(subject, "#{QUDT}dimensionless", "true",
                              "boolean")
          end
        end

        def add_labels(entity, subject, list)
          (entity.names || []).each do |name|
            next unless name.value

            list << Statement.new(subject, RDFS_LABEL, name.value, nil,
                                  name.lang)
          end
        end

        def provenance
          version = database_version
          subject = "#{base_uri}provenance/#{version}"
          schema = @database.schema_version
          [
            statement(subject, RDF_TYPE, PROV_ENTITY, :iri),
            statement(subject, "#{SCHEMA}schemaVersion", schema.to_s),
            statement(subject, "#{SCHEMA}version", version.to_s),
            Statement.new(subject, RDFS_LABEL,
                          "UnitsDB #{version} (schema #{schema})", nil, "en"),
          ]
        end

        def database_version
          version = @database.version
          return version unless version.nil? || version.empty?

          Unitsdb::UNITS_DATA_VERSION
        end

        def statement(subject, predicate, object, datatype = nil)
          Statement.new(subject, predicate, object, datatype, nil)
        end

        # The identifier id used as the resource local name: the unitsml
        # identifier ("u:kelvin", "q:work", "d:length") when the entity has
        # one, else its nist id, else its short name.
        def local_id(entity)
          identifiers = entity.identifiers || []
          preferred = identifiers.find { |id| id.type == "unitsml" } ||
            identifiers.find { |id| id.type == "nist" }
          preferred&.id || entity.short.to_s
        end

        def identifier_iris(entities, segment)
          entities.each_with_object({}) do |entity, map|
            uri = "#{base_uri}#{segment}/#{local_id(entity)}"
            (entity.identifiers || []).each do |identifier|
              map[identifier.id] = uri if identifier.id
            end
          end
        end

        # Quantity identifier id → the dimension vector IRIs it names.
        def quantity_dimensions(quantities)
          quantities.each_with_object({}) do |quantity, map|
            vector = @dimension_iris[quantity.dimension_reference&.id]
            next unless vector

            (quantity.identifiers || []).each do |identifier|
              map[identifier.id] = [vector] if identifier.id
            end
          end
        end
      end
    end
  end
end
