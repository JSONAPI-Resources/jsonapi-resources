# frozen_string_literal: true

module JSONAPI
  module RelationRetrieval
    def find_related_ids(relationship, options = {})
      RelationRetrieval.related_fragments(self, relationship.name, options).keys.map(&:id)
    end

    # Existing forward-join overrides expect resource arrays and relationship
    # names. Other strategies take a fragment and a relationship object.
    def self.related_fragments(source, name, options)
      klass = source.class
      if klass < ActiveRelationRetrievalV10
        klass.find_related_fragments([source], name, options)
      else
        klass.find_related_fragments(source.fragment, klass._relationship(name), options)
      end
    end

    def self.relationship_fragments(klass, source, relationship, options)
      if klass < ActiveRelationRetrievalV10
        klass.find_included_fragments([source], relationship.name.to_sym, options)
      else
        klass.find_related_fragments(source.fragment(primary: true), relationship, options)
      end
    end

    def self.relationship_argument(klass, name)
      klass < ActiveRelationRetrievalV10 ? name : klass._relationship(name)
    end
  end
end
