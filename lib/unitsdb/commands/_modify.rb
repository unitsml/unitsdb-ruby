# frozen_string_literal: true

require "thor"

module Unitsdb
  module Commands
    class ModifyCommand < Unitsdb::Commands::Thor
      desc "normalize INPUT OUTPUT",
           "Normalize a YAML file or all YAML files with --all"
      method_option :sort, type: :string,
                           default: "nist",
                           enum: ["short", "nist", "unitsml", "none"],
                           aliases: "-s",
                           desc: "Sort units by: 'short' (name), 'nist' (ID, default), 'unitsml' (ID), or 'none'"
      method_option :database, type: :string, required: true, aliases: "-d",
                               desc: "Path to UnitsDB database (required)"
      method_option :all, type: :boolean, default: false, aliases: "-a",
                          desc: "Process all YAML files in the repository"

      def normalize(input = nil, output = nil)
        run_command(Normalize, options, input, output)
      end

      desc "ucum_identifiers",
           "Add a ucum identifier to every unit and prefix that carries a UCUM reference"
      method_option :database, type: :string, required: true, aliases: "-d",
                               desc: "Path to UnitsDB database (required)"
      method_option :output_dir, type: :string, aliases: "-o",
                                 desc: "Directory path to write updated YAML files (defaults to the database path)"

      def ucum_identifiers
        run_command(UcumIdentifiers, options)
      end
    end
  end
end
