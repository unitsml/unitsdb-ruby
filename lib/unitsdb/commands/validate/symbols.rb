# frozen_string_literal: true

module Unitsdb
  module Commands
    module Validate
      # Audit of the symbol namespace the runtimes resolve through.
      #
      # A symbol token claimed by more than one unit currently in force
      # makes resolution order-dependent; a historic unit claiming a
      # current unit's token is expected by the status design (the
      # runtimes resolve current-first) and is reported for the audit.
      # --strict fails on current-current collisions so a dataset that
      # adopts the stricter contract can gate on it.
      class Symbols < Unitsdb::Commands::Base
        def run
          loaded = load_database.units
          units = loaded.is_a?(Unitsdb::Units) ? loaded.units : Array(loaded)
          collisions, contested, current, historic = audit(units)

          puts "Checked #{units.size} units (#{current.size} current, " \
               "#{historic.size} historic)."

          if collisions.empty?
            puts "No symbol token is claimed by more than one current unit."
          else
            puts "\nSymbol tokens claimed by more than one current unit:"
            collisions.each { |token, shorts| puts "  '#{token}': #{shorts.uniq.join(', ')}" }
          end

          if contested.empty?
            puts "No historic unit claims a current unit's token."
          else
            puts "\nHistoric units claiming a current unit's token " \
                 "(resolved current-first; audit):"
            contested.each { |token, short| puts "  '#{token}': #{short}" }
          end

          if @options[:strict] && !collisions.empty?
            raise Unitsdb::Errors::ValidationError,
                  "#{collisions.size} symbol token(s) are claimed by more than one current unit"
          end
        rescue Unitsdb::Errors::DatabaseError => e
          raise Unitsdb::Errors::ValidationError,
                "Failed to validate symbols: #{e.message}"
        end

        # [tokens two current units claim, historic claims on a current
        # token, current units, historic units]
        def audit(units)
          current, historic = units.partition { |unit| !historic?(unit) }
          current_tokens = token_map(current)
          contested = historic.each_with_object({}) do |unit, claims|
            Array(unit.symbols).each do |symbol|
              [symbol.id, symbol.ascii].compact.each do |token|
                claims[token] = unit.short if current_tokens.key?(token)
              end
            end
          end
          [claims_among(current), contested, current, historic]
        end

        private

        def historic?(unit)
          unit.class.attributes.key?(:status) && unit.status == "historic"
        end

        def claims_among(units)
          units.each_with_object(Hash.new { |hash, key| hash[key] = [] }) do |unit, claims|
            Array(unit.symbols).flat_map { |symbol| [symbol.id, symbol.ascii] }
              .compact.uniq.each { |token| claims[token] << unit.short }
          end.select { |_token, shorts| shorts.size > 1 }
        end

        def token_map(units)
          units.each_with_object({}) do |unit, tokens|
            unit.symbols&.each do |symbol|
              tokens[symbol.id] = unit.short if symbol.id
              tokens[symbol.ascii] = unit.short if symbol.ascii
            end
          end
        end
      end
    end
  end
end
