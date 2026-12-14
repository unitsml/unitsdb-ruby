# frozen_string_literal: true

module Unitsdb
  module Commands
    module Validate
      autoload :Identifiers, "unitsdb/commands/validate/identifiers"
      autoload :QudtReferences, "unitsdb/commands/validate/qudt_references"
      autoload :References, "unitsdb/commands/validate/references"
      autoload :SiReferences, "unitsdb/commands/validate/si_references"
      autoload :Symbols, "unitsdb/commands/validate/symbols"
      autoload :UcumReferences, "unitsdb/commands/validate/ucum_references"
    end

    class ValidateCommand < Unitsdb::Commands::Thor
      desc "references", "Validate that all references exist"
      option :debug_registry, type: :boolean,
                              desc: "Show registry contents for debugging"
      option :database, type: :string, required: true, aliases: "-d",
                        desc: "Path to UnitsDB database (required)"
      option :print_valid, type: :boolean, default: false,
                           desc: "Print valid references too"
      def references
        run_command(Commands::Validate::References, options)
      end

      desc "identifiers", "Check for uniqueness of identifier fields"
      option :database, type: :string, required: true, aliases: "-d",
                        desc: "Path to UnitsDB database (required)"

      def identifiers
        run_command(Commands::Validate::Identifiers, options)
      end

      desc "si_references",
           "Validate that each SI digital framework reference is unique per entity type"
      option :database, type: :string, required: true, aliases: "-d",
                        desc: "Path to UnitsDB database (required)"

      def si_references
        run_command(Commands::Validate::SiReferences, options)
      end

      desc "qudt_references",
           "Validate that each QUDT reference is unique per entity type"
      option :database, type: :string, required: true, aliases: "-d",
                        desc: "Path to UnitsDB database (required)"

      def qudt_references
        run_command(Commands::Validate::QudtReferences, options)
      end

      desc "ucum_references",
           "Validate that each UCUM reference is unique per entity type"
      option :database, type: :string, required: true, aliases: "-d",
                        desc: "Path to UnitsDB database (required)"

      def ucum_references
        run_command(Commands::Validate::UcumReferences, options)
      end

      desc "symbols",
           "Audit the symbol namespace: tokens claimed by more than one current unit"
      option :database, type: :string, required: true, aliases: "-d",
                        desc: "Path to UnitsDB database (required)"
      option :strict, type: :boolean, default: false,
                      desc: "Exit non-zero when a token is claimed by more than one current unit"

      def symbols
        run_command(Commands::Validate::Symbols, options)
      end
    end
  end
end
