# frozen_string_literal: true

require "fileutils"
require "yaml"

module Unitsdb
  module Commands
    # `_modify ucum_identifiers`: every unit and prefix that carries a UCUM
    # reference (`ucum:…:code:<CODE>`, written by `ucum update`) also gets the
    # matching `ucum` identifier, so runtimes can compose UCUM codes from
    # unit and prefix identifiers (unitsml/unitsdb#190).
    #
    # The files are edited in place textually — the identifier entry is
    # inserted at the end of the entity's identifiers block — so nothing
    # else in the data file moves.
    class UcumIdentifiers < Base
      ENTITY_TYPES = %w[units prefixes].freeze
      CODE_PATTERN = %r{\Aucum:[a-z-]+(?::[a-z0-9-]+)*:code:(.+)\z}
      PLAIN_SCALAR = %r{\A[A-Za-z0-9][A-Za-z0-9_./-]*\z}
      RESERVED_WORDS = %w[true false yes no on off null y n].freeze

      def run
        output_dir = @options[:output_dir] || @options[:database]
        ENTITY_TYPES.each do |entity_type|
          input = File.join(@options[:database], "#{entity_type}.yaml")
          next unless File.exist?(input)

          output = File.join(output_dir, "#{entity_type}.yaml")
          puts "#{entity_type}: #{backfill_file(input, output)} UCUM " \
               "identifiers written to #{output}"
        end
      end

      private

      def backfill_file(input, output)
        content = File.read(input)
        written, added = insert_identifiers(content.lines, ucum_codes(content))
        FileUtils.mkdir_p(File.dirname(output))
        File.write(output, written.join)
        added
      end

      # The UCUM code of each entity in file order (nil when the entity
      # carries no UCUM reference or already has the identifier).
      def ucum_codes(content)
        document = YAML.safe_load(content)
        collection = document.fetch((document.keys - ["schema_version"]).first)
        collection.map do |entity|
          code = ucum_code(entity)
          code unless code.nil? || has_ucum_identifier?(entity)
        end
      end

      def insert_identifiers(lines, codes)
        entity_index = -1
        in_identifiers = false
        added = 0
        written = lines.each_with_object([]) do |line, output|
          if in_identifiers && !line.start_with?("  - ", "    ")
            if (code = codes[entity_index])
              output << "  - type: ucum\n" << "    id: #{yaml_scalar(code)}\n"
              added += 1
            end
            in_identifiers = false
          end
          entity_index += 1 if line.start_with?("- ")
          in_identifiers = true if line.start_with?("  identifiers:",
                                                    "- identifiers:")
          output << line
        end
        [written, added]
      end

      def ucum_code(entity)
        reference = (entity["references"] || []).find do |ref|
          ref["authority"] == "ucum"
        end
        return unless reference

        reference["uri"][CODE_PATTERN, 1]
      end

      def has_ucum_identifier?(entity)
        (entity["identifiers"] || []).any? { |i| i["type"] == "ucum" }
      end

      # Plain scalars stay bare like the rest of the file; anything else —
      # UCUM writes some codes as "[degF]", "[lb_av]" or "'" — is
      # double-quoted so YAML reads it as a string.
      def yaml_scalar(value)
        if PLAIN_SCALAR.match?(value) && !RESERVED_WORDS.include?(value.downcase)
          return value
        end

        value.inspect
      end
    end
  end
end
