# frozen_string_literal: true

module JSONAPI
  module RelationRetrieval
    def find_related_ids(relationship, options = {})
      self.class.find_related_fragments(fragment, relationship, options).keys.map(&:id)
    end
  end
end

