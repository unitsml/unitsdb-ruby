# frozen_string_literal: true

module Unitsdb
  # Global read-only content shared across Ractors: the raw parsed UnitsDB
  # dataset. The main Ractor loads it once, makes it shareable and publishes
  # it as a constant; worker Ractors read the same frozen data and build
  # their own typed Database inside their Context. No mutable state lives
  # here — the Context owns everything that can change.
  module Global
    RAW_DATABASE = nil
    RAW_DATABASE_PATH = nil

    class << self
      # Returns the shareable raw database hash for +dir_path+, installing it
      # from the main Ractor on first use. Worker Ractors only read it; when
      # the path does not match the published dataset they return nil and
      # the caller falls back to a local load.
      def raw_database(dir_path = Unitsdb.data_dir)
        path = File.expand_path(dir_path.to_s).freeze
        return RAW_DATABASE if RAW_DATABASE && path == RAW_DATABASE_PATH

        return unless RactorCompat.main_ractor?

        raw = Database::Loader.load(path)
        Ractor.make_shareable(raw) if defined?(Ractor)
        publish(:RAW_DATABASE_PATH, path)
        publish(:RAW_DATABASE, raw)
        raw
      end

      private

      # Constants are the only module-level storage readable from non-main
      # Ractors; the main Ractor replaces them wholesale.
      def publish(name, value)
        remove_const(name) if const_defined?(name, false)
        const_set(name, value)
      end
    end
  end
end
