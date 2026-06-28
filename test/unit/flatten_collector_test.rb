require_relative '../test_helper'
require_relative '../../marine_plywood_nesting/config'
require_relative '../../marine_plywood_nesting/sketchup/flatten_collector'

class FlattenCollectorTest < Minitest::Test
  Node = Struct.new(:persistent_id, :name, :transformation, :children, :dimensions, :normal, :visible, :manifold, :direct_faces, :obstacle_bounds, :payload, keyword_init: true)
  Probe = Struct.new(:board, :width, :height, :thickness, :normal, :layout_max_z, keyword_init: true)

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
      node.direct_faces ? [:face] : []
    end

    def visible?(node)
      node.visible
    end

    def manifold?(node)
      node.manifold
    end

    def panel_probe(node, config: nil, require_manifold: true)
      return Probe.new(board: false) if require_manifold && !node.manifold
      return Probe.new(board: false) unless node.direct_faces

      sorted = node.dimensions.sort
      measured_thickness = sorted[0]
      thickness = measured_thickness
      if config
        matches = config.thickness_presets.select { |preset| (preset - measured_thickness).abs <= config.thickness_tolerance }
        return Probe.new(board: false) unless matches.length == 1

        thickness = matches.first
      end

      return Probe.new(board: false) unless sorted[2] / measured_thickness >= 3.0 && sorted[1] / measured_thickness >= 2.0

      Probe.new(board: true, width: sorted[2], height: sorted[1], thickness: thickness, normal: node.normal, layout_max_z: sorted[0] + 64.0)
    end

    def bounds_xy_mm(node, _world_transform)
      node.obstacle_bounds
    end

    def payload(node)
      node.payload || { 'id' => node.persistent_id.to_s, 'name' => node.name }
    end
  end

  def test_collects_board_leaf_items_and_counts_ignored_non_boards
    panel = node(2, 'Side panel', dimensions: [100, 50, 18])
    handle = node(3, 'Handle', dimensions: [30, 28, 22])
    root = node(1, 'Cabinet', children: [panel, handle], direct_faces: false)

    result = collector.collect([root])

    assert_equal 1, result.items.length
    assert_equal 1, result.ignored_count
    assert_equal 'Side panel', result.items.first.name
    assert_equal 100.0, result.items.first.width
    assert_equal 50.0, result.items.first.height
    assert_equal 18.0, result.items.first.thickness
  end

  def test_empty_selection_returns_no_items
    result = collector.collect([])

    assert_equal [], result.items
    assert_equal 0, result.ignored_count
  end

  def test_uses_original_leaf_entity_when_adapter_also_provides_analysis_payload
    panel = node(4, 'Bottom panel', dimensions: [120, 60, 18])

    result = collector.collect([panel])

    assert_equal 1, result.items.length
    assert_same panel, result.items.first.source
    assert_equal 0, result.ignored_count
  end

  def test_collects_visible_non_manifold_board_when_thickness_matches_preset
    board = node(5, 'Loose 18mm board', dimensions: [420, 280, 18], manifold: false)

    result = collector.collect([board])

    assert_equal 1, result.items.length
    assert_equal 'Loose 18mm board', result.items.first.name
    assert_equal 18.0, result.items.first.thickness
    assert_equal 0, result.ignored_count
  end

  def test_ignores_hidden_matching_board
    hidden = node(6, 'Hidden cushion', dimensions: [440, 280, 18], visible: false)

    result = collector.collect([hidden])

    assert_equal [], result.items
    assert_equal 1, result.ignored_count
  end

  def test_ignores_wheel_like_geometry_that_does_not_match_thickness_preset
    wheel = node(7, 'Wheel', dimensions: [18.9, 18.9, 0.54])

    result = collector.collect([wheel])

    assert_equal [], result.items
    assert_equal 1, result.ignored_count
  end

  def test_collects_matching_parent_board_without_descending_into_children
    decorative_child = node(9, 'Decorative child', dimensions: [18.9, 18.9, 0.54])
    parent_board = node(8, 'Board with nested detail', dimensions: [380, 260, 18], children: [decorative_child], manifold: false)

    result = collector.collect([parent_board])

    assert_equal ['Board with nested detail'], result.items.map(&:name)
    assert_same parent_board, result.items.first.source
    assert_equal 0, result.ignored_count
  end

  def test_counts_complex_non_board_branch_as_one_ignored_object_when_no_child_boards_match
    wheel_part = node(11, 'Wheel inner detail', dimensions: [18.9, 18.9, 0.54])
    wheel_assembly = node(10, 'Wheel assembly', dimensions: [49.8, 44.3, 21.6], children: [wheel_part], manifold: false)

    result = collector.collect([wheel_assembly])

    assert_equal [], result.items
    assert_equal 1, result.ignored_count
  end

  def test_reports_visible_non_board_obstacles_for_layout_avoidance
    wheel = node(12, 'Wheel', dimensions: [18.9, 18.9, 0.54], obstacle_bounds: { min_x: 24.0, min_y: 12.0, max_x: 42.0, max_y: 30.0 })

    result = collector.collect([wheel])

    assert_equal [], result.items
    assert_equal 1, result.ignored_count
    obstacle = result.obstacles.first
    assert_equal 'Wheel', obstacle.name
    assert_equal [24.0, 12.0, 42.0, 30.0], obstacle.to_h.values_at(:min_x, :min_y, :max_x, :max_y)
  end

  def test_collects_blind_pockets_for_flatten_depth_labels
    panel = node(
      13,
      'Grooved panel',
      dimensions: [100, 50, 18],
      payload: {
        'id' => 'source-panel',
        'name' => 'Grooved panel',
        'thickness' => 18.0,
        'a_face_loops' => [
          { 'kind' => 'outer', 'through' => false, 'points' => [[0, 0], [100, 0], [100, 50], [0, 50]] }
        ],
        'pockets' => [
          { 'depth' => 6.0, 'bottom' => 'parallel_planar', 'side' => 'a', 'points' => [[20, 10], [20, 20], [40, 20], [40, 10]] }
        ]
      }
    )

    item = collector.collect([panel]).items.first

    assert_respond_to item, :pockets
    assert_equal 1, item.pockets.length
    assert_equal 6.0, item.pockets.first.fetch(:depth)
    assert_equal [[20.0, 10.0], [20.0, 20.0], [40.0, 20.0], [40.0, 10.0]], item.pockets.first.fetch(:contour)
  end

  def test_collects_flattened_max_z_for_labels_above_moved_board
    panel = node(14, 'Offset panel', dimensions: [100, 50, 18])

    item = collector.collect([panel]).items.first

    assert_respond_to item, :layout_max_z
    assert_equal 82.0, item.layout_max_z
  end

  private

  def collector
    MarinePlywoodNesting::Sketchup::FlattenCollector.new(Adapter.new, config: MarinePlywoodNesting::Config.default)
  end

  def node(id, name, children: [], dimensions: [100, 50, 18], normal: [0, 0, 1], visible: true, manifold: true, direct_faces: true, obstacle_bounds: nil, payload: nil)
    Node.new(
      persistent_id: id,
      name: name,
      transformation: MarinePlywoodNesting::Sketchup::LeafCollector::IDENTITY,
      children: children,
      dimensions: dimensions,
      normal: normal,
      visible: visible,
      manifold: manifold,
      direct_faces: direct_faces,
      obstacle_bounds: obstacle_bounds,
      payload: payload
    )
  end
end
