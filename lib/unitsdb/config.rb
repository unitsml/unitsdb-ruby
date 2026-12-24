# frozen_string_literal: true

module Unitsdb
  class Config
    CONTEXT_ID = :unitsdb_v2

    class << self
      # The currently-active default context id. Config-populated
      # contexts are created on demand under this id.
      def context_id
        Context.current.context_id ||= CONTEXT_ID
      end

      # Ractors cannot use Lutaml::Model::GlobalContext's singleton state;
      # the main Ractor keeps the context-backed path and workers use the
      # direct class-literal model path.
      def main_ractor?
        RactorCompat.main_ractor?
      end

      # ---------------------------------------------------------------
      # Model registry
      # ---------------------------------------------------------------

      # Register a model class under `id`. Single registration API;
      # `models=` is a thin enumerator over this.
      def register_model(klass, id:)
        registered_models[id.to_sym] = klass
        LutamlRactorDefaultsCompat.prewarm(klass)
        klass
      end

      def registered_models
        Context.current.registered_models
      end

      # Bulk-register models from a hash. Reads back through
      # `register_model` so there is a single source of truth.
      def models=(user_models)
        user_models.each do |id, klass|
          register_model(klass, id: id.to_sym)
        end
      end

      # Look up a registered model by id. Kept as a stable public
      # API for downstream gems (e.g. unitsml) that previously used
      # the Configuration module.
      def model_for(model_name)
        registered_models[model_name.to_sym]
      end

      # ---------------------------------------------------------------
      # Lutaml register bridge (opt-in)
      # ---------------------------------------------------------------

      # Look up the Lutaml::Model::Register id (or nil) that was
      # explicitly created for `context_id` via `populate_register`.
      def register_id_for(context_id = context_id())
        explicit_registers[context_id.to_sym]
      end

      # Create a Lutaml::Model::Register for `id`, enabling
      # `from_hash(register: id)` deserialization. Power-user API —
      # most callers want `populate_context` only.
      def populate_register(id: context_id, fallback_to: [:default], substitutions: [])
        register_id = id.to_sym
        context(register_id)

        model_register = Lutaml::Model::Register.new(register_id, fallback: fallback_to)
        resolve_substitutions(
          substitutions,
          registry: build_registry,
          fallback_to: fallback_to,
          id: "#{register_id}_register",
        ).each do |substitution|
          model_register.register_global_type_substitution(**substitution)
        end

        explicit_registers[register_id] = Lutaml::Model::GlobalRegister.register(model_register)
      end

      def explicit_registers
        Context.current.explicit_registers
      end

      # ---------------------------------------------------------------
      # Context lifecycle
      # ---------------------------------------------------------------

      def find_context(id)
        Lutaml::Model::GlobalContext.context(id.to_sym)
      end

      def resolve_type(type_name, context: context_id)
        Lutaml::Model::GlobalContext.resolve_type(type_name, context.to_sym)
      end

      # Return the context for `id`, creating it via `populate_context`
      # when missing. Non-destructive: existing contexts (whether
      # Config-created or externally-managed) are returned as-is.
      # Use `populate_context` directly to force-rebuild.
      def context(id = context_id())
        find_context(id) || populate_context(id: id)
      end

      # Force-create a context under `id`, replacing any prior
      # context (owned or external).
      def populate_context(id: context_id, fallback_to: [:default],
                           substitutions: [])
        Lutaml::Model::GlobalContext.unregister_context(id) if find_context(id)

        opts = { registry: build_registry, fallback_to: fallback_to, id: id }
        Lutaml::Model::GlobalContext.create_context(
          substitutions: resolve_substitutions(substitutions, **opts),
          **opts,
        )
      end

      # Convenience: ensure the default context exists. Idempotent.
      # Used as the single bootstrap site for `Unitsdb.database` and
      # `Database.from_db`.
      def ensure_default_context!
        return if find_context(context_id)

        populate_context(id: context_id)
      end

      # ---------------------------------------------------------------
      # Worker-Ractor context policy
      # ---------------------------------------------------------------

      # The context `context_id` as a worker Ractor can see it, or nil.
      #
      # LutaML publishes the main Ractor's contexts as one shareable
      # snapshot, which is the only context configuration a worker can read:
      # the model registry and the explicit registers live in the main
      # Ractor's Context and are never shared. Before Ruby 3.4 a worker
      # cannot read the class instance variable that snapshot is published
      # under, and cannot require either, so on those rubies a worker sees
      # no context at all.
      def published_context(context_id)
        find_context(context_id)
      rescue Ractor::IsolationError, Ractor::UnsafeError
        nil
      end

      # Whether a worker Ractor can honor `context_id`, i.e. materialize it
      # with the same models the main Ractor builds.
      #
      # A context the worker cannot see may have been configured in the main
      # Ractor after this worker started, so an explicit context id is
      # refused rather than guessed at; only the worker's own default context
      # materializes unseen, which is the cold start of a process whose main
      # Ractor loaded nothing. A context that declares model type
      # substitutions is refused too: LutaML applies register type
      # substitutions in the main Ractor only (`Attribute#type` returns the
      # declared class in a worker), and whether a context's substitutions
      # are in effect is explicit-register state the worker cannot see.
      def worker_honors_context?(context_id)
        worker_context_refusal(context_id).nil?
      end

      # Raise `Errors::WorkerContextError` unless a worker Ractor can
      # honor `context_id` (see `worker_honors_context?`).
      def verify_worker_context!(context_id)
        refusal = worker_context_refusal(context_id)
        raise Errors::WorkerContextError, refusal if refusal
      end

      # The reason a worker Ractor cannot honor `context_id`, or nil when
      # it can.
      def worker_context_refusal(context_id)
        context = published_context(context_id)
        if context.nil?
          return if context_id == self.context_id

          return unreachable_context_refusal(context_id)
        end

        return if context.substitutions.empty?

        substituting_context_refusal(context_id, context.substitutions)
      end

      # The class `context_id` resolves `type_name` to, as a worker Ractor
      # can see it; nil when the worker cannot reach that published context
      # (see `published_context`) or the name does not resolve there.
      def worker_resolved_type(type_name, context_id)
        return unless published_context(context_id)

        resolve_type(type_name, context: context_id)
      rescue Lutaml::Model::UnknownTypeError
        nil
      end

      # ---------------------------------------------------------------
      # Substitution resolution
      # ---------------------------------------------------------------

      def resolve_substitutions(substitutions, registry:, fallback_to:, id:)
        resolution_context = Lutaml::Model::TypeContext.derived(
          id: "#{id}_substitution_resolution",
          registry: registry,
          fallback_to: fallback_to,
        )

        Array(substitutions).map do |substitution|
          from_key = substitution[:from_type] || substitution[:from]
          to_key = substitution[:to_type] || substitution[:to]

          {
            from_type: resolve_substitution_type(from_key, resolution_context),
            to_type: resolve_substitution_type(to_key, resolution_context),
          }
        end
      end

      def resolve_substitution_type(value, resolution_context)
        return value if value.is_a?(Class)

        Lutaml::Model::TypeResolver.resolve(value, resolution_context)
      end

      def build_registry
        Unitsdb.eager_load_models!
        registry = Lutaml::Model::TypeRegistry.new
        registered_models.each { |model_id, klass| registry.register(model_id, klass) }
        registry
      end

      # ---------------------------------------------------------------
      # Test support — snapshot/restore/isolate
      # ---------------------------------------------------------------

      def capture_state
        context = Context.current
        {
          registered_models: context.registered_models.dup,
          explicit_registers: context.explicit_registers.dup,
          context_id: context.context_id,
        }
      end

      def restore_state(snapshot)
        context = Context.current
        context.registered_models = snapshot[:registered_models]
        context.explicit_registers = snapshot[:explicit_registers]
        context.context_id = snapshot[:context_id]
      end

      # Run a block against a fresh Lutaml global context, then
      # restore Config state so subsequent specs see bundled defaults.
      def with_isolated_config
        snapshot = capture_state
        Lutaml::Model::GlobalContext.reset!
        yield
      ensure
        restore_state(snapshot) if snapshot
        Lutaml::Model::GlobalContext.reset!
      end

      private

      # The main Ractor may have configured this context after this worker
      # started, and before Ruby 3.4 a worker cannot read published context
      # configuration at all — either way its models are unknown here.
      def unreachable_context_refusal(context_id)
        "a worker Ractor cannot honor context #{context_id.inspect}: the main " \
          "Ractor has not published it where this worker can read it. A worker " \
          "owns its Context and never sees the main Ractor's model registry or " \
          "explicit registers, so the context may be configured there with " \
          "different models. Use the default context, or load the database in " \
          "the main Ractor and hand the worker the shareable result."
      end

      # LutaML applies register type substitutions in the main Ractor only,
      # and whether these are in effect is explicit-register state the
      # worker cannot see.
      def substituting_context_refusal(context_id, substitutions)
        pairs = substitutions.map { |sub| "#{sub.from_type} => #{sub.to_type}" }.join(", ")
        "a worker Ractor cannot honor context #{context_id.inspect}: it " \
          "declares model type substitutions (#{pairs}), which LutaML applies " \
          "in the main Ractor only, so the worker would materialize the " \
          "declared models instead. Use the default context, or load the " \
          "database in the main Ractor and hand the worker the shareable " \
          "result."
      end
    end
  end
end
