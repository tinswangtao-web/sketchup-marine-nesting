require_relative '../test_helper'
require_relative '../../marine_plywood_nesting/sketchup/solid_adapter'

class SolidAdapterTest < Minitest::Test
  Bounds = Struct.new(:width, :height, :depth, keyword_init: true)
  Entity = Struct.new(:persistent_id, :name, :bounds, :entities, keyword_init: true)
  Point = Struct.new(:x, :y, :z) do
    def [](index)
      [x, y, z].fetch(index)
    end
  end
  Vertex = Struct.new(:position)
  Loop = Struct.new(:vertices, :outer, keyword_init: true) do
    def outer?
      outer
    end
  end
  Face = Struct.new(:normal, :loops, :area, keyword_init: true) do
    def outer_loop
      loops.first
    end
  end

  def test_payload_converts_axis_aligned_box_to_fixture_shape
    adapter = MarinePlywoodNesting::Sketchup::SolidAdapter.new(model_guid: 'model')
    entity = Entity.new(
      persistent_id: 7,
      name: '18mm shelf',
      bounds: Bounds.new(width: 100.0 / 25.4, height: 50.0 / 25.4, depth: 18.0 / 25.4)
    )

    payload = adapter.payload(entity)

    assert_equal '18mm shelf', payload.fetch('name')
    assert_in_delta 18.0, payload.fetch('thickness'), 0.001
    assert_equal [[0.0, 0.0], [100.0, 0.0], [100.0, 50.0], [0.0, 50.0]], payload.fetch('a_face_loops').first.fetch('points')
    assert_equal [], payload.fetch('pockets')
  end

  def test_payload_uses_largest_face_loops_for_concave_outer_and_through_cut
    adapter = MarinePlywoodNesting::Sketchup::SolidAdapter.new(model_guid: 'model')
    outer = loop_for([[10, 20, 18], [130, 20, 18], [130, 60, 18], [90, 60, 18], [90, 100, 18], [10, 100, 18]], outer: true)
    hole = loop_for([[30, 40, 18], [40, 40, 18], [40, 50, 18], [30, 50, 18]], outer: false)
    top_face = Face.new(normal: [0, 0, 1], loops: [outer, hole], area: 8000.0)
    side_face = Face.new(normal: [1, 0, 0], loops: [loop_for([[10, 20, 0], [10, 100, 0], [10, 100, 18], [10, 20, 18]], outer: true)], area: 1440.0)
    entity = Entity.new(
      persistent_id: 11,
      name: 'L shelf with cable slot',
      bounds: Bounds.new(width: 130.0 / 25.4, height: 100.0 / 25.4, depth: 18.0 / 25.4),
      entities: [side_face, top_face]
    )

    payload = adapter.payload(entity)
    loops = payload.fetch('a_face_loops')

    assert_equal 2, loops.length
    assert_equal 'outer', loops[0].fetch('kind')
    assert_equal false, loops[0].fetch('through')
    assert_points_in_delta [[0.0, 0.0], [120.0, 0.0], [120.0, 40.0], [80.0, 40.0], [80.0, 80.0], [0.0, 80.0]], loops[0].fetch('points')
    assert_equal 'inner', loops[1].fetch('kind')
    assert_equal true, loops[1].fetch('through')
    assert_points_in_delta [[20.0, 20.0], [30.0, 20.0], [30.0, 30.0], [20.0, 30.0]], loops[1].fetch('points')
  end

  def test_panel_probe_accepts_flat_solid_board
    adapter = MarinePlywoodNesting::Sketchup::SolidAdapter.new(model_guid: 'model')
    entity = Entity.new(
      persistent_id: 21,
      name: '18mm shelf',
      bounds: Bounds.new(width: 100.0 / 25.4, height: 50.0 / 25.4, depth: 18.0 / 25.4),
      entities: [Face.new(normal: [0, 0, 1], loops: [loop_for([[0, 0, 18], [100, 0, 18], [100, 50, 18], [0, 50, 18]], outer: true)], area: 5000.0)]
    )

    probe = adapter.panel_probe(entity)

    assert_equal true, probe.board
    assert_in_delta 100.0, probe.width, 0.001
    assert_in_delta 50.0, probe.height, 0.001
    assert_in_delta 18.0, probe.thickness, 0.001
  end

  def test_panel_probe_ignores_non_board_proportions
    adapter = MarinePlywoodNesting::Sketchup::SolidAdapter.new(model_guid: 'model')
    entity = Entity.new(
      persistent_id: 22,
      name: 'Handle',
      bounds: Bounds.new(width: 30.0 / 25.4, height: 28.0 / 25.4, depth: 22.0 / 25.4),
      entities: [Face.new(normal: [0, 0, 1], loops: [loop_for([[0, 0, 22], [30, 0, 22], [30, 28, 22], [0, 28, 22]], outer: true)], area: 840.0)]
    )

    probe = adapter.panel_probe(entity)

    assert_equal false, probe.board
  end

  private

  def loop_for(points, outer:)
    Loop.new(vertices: points.map { |point| Vertex.new(mm_point(*point)) }, outer: outer)
  end

  def mm_point(x, y, z)
    Point.new(x / 25.4, y / 25.4, z / 25.4)
  end

  def assert_points_in_delta(expected, actual)
    assert_equal expected.length, actual.length
    expected.zip(actual).each do |expected_point, actual_point|
      assert_in_delta expected_point[0], actual_point[0], 0.001
      assert_in_delta expected_point[1], actual_point[1], 0.001
    end
  end
end
