# frozen_string_literal: true

module Unitsdb
  module Commands
    autoload :Thor, "unitsdb/commands/thor"
    autoload :ModifyCommand, "unitsdb/commands/_modify"
    autoload :Base, "unitsdb/commands/base"
    autoload :CheckSi, "unitsdb/commands/check_si"
    autoload :CheckSiCommand, "unitsdb/commands/check_si"
    autoload :EntityPresenter, "unitsdb/commands/entity_presenter"
    autoload :Export, "unitsdb/commands/export"
    autoload :ExportCommand, "unitsdb/commands/export"
    autoload :Get, "unitsdb/commands/get"
    autoload :Normalize, "unitsdb/commands/normalize"
    autoload :Qudt, "unitsdb/commands/qudt"
    autoload :QudtCommand, "unitsdb/commands/qudt"
    autoload :Release, "unitsdb/commands/release"
    autoload :Search, "unitsdb/commands/search"
    autoload :Ucum, "unitsdb/commands/ucum"
    autoload :UcumCommand, "unitsdb/commands/ucum"
    autoload :UcumIdentifiers, "unitsdb/commands/ucum_identifiers"
    autoload :Validate, "unitsdb/commands/validate"
    autoload :ValidateCommand, "unitsdb/commands/validate"
  end
end
