# frozen_string_literal: true

require "thor"

module Unitsdb
  module Commands
    # `unitsdb export`: the database re-expressed in other vocabularies.
    module Export
      autoload :JsonLd, "unitsdb/commands/export/json_ld"
      autoload :Qudt, "unitsdb/commands/export/qudt"
      autoload :QudtGraph, "unitsdb/commands/export/qudt_graph"
      autoload :Turtle, "unitsdb/commands/export/turtle"
    end

    class ExportCommand < Unitsdb::Commands::Thor
      desc "qudt", "Export units, quantity kinds and dimension vectors as a QUDT graph"
      option :format, type: :string, default: "turtle", aliases: "-f",
                      desc: "Output format: turtle or jsonld"
      option :output, type: :string, aliases: "-o",
                      desc: "Output file (defaults to stdout)"
      option :base_uri, type: :string, aliases: "-b",
                        desc: "Base URI of the exported UnitsDB resources " \
                              "(default #{Export::QudtGraph::DEFAULT_BASE_URI})"
      option :database, type: :string, required: true, aliases: "-d",
                        desc: "Path to UnitsDB database (required)"

      def qudt
        run_command(Export::Qudt, options)
      end
    end
  end
end
