# frozen_string_literal: true

module Unitsdb
  module Commands
    module Export
      # Serializes a QudtGraph statement list as Turtle.
      module Turtle
        ESCAPES = {
          "\\" => "\\\\",
          '"' => '\\"',
          "\n" => "\\n",
          "\r" => "\\r",
          "\t" => "\\t",
        }.freeze

        module_function

        def render(statements, graph)
          output = +header
          statements.group_by(&:subject).sort.each do |subject, group|
            output << "<#{subject}>\n"
            output << group.map do |statement|
              "  #{term(graph, statement.predicate)} #{object(graph, statement)}"
            end.join(" ;\n")
            output << " .\n\n"
          end
          output
        end

        def header
          lines = QudtGraph::PREFIXES.map do |prefix, namespace|
            "@prefix #{prefix}: <#{namespace}> .\n"
          end
          "#{lines.join}\n"
        end

        # A prefixed name for a known namespace, `<iri>` otherwise.
        def term(graph, iri)
          compacted = graph.compact(iri)
          return compacted unless compacted == iri

          "<#{iri}>"
        end

        def object(graph, statement)
          return term(graph, statement.object) if statement.datatype == :iri
          return literal(statement.object, statement.language) if statement.language

          literal(statement.object, nil, statement.datatype)
        end

        def literal(value, language, datatype = nil)
          quoted = "\"#{escape(value)}\""
          return "#{quoted}@#{language}" if language
          return quoted unless datatype

          "#{quoted}^^xsd:#{datatype}"
        end

        def escape(value)
          value.to_s.gsub(/["\\\n\r\t]/) { |match| ESCAPES.fetch(match) }
        end
      end
    end
  end
end
