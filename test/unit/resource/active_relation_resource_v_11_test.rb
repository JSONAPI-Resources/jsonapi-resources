require File.expand_path('../../../test_helper', __FILE__)

module V11
  class BaseResource
    include JSONAPI::ResourceCommon
    resource_retrieval_strategy 'JSONAPI::ActiveRelationRetrieval'
    abstract
  end

  class PostResource < V11::BaseResource
    model_name 'Post'
    attribute :headline, delegate: :title
    has_one :author
    has_many :tags
  end

  class AuthorResource < V11::BaseResource
    model_name 'Person'
    attributes :name

    has_many :posts, inverse_relationship: :author
    has_many :pictures
  end

  class TagResource < V11::BaseResource
    attributes :name

    has_many :posts
  end

  class PictureResource < V11::BaseResource
    attribute :name
    has_one :author

    has_one :imageable, polymorphic: true
    has_one :file_properties, polymorphic: true, foreign_key_on: :related, inverse_relationship: :fileable
  end

  class FilePropertiesResource < V11::BaseResource
    has_one :tag
    filter 'tag.name'
    has_one :fileable, polymorphic: true, polymorphic_types: [:pictures, :documents]

    def self.records_for_source_to_related(options = {})
      hidden_ids = options.dig(:context, :hidden_ids)
      hidden_ids ? super.where.not(id: hidden_ids) : super
    end
  end

  module Scoped
    class DocumentResource < V11::BaseResource
      has_many :pictures, inverse_relationship: :imageable
    end

    class PictureResource < V11::BaseResource
      has_one :imageable, polymorphic: true, polymorphic_types: [:documents, :products],
              apply_join: -> (records, _relationship, resource_type, _join_type, options) {
                records.joins(resource_type.to_s.singularize.to_sym)
                       .where(resource_type => { author_id: options.fetch(:context).fetch(:author_id) })
              }
    end
  end

  class ImageableResource < V11::BaseResource
    polymorphic
    has_one :picture
  end

  class DocumentResource < V11::BaseResource
    attribute :name

    has_many :pictures

    has_one :author, class_name: 'Person'
  end

  class ProductResource < V11::BaseResource
    attribute :name
    has_many :pictures
    has_one :designer, class_name: 'Person'

    has_one :file_properties, :foreign_key_on => :related

    def picture_id
      _model.picture.id
    end
  end
end

