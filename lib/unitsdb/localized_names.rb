# frozen_string_literal: true

module Unitsdb
  # Primary-name lookup over a localized-name collection. The first name
  # per language is primary when no name carries `primary: true`.
  module LocalizedNames
    def names_for(lang = "en")
      (names || []).select { |name| name.lang == lang }
    end

    def primary_name(lang = "en")
      localized = names_for(lang)
      localized.find(&:primary?) || localized.first
    end
  end
end
