require 'json'
require_relative '../test_helper'
require_relative '../../marine_plywood_nesting/sketchup/leaf_collector'

class LeafCollectorTest < Minitest::Test
  FixtureNode = Struct.new(:persistent_id, :name, :transformation, :faces, :children, :manifold, keyword_init: true)

  class FixtureAdapter
    attr_reader :model_guid

    def initialize(model_guid:)
      @model_guid = model_guid
    end

    def persistent_id(node)
      node.persistent_id
    end

    def name(node)
      node.name
    end

    def transformation(node)
      node.transformation
    end

    def children(node)
      node.children
    end

    def faces(node)
      node.faces.reject { |face| face['hidden'] }
    end

    def payload(node)
      node.name
    end

    def manifold?(node)
      node.manifold
    end
  end

  def test_collects_only_lowest_physical_leaf_instances
    data = fixture_data
    roots = data.fetch('selection').map { |payload| build_node(payload) }
    parts = MarinePlywoodNesting::Sketchup::LeafCollector.new(FixtureAdapter.new(model_guid: data.fetch('model_guid'))).collect(roots)

    assert_equal %w[12/31 12/44/8 12/44/9 12/80/81], parts.map(&:instance_path)
    assert_equal 'Side panel', parts.first.name
    assert_equal 'Side panel', parts.first.node
    refute_includes parts.map(&:instance_path), '12'
    refute_includes parts.map(&:instance_path), '12/60'
    refute_includes parts.map(&:instance_path), '12/70'
    refute_includes parts.map(&:instance_path), '12/80'
  end

  def test_composes_transforms_at_every_level
    data = fixture_data
    roots = data.fetch('selection').map { |payload| build_node(payload) }
    parts = MarinePlywoodNesting::Sketchup::LeafCollector.new(FixtureAdapter.new(model_guid: data.fetch('model_guid'))).collect(roots)

    assert_equal [1.0, 0.0, 0.0, 110.0, 0.0, 1.0, 0.0, 20.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0],
                 parts[1].world_transform
    assert_equal [1.0, 0.0, 0.0, 160.0, 0.0, 1.0, 0.0, 20.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0],
                 parts[2].world_transform
  end

  def test_stable_ids_use_model_guid_and_physical_instance_path
    data = fixture_data
    roots = data.fetch('selection').map { |payload| build_node(payload) }
    collector = MarinePlywoodNesting::Sketchup::LeafCollector.new(FixtureAdapter.new(model_guid: data.fetch('model_guid')))

    first = collector.collect(roots)
    second = collector.collect(roots)

    assert_equal first.map(&:id), second.map(&:id)
    assert_equal first.map(&:id).uniq, first.map(&:id)
    assert first.all? { |part| part.id.match?(/\AP-[0-9A-F]{12}\z/) }
  end

  private

  def fixture_data
    JSON.parse(File.read(File.expand_path('../fixtures/instance_tree.json', __dir__)))
  end

  def build_node(payload)
    FixtureNode.new(
      persistent_id: payload.fetch('persistent_id'),
      name: payload.fetch('name'),
      transformation: payload.fetch('transform'),
      faces: payload.fetch('faces'),
      children: payload.fetch('children').map { |child| build_node(child) },
      manifold: payload.fetch('manifold', true)
    )
  end
end
