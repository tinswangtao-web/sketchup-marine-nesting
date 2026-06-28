require_relative '../test_helper'
require_relative '../../marine_plywood_nesting/sketchup/flatten_collector'

class FlattenCollectorTest < Minitest::Test
  Node = Struct.new(:persistent_id, :name, :transformation, :children, :panel_probe, keyword_init: true)
  Probe = Struct.new(:board, :width, :height, :thickness, :normal, keyword_init: true)

  class Adapter
    attr_reader :model_guid

    def initialize
      @model_guid = 'model'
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
      node.children || []
    end

    def faces(node)
      node.panel_probe ? [:face] : []
    end

    def manifold?(_node)
      true
    end

    def panel_probe(node)
      node.panel_probe
    end

    def payload(node)
      { 'id' => node.persistent_id.to_s, 'name' => node.name }
    end
  end

  def test_collects_board_leaf_items_and_counts_ignored_non_boards
    panel = node(2, 'Side panel', probe: Probe.new(board: true, width: 100, height: 50, thickness: 18, normal: [0, 0, 1]))
    handle = node(3, 'Handle', probe: Probe.new(board: false))
    root = node(1, 'Cabinet', children: [panel, handle])

    result = MarinePlywoodNesting::Sketchup::FlattenCollector.new(Adapter.new).collect([root])

    assert_equal 1, result.items.length
    assert_equal 1, result.ignored_count
    assert_equal 'Side panel', result.items.first.name
    assert_equal 100.0, result.items.first.width
    assert_equal 50.0, result.items.first.height
    assert_equal 18.0, result.items.first.thickness
  end

  def test_empty_selection_returns_no_items
    result = MarinePlywoodNesting::Sketchup::FlattenCollector.new(Adapter.new).collect([])

    assert_equal [], result.items
    assert_equal 0, result.ignored_count
  end

  def test_uses_original_leaf_entity_when_adapter_also_provides_analysis_payload
    panel = node(4, 'Bottom panel', probe: Probe.new(board: true, width: 120, height: 60, thickness: 18, normal: [0, 0, 1]))

    result = MarinePlywoodNesting::Sketchup::FlattenCollector.new(Adapter.new).collect([panel])

    assert_equal 1, result.items.length
    assert_same panel, result.items.first.source
    assert_equal 0, result.ignored_count
  end

  private

  def node(id, name, children: [], probe: nil)
    Node.new(
      persistent_id: id,
      name: name,
      transformation: MarinePlywoodNesting::Sketchup::LeafCollector::IDENTITY,
      children: children,
      panel_probe: probe
    )
  end
end
