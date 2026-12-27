# frozen_string_literal: true

require "bundler/gem_tasks"
require "rspec/core/rake_task"

RSpec::Core::RakeTask.new(:spec) do |t|
  t.pattern = "spec/unitsdb/**/*_spec.rb"
end

require "rubocop/rake_task"

RuboCop::RakeTask.new

# The committed QUDT export the spec diffs against (unitsdb-ruby#90):
# regenerate it whenever the data submodule moves.
namespace :qudt_export do
  desc "Regenerate spec/fixtures/qudt-export.turtle from the data submodule"
  task :fixture do
    require "unitsdb"

    graph = Unitsdb::Commands::Export::QudtGraph.new(Unitsdb::Database.from_db("data"))
    File.write("spec/fixtures/qudt-export.turtle",
               Unitsdb::Commands::Export::Turtle.render(graph.statements, graph))
    puts "spec/fixtures/qudt-export.turtle: #{graph.statements.size} statements"
  end
end

task default: %i[spec rubocop]
