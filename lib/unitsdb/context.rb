# frozen_string_literal: true

module Unitsdb
  # Mutable per-run state, isolated per thread and Ractor. One Context is
  # created lazily per thread (thread-variable backed, so every Fiber of a
  # thread shares it); every Ractor owns its threads, so worker Ractors
  # never share a Context. Global read-only content — frozen paths, model
  # classes and immutable data — stays out of the Context.
  class Context
    SLOT = :__unitsdb_context__

    class << self
      def current
        context = Thread.current.thread_variable_get(SLOT)
        return context if context

        context = new
        Thread.current.thread_variable_set(SLOT, context)
        context
      end
    end

    attr_accessor :registered_models, :explicit_registers, :context_id
    attr_reader :databases

    def initialize
      @registered_models = {}
      @explicit_registers = {}
      @databases = {}
      @context_id = nil
      @data_dir = nil
      @gem_dir = nil
    end

    # Returns the path to the bundled data directory containing YAML files.
    # UNITSDB_DATA_DIR points at another checkout instead — a data pull
    # request's CI sweeps its own YAML through the released model.
    def data_dir
      @data_dir ||= ENV["UNITSDB_DATA_DIR"] || File.join(gem_dir, "data")
    end

    # Forgets the resolved data directory so the next read follows
    # UNITSDB_DATA_DIR again (a switched checkout; specs).
    def reset_data_dir!
      @data_dir = nil
    end

    def gem_dir
      @gem_dir ||= File.expand_path("../..", __dir__)
    end

    # Drop the memoized Database instances so the next `database` call
    # reloads from disk. Specs use this between examples.
    def reset_database_cache!
      databases.clear
    end
  end
end
