# frozen_string_literal: true

module Unitsdb
  module Commands
    module Export
      # `unitsdb export qudt`: the database as a QUDT graph, in Turtle or
      # JSON-LD, on stdout or in the file named by `--output`.
      class Qudt < Base
        FORMATS = %w[turtle jsonld json-ld].freeze

        def run
          database = load_database(@options[:database])
          graph = QudtGraph.new(database, @options[:base_uri] ||
                                 QudtGraph::DEFAULT_BASE_URI)
          text = render(graph, (@options[:format] || "turtle").downcase)
          write(text, graph)
        end

        private

        def render(graph, format)
          case format
          when "turtle"
            Turtle.render(graph.statements, graph)
          when "jsonld", "json-ld"
            JsonLd.render(graph.statements, graph)
          else
            raise Unitsdb::Errors::CLIRuntimeError,
                  "unknown export format #{format.inspect}; expected one " \
                  "of: #{FORMATS.uniq.join(', ')}"
          end
        end

        def write(text, graph)
          path = @options[:output]
          return print(text) unless path

          File.write(path, text)
          puts "Wrote #{path} (#{graph.statements.size} statements)"
        end
      end
    end
  end
end