class ActiveRelationResourceV11Test < ActiveSupport::TestCase
  def test_find_fragments_no_attributes
    filters = {}
    posts_identities = V11::PostResource.find_fragments(filters)

    assert_equal 20, posts_identities.length
    assert_equal JSONAPI::ResourceIdentity.new(V11::PostResource, 1), posts_identities.keys[0]
    assert_equal JSONAPI::ResourceIdentity.new(V11::PostResource, 1), posts_identities.values[0].identity
    assert posts_identities.values[0].is_a?(JSONAPI::ResourceFragment)
  end

  def test_find_fragments_cache_field
    filters = {}
    options = { cache: true }
    posts_identities = V11::PostResource.find_fragments(filters, options)

    assert_equal 20, posts_identities.length
    assert_equal JSONAPI::ResourceIdentity.new(V11::PostResource, 1), posts_identities.keys[0]
    assert_equal JSONAPI::ResourceIdentity.new(V11::PostResource, 1), posts_identities.values[0].identity
    assert posts_identities.values[0].is_a?(JSONAPI::ResourceFragment)
    assert posts_identities.values[0].cache.is_a?(ActiveSupport::TimeWithZone)
  end

  def test_find_related_has_one_fragments
    options = {}
    source_rids = [JSONAPI::ResourceIdentity.new(V11::PostResource, 1),
                   JSONAPI::ResourceIdentity.new(V11::PostResource, 2),
                   JSONAPI::ResourceIdentity.new(V11::PostResource, 20)]
    source_fragments = source_rids.collect {|rid| JSONAPI::ResourceFragment.new(rid) }

    relationship = V11::PostResource._relationship('author')
    related_fragments = V11::PostResource.find_included_fragments(source_fragments, relationship, options)

    assert_equal 2, related_fragments.length
    assert_equal JSONAPI::ResourceIdentity.new(V11::AuthorResource, 1001), related_fragments.keys[0]
    assert_equal JSONAPI::ResourceIdentity.new(V11::AuthorResource, 1001), related_fragments.values[0].identity
    assert related_fragments.values[0].is_a?(JSONAPI::ResourceFragment)
    assert_equal 2, related_fragments.values[0].related_from.length
  end

  def test_find_related_has_one_fragments_cache_field
    options = { cache: true }
    source_rids = [JSONAPI::ResourceIdentity.new(V11::PostResource, 1),
                   JSONAPI::ResourceIdentity.new(V11::PostResource, 2),
                   JSONAPI::ResourceIdentity.new(V11::PostResource, 20)]
    source_fragments = source_rids.collect {|rid| JSONAPI::ResourceFragment.new(rid) }

    relationship = V11::PostResource._relationship('author')
    related_fragments = V11::PostResource.find_included_fragments(source_fragments, relationship, options)

    assert_equal 2, related_fragments.length
    assert_equal JSONAPI::ResourceIdentity.new(V11::AuthorResource, 1001), related_fragments.keys[0]
    assert_equal JSONAPI::ResourceIdentity.new(V11::AuthorResource, 1001), related_fragments.values[0].identity
    assert related_fragments.values[0].is_a?(JSONAPI::ResourceFragment)
    assert_equal 2, related_fragments.values[0].related_from.length
    assert related_fragments.values[0].cache.is_a?(ActiveSupport::TimeWithZone)
  end

  def test_find_related_has_many_fragments
    options = {}
    source_rids = [JSONAPI::ResourceIdentity.new(V11::PostResource, 1),
                   JSONAPI::ResourceIdentity.new(V11::PostResource, 2),
                   JSONAPI::ResourceIdentity.new(V11::PostResource, 12),
                   JSONAPI::ResourceIdentity.new(V11::PostResource, 14)]
    source_fragments = source_rids.collect {|rid| JSONAPI::ResourceFragment.new(rid) }

    relationship = V11::PostResource._relationship('tags')
    related_fragments = V11::PostResource.send(:find_included_fragments, source_fragments, relationship, options)

    assert_equal 8, related_fragments.length
    assert_equal JSONAPI::ResourceIdentity.new(V11::TagResource, 501), related_fragments.keys[0]
    assert_equal JSONAPI::ResourceIdentity.new(V11::TagResource, 501), related_fragments.values[0].identity
    assert related_fragments.values[0].is_a?(JSONAPI::ResourceFragment)
    assert_equal 1, related_fragments.values[0].related_from.length
    assert_equal 2, related_fragments[JSONAPI::ResourceIdentity.new(V11::TagResource, 502)].related_from.length
  end

  def test_find_related_has_many_fragments_pagination
    params = ActionController::Parameters.new(number: 2, size: 4)
    options = { paginator: PagedPaginator.new(params) }
    source_rids = [JSONAPI::ResourceIdentity.new(V11::PostResource, 15)]
    source_fragments = source_rids.collect {|rid| JSONAPI::ResourceFragment.new(rid) }

    relationship = V11::PostResource._relationship('tags')
    related_fragments = V11::PostResource.find_included_fragments(source_fragments, relationship, options)

    assert_equal 1, related_fragments.length
    assert_equal JSONAPI::ResourceIdentity.new(V11::TagResource, 516), related_fragments.keys[0]
    assert_equal JSONAPI::ResourceIdentity.new(V11::TagResource, 516), related_fragments.values[0].identity
    assert related_fragments.values[0].is_a?(JSONAPI::ResourceFragment)
    assert_equal 1, related_fragments.values[0].related_from.length
  end

  def test_find_related_has_many_fragments_cache_field
    options = { cache: true }
    source_rids = [JSONAPI::ResourceIdentity.new(V11::PostResource, 1),
                   JSONAPI::ResourceIdentity.new(V11::PostResource, 2),
                   JSONAPI::ResourceIdentity.new(V11::PostResource, 12),
                   JSONAPI::ResourceIdentity.new(V11::PostResource, 14)]
    source_fragments = source_rids.collect {|rid| JSONAPI::ResourceFragment.new(rid) }

    relationship = V11::PostResource._relationship('tags')
    related_fragments = V11::PostResource.find_included_fragments(source_fragments, relationship, options)

    assert_equal 8, related_fragments.length
    assert_equal JSONAPI::ResourceIdentity.new(V11::TagResource, 501), related_fragments.keys[0]
    assert_equal JSONAPI::ResourceIdentity.new(V11::TagResource, 501), related_fragments.values[0].identity
    assert related_fragments.values[0].is_a?(JSONAPI::ResourceFragment)
    assert_equal 1, related_fragments.values[0].related_from.length
    assert_equal 2, related_fragments[JSONAPI::ResourceIdentity.new(V11::TagResource, 502)].related_from.length
    assert related_fragments.values[0].cache.is_a?(ActiveSupport::TimeWithZone)
  end

  def test_polymorphic_inverse_uses_both_the_type_and_id
    picture = V11::PictureResource.new(Picture.find(2), {})
    relationship = V11::PictureResource._relationship(:file_properties)

    # Document 2 also has file properties.
    assert_equal [20002], picture.find_related_ids(relationship)
    assert_equal 1, V11::PictureResource.count_related(picture, relationship)
    [true, false].each do |cache|
      fragments = V11::PictureResource.find_included_fragments([picture.fragment], relationship, cache: cache)
      assert_equal [20002], fragments.keys.map(&:id)
      assert_includes fragments.values.first.related_from, picture.identity
    end
  end

  def test_polymorphic_inverse_ignores_a_different_parent_type_when_the_id_matches
    # Product 1 has file properties, but Picture 1 does not.
    picture = V11::PictureResource.new(Picture.find(1), {})
    relationship = picture.class._relationship(:file_properties)

    assert_empty picture.find_related_ids(relationship)
    assert_equal 0, picture.class.count_related(picture, relationship)
    assert_empty picture.class.find_included_fragments([picture.fragment], relationship, {})
  end

  def test_polymorphic_inverse_links_each_file_to_its_own_parent
    klass = V11::PictureResource
    pictures = [2, 3].map { |id| klass.new(Picture.find(id), {}) }
    relationship = klass._relationship(:file_properties)

    [true, false].each do |cache|
      fragments = klass.find_included_fragments(pictures.map(&:fragment), relationship, cache: cache)
      assert_equal [20002, 20003], fragments.keys.map(&:id).sort
      pictures.zip([20002, 20003]).each do |picture, id|
        fragment = fragments.fetch(JSONAPI::ResourceIdentity.new(V11::FilePropertiesResource, id))
        assert_equal [picture.identity], fragment.related_from.to_a
        assert_equal [picture.identity], fragment.related.fetch(:fileable).to_a
      end
    end
  end

  def test_polymorphic_inverse_only_adds_optional_linkage_when_requested
    picture = V11::PictureResource.new(Picture.find(2), {})
    relationship = picture.class._relationship(:file_properties)

    [true, false].each do |include_linkage|
      with_jsonapi_config(always_include_to_one_linkage_data: include_linkage) do
        [true, false].each do |cache|
          fragments = picture.class.find_related_fragments(picture.fragment, relationship, cache: cache)
          fragment = fragments.values.fetch(0)
          assert_equal [picture.identity], fragment.related_from.to_a
          assert_equal include_linkage ? [picture.identity] : [], fragment.related[:fileable].to_a
        end
      end
    end
  end

  def test_polymorphic_inverse_respects_the_relationship_scope_without_a_custom_join
    picture = V11::PictureResource.new(Picture.find(2), {})
    relationship = picture.class._relationship(:file_properties)
    context = { hidden_ids: [20002] }

    assert_empty picture.find_related_ids(relationship, context: context)
    assert_equal 0, picture.class.count_related(picture, relationship, context: context)
    assert_empty picture.class.find_included_fragments([picture.fragment], relationship, context: context)
  end

  def test_polymorphic_inverse_counts_use_the_same_relationship_filters_as_ids
    picture = V11::PictureResource.new(Picture.find(2), {})
    relationship = picture.class._relationship(:file_properties)
    FileProperties.find(20002).update!(tag_id: 501)

    { 'short' => [20002], 'happy' => [] }.each do |tag, expected|
      filters = { :'tag.name' => [tag] }
      assert_equal expected, picture.find_related_ids(relationship, filters: filters)
      assert_equal expected.size, picture.class.count_related(picture, relationship, filters: filters)
    end
  end

  def test_polymorphic_inverse_applies_custom_join_to_ids_and_counts
    document = V11::Scoped::DocumentResource.new(Document.find(1), {})
    relationship = document.class._relationship(:pictures)
    owner = { author_id: 1002 }
    other = { author_id: 1001 }

    assert_equal [2], document.find_related_ids(relationship, context: owner)
    assert_empty document.find_related_ids(relationship, context: other)
    assert_equal 1, document.class.count_related(document, relationship, context: owner)
    assert_equal 0, document.class.count_related(document, relationship, context: other)
  end

  def test_polymorphic_inverse_applies_custom_join_to_includes
    klass = V11::Scoped::DocumentResource
    documents = [1, 201].map { |id| klass.new(Document.find(id), {}) }
    relationship = klass._relationship(:pictures)

    [true, false].each do |cache|
      fragments = klass.find_included_fragments(documents.map(&:fragment), relationship,
                                                cache: cache, context: { author_id: 1001 })
      assert_equal [48], fragments.keys.map(&:id)
      assert_equal [documents.last.identity], fragments.values.first.related_from.to_a
    end
  end

  def test_find_related_polymorphic_fragments
    options = {}
    source_rids = [JSONAPI::ResourceIdentity.new(V11::PictureResource, 1),
                   JSONAPI::ResourceIdentity.new(V11::PictureResource, 2),
                   JSONAPI::ResourceIdentity.new(V11::PictureResource, 3)]
    source_fragments = source_rids.collect {|rid| JSONAPI::ResourceFragment.new(rid) }

    relationship = V11::PictureResource._relationship('imageable')
    related_fragments = V11::PictureResource.find_included_fragments(source_fragments, relationship, options)

    assert_equal 2, related_fragments.length
    assert related_fragments.keys.include?(JSONAPI::ResourceIdentity.new(V11::ProductResource, 1))
    assert related_fragments.keys.include?(JSONAPI::ResourceIdentity.new(V11::DocumentResource, 1))

    assert related_fragments.values[0].is_a?(JSONAPI::ResourceFragment)
    assert_equal 1, related_fragments.values[0].related_from.length

    assert related_fragments.values.select {|v| v.identity == JSONAPI::ResourceIdentity.new(V11::ProductResource, 1)}.present?
  end

  def test_find_related_polymorphic_fragments_cache_field
    options = { cache: true }
    source_rids = [JSONAPI::ResourceIdentity.new(V11::PictureResource, 1),
                   JSONAPI::ResourceIdentity.new(V11::PictureResource, 2),
                   JSONAPI::ResourceIdentity.new(V11::PictureResource, 3)]
    source_fragments = source_rids.collect {|rid| JSONAPI::ResourceFragment.new(rid) }

    relationship = V11::PictureResource._relationship('imageable')
    related_fragments = V11::PictureResource.find_included_fragments(source_fragments, relationship, options)

    assert_equal 2, related_fragments.length
    assert related_fragments.keys.include?(JSONAPI::ResourceIdentity.new(V11::ProductResource, 1))
    assert related_fragments.keys.include?(JSONAPI::ResourceIdentity.new(V11::DocumentResource, 1))

    assert related_fragments.values[0].is_a?(JSONAPI::ResourceFragment)
    assert_equal 1, related_fragments.values[0].related_from.length
    assert related_fragments.values[0].cache.is_a?(ActiveSupport::TimeWithZone)
    assert related_fragments.values[1].cache.is_a?(ActiveSupport::TimeWithZone)
  end

  def test_find_related_polymorphic_fragments_not_cached
    options = { cache: false }
    source_rids = [JSONAPI::ResourceIdentity.new(V11::PictureResource, 1),
                   JSONAPI::ResourceIdentity.new(V11::PictureResource, 2),
                   JSONAPI::ResourceIdentity.new(V11::PictureResource, 3)]
    source_fragments = source_rids.collect {|rid| JSONAPI::ResourceFragment.new(rid) }

    relationship = V11::PictureResource._relationship('imageable')
    related_fragments = V11::PictureResource.find_included_fragments(source_fragments, relationship, options)

    assert_equal 2, related_fragments.length
    assert related_fragments.keys.include?(JSONAPI::ResourceIdentity.new(V11::ProductResource, 1))
    assert related_fragments.keys.include?(JSONAPI::ResourceIdentity.new(V11::DocumentResource, 1))

    assert related_fragments.values[0].is_a?(JSONAPI::ResourceFragment)
    assert_equal 1, related_fragments.values[0].related_from.length
  end
end
