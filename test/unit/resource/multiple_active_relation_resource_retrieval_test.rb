require File.expand_path('../../../test_helper', __FILE__)

module VX
end

class MultipleActiveRelationResourceTest < ActiveSupport::TestCase
  module OneWay
    class PostResource < JSONAPI::Resource
      has_many :comments
    end

    class CommentResource < JSONAPI::Resource
      def self.records(options = {})
        super.where(author_id: options.fetch(:context).fetch(:author_id))
      end
    end
  end

  def test_related_id_lookup_passes_the_same_fragment_as_the_processor
    source = OneWay::PostResource.new(Post.find(1), {})
    relationship = OneWay::PostResource._relationship(:comments)
    lookup = lambda do |fragment, relation, options|
      assert_same source.fragment, fragment
      assert_same relationship, relation
      assert_equal 1002, options.dig(:context, :author_id)
      { JSONAPI::ResourceIdentity.new(OneWay::CommentResource, 2) => nil }
    end

    OneWay::PostResource.stub(:find_related_fragments, lookup) do
      assert_equal [2], source.find_related_ids(relationship, context: { author_id: 1002 })
    end
  end

  def test_related_records_respect_the_scope_without_an_inverse
    source = OneWay::PostResource.new(Post.find(1), {})
    relationship = OneWay::PostResource._relationship(:comments)
    options = { context: { author_id: 1002 } }

    assert_equal [2], source.find_related_ids(relationship, options)
    assert_equal 1, OneWay::PostResource.count_related(source, relationship, options)
    included = OneWay::PostResource.find_included_fragments([source.fragment], relationship, options)
    assert_equal [2], included.keys.map(&:id)
  end

  def teardown
    teardown_test_constant(::VX, :BaseResource)
    teardown_test_constant(::VX, :DuplicateSubBaseResource)
    teardown_test_constant(::VX, :InvalidSubBaseResource)
    teardown_test_constant(::VX, :ValidCustomBaseResource)
  end

  def teardown_test_constant(namespace, constant_name)
    return unless namespace.const_defined?(constant_name)
    namespace.send(:remove_const, constant_name)
  rescue NameError
  end

  def test_correct_resource_retrieval_strategy
    expected = 'JSONAPI::ActiveRelationRetrievalV10'
    default = JSONAPI.configuration.default_resource_retrieval_strategy
    assert_equal expected, default
    assert_nil JSONAPI::Resource._resource_retrieval_strategy_loaded

    expected = 'JSONAPI::ActiveRelationRetrievalV10'
    assert_silent do
      ::VX.module_eval <<~MODULE
        class BaseResource < JSONAPI::Resource
          abstract
        end
      MODULE
    end
    assert_equal expected, VX::BaseResource._resource_retrieval_strategy_loaded

    strategy = 'JSONAPI::ActiveRelationRetrievalV10'
    expected = 'JSONAPI::ActiveRelationRetrievalV10'
    assert_output nil, "Resource retrieval strategy #{expected} already loaded for VX::DuplicateSubBaseResource\n" do
      ::VX.module_eval <<~MODULE
        class DuplicateSubBaseResource < JSONAPI::Resource
          resource_retrieval_strategy '#{strategy}'
          abstract
        end
      MODULE
    end
    assert_equal expected, VX::DuplicateSubBaseResource._resource_retrieval_strategy_loaded

    strategy = 'JSONAPI::ActiveRelationRetrieval'
    expected = "Resource retrieval strategy #{default} already loaded for VX::InvalidSubBaseResource. Cannot load #{strategy}"
    ex = assert_raises ArgumentError do
      ::VX.module_eval <<~MODULE
        class InvalidSubBaseResource < JSONAPI::Resource
          resource_retrieval_strategy '#{strategy}'
          abstract
        end
      MODULE
    end
    assert_equal expected, ex.message

    strategy = 'JSONAPI::ActiveRelationRetrievalV10'
    expected = 'JSONAPI::ActiveRelationRetrievalV10'
    assert_silent do
      ::VX.module_eval <<~MODULE
        class ValidCustomBaseResource
          include JSONAPI::ResourceCommon
          root_resource
          abstract
          immutable
          resource_retrieval_strategy '#{strategy}'
        end
      MODULE
    end
    assert_equal expected, VX::ValidCustomBaseResource._resource_retrieval_strategy_loaded
  end
end
