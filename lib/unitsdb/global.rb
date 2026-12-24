# frozen_string_literal: true

module Unitsdb
  # Global read-only content shared across Ractors: the raw parsed UnitsDB
  # dataset. The main Ractor loads it once, makes it shareable and publishes
  # it as a constant; worker Ractors read the same frozen data and build
  # their own typed Database inside their Context. No mutable state lives
  # here — the Context owns everything that can change.
  module Global
    # Serializes first-use publication in the main Ractor so concurrent
    # callers load and publish one dataset. Worker Ractors return before
    # this point and never read it.
    PUBLICATION_LOCK = Mutex.new

    class << self
      # Returns the shareable raw database hash for +dir_path+, installing it
      # from the main Ractor on first use. Worker Ractors only read it; when
      # the path does not match the published dataset they return nil and
      # the caller falls back to a local load.
      #
      # Publication is a single `const_set` of one frozen `[path, raw]` pair,
      # made only after the dataset has been loaded and made shareable in
      # full, and the constant is never removed. A concurrent reader
      # therefore sees either nil (before main warmup) or the complete
      # published pair — never an uninitialized constant, and never a path
      # paired with a different dataset. The shared dataset exists only
      # after main warmup: a worker spawned before the first main call gets
      # nil and falls back to its local load.
      def raw_database(dir_path = Unitsdb.data_dir)
        path = File.expand_path(dir_path.to_s).freeze
        published = published_dataset(path)
        return published if published
        return unless RactorCompat.main_ractor?

        PUBLICATION_LOCK.synchronize { publish_for(path) }
      end

      private

      def publish_for(path)
        published_dataset(path) || publish_new(path)
      end

      def publish_new(path)
        raw = load_shareable(path)
        publish(path, raw)
        raw
      end

      # The dataset published for +path+, or nil when the constant is not
      # yet set or holds another path.
      def published_dataset(path)
        entry = published_entry
        entry[1] if entry && entry[0] == path
      end

      # The published [path, raw] pair, or nil before main warmup. Constants
      # are the only module-level storage readable from non-main Ractors;
      # the value is frozen and shareable, so a single const_set makes the
      # whole entry visible at once.
      def published_entry
        RAW_DATABASE if const_defined?(:RAW_DATABASE, false)
      end

      # Loads and freezes the dataset in full before anything is published,
      # so a reader never observes a half-built dataset.
      def load_shareable(path)
        raw = Database::Loader.load(path)
        Ractor.make_shareable(raw) if defined?(Ractor)
        raw
      end

      def publish(path, raw)
        return if const_defined?(:RAW_DATABASE, false)

        const_set(:RAW_DATABASE, [path, raw].freeze)
      end
    end
  end
end
