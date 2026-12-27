# frozen_string_literal: true

require "json"

module Unitsdb
  module Commands
    module Export
      # Serializes a QudtGraph statement list as a compacted JSON-LD
      # document: the prefix map is the @context, every subject is one node
      # of @graph with prefixed predicate keys.
      module JsonLd
        module_function

        def render(statements, graph)
          document = {
            "@context" => QudtGraph::PREFIXES,
            "@graph" => nodes(statements, graph),
          }
          "#{JSON.pretty_generate(document)}\n"
        end

        def nodes(statements, graph)
          statements.group_by(&:subject).map do |subject, group|
            node_for(subject, group, graph)
          end.sort_by { |node| node["@id"] }
        end

        def node_for(subject, group, graph)
          node = { "@id" => subject }
          types = group.select { |s| s.predicate == QudtGraph::RDF_TYPE }
            .map { |s| graph.compact(s.object) }
          node["@type"] = types.one? ? types.first : types unless types.empty?
          properties(group, graph).each do |predicate, values|
            node[predicate] = values.one? ? values.first : values
          end
          node
        end

        # Predicate (prefixed) → rendered values, in statement order.
        def properties(group, graph)
          group.reject { |s| s.predicate == QudtGraph::RDF_TYPE }
            .group_by(&:predicate)
            .each_with_object({}) do |(predicate, statements), map|
            map[graph.compact(predicate)] = statements.map do |statement|
              value(statement)
            end
          end
        end

        def value(statement)
          if statement.datatype == :iri
            { "@id" => statement.object }
          elsif statement.language
            { "@value" => statement.object, "@language" => statement.language }
          elsif statement.datatype
            { "@value" => statement.object, "@type" => "xsd:#{statement.datatype}" }
          else
            statement.object
          end
        end
      end
    end
  end
end
