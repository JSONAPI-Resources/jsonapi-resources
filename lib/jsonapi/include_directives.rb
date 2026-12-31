# frozen_string_literal: true

module JSONAPI
  class IncludeDirectives
    def initialize(resource_klass, includes_array, force_eager_load: false)
      @resource_klass = resource_klass
      @force_eager_load = force_eager_load
      @include_directives_hash = { include_related: {} }
      @joins = {}
      includes_array.each { |path| parse_include(path) }
    end

    def include_directives
      @include_directives_hash
    end

    def [](name)
      @include_directives_hash[name]
    end

    def model_includes
      nested_includes(@joins)
    end

    private

    # A relationship can be included in the response without being eager loaded.
    def parse_include(include)
      path = JSONAPI::Path.new(resource_klass: @resource_klass,
                               path_string: include,
                               ensure_default_field: false,
                               parse_fields: false)
      current = @include_directives_hash
      joins = @joins

      path.segments.each do |segment|
        relationship = segment.relationship
        name = relationship.name.to_sym
        current = current[:include_related][name] ||= { include_related: {} }
        joins = nil unless @force_eager_load || relationship.eager_load_on_include
        joins = joins[name] ||= {} if joins
      end
    rescue JSONAPI::Exceptions::InvalidRelationship
      raise JSONAPI::Exceptions::InvalidInclude.new(@resource_klass, include)
    end

    def nested_includes(joins)
      joins.map do |name, children|
        children.empty? ? name : { name => nested_includes(children) }
      end
    end
  end
end
