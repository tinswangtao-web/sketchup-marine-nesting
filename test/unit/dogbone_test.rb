require_relative '../test_helper'
require_relative '../../marine_plywood_nesting/geometry/dogbone'

class DogboneTest < Minitest::Test
  def test_adds_diagonal_dogbone_arcs_to_rectilinear_inner_loop_without_mutating_input
    original = rectangle
    frozen_copy = Marshal.load(Marshal.dump(original))

    result = MarinePlywoodNesting::Geometry::Dogbone.apply(original, cutter_diameter: 6.0)

    assert_equal 4, result.arcs.length
    assert result.arcs.all? { |arc| (arc.radius - 3.0).abs < 1e-6 }
    first = result.arcs.first
    assert_equal 'circle-45', first.type
    assert_in_delta 12.1213, first.center[0], 0.001
    assert_in_delta 12.1213, first.center[1], 0.001
    assert_in_delta 10.0, first.start_point[0], 0.001
    assert_in_delta 14.2426, first.start_point[1], 0.001
    assert_in_delta 14.2426, first.end_point[0], 0.001
    assert_in_delta 10.0, first.end_point[1], 0.001
    refute_in_delta 0.0, first.bulge, 1e-6
    assert_equal frozen_copy, original
    assert result.arcs.all? { |arc| arc.center.length == 2 }
  end

  def test_dogbones_only_concave_outer_vertices
    result = MarinePlywoodNesting::Geometry::Dogbone.apply(l_shape, cutter_diameter: 6.0, loop_type: :outer)

    assert_equal 1, result.arcs.length
    assert_equal [20.0, 10.0], result.arcs.first.corner
  end

  def test_dogbones_convex_hole_vertices
    result = MarinePlywoodNesting::Geometry::Dogbone.apply(rectangle, cutter_diameter: 6.0, loop_type: :inner)

    assert_equal [0, 1, 2, 3], result.arcs.map(&:corner_index)
  end

  def test_uses_short_leg_fallback_when_one_adjacent_edge_is_too_short_for_standard_patch
    result = MarinePlywoodNesting::Geometry::Dogbone.apply(narrow_rectangle, cutter_diameter: 6.0, loop_type: :inner)

    assert_equal 4, result.arcs.length
    assert_equal ['circle-short-leg'], result.arcs.map(&:type).uniq
    assert_empty result.warnings
  end

  def test_excludes_convex_outer_loops_and_existing_arcs
    outer = rectangle
    result = MarinePlywoodNesting::Geometry::Dogbone.apply(outer, cutter_diameter: 6.0, loop_type: :outer)
    assert_empty result.arcs

    with_arc = { vertices: rectangle, arcs: [{ center: [0, 0], radius: 5 }] }
    result = MarinePlywoodNesting::Geometry::Dogbone.apply(with_arc, cutter_diameter: 6.0)
    assert_empty result.arcs
    assert_equal ['existing_arc'], result.warnings.map(&:code)
  end

  def test_reports_degenerate_and_short_edges
    degenerate = [[0, 0], [0, 0], [10, 0], [10, 10]]
    error = MarinePlywoodNesting::Geometry::Dogbone.apply(degenerate, cutter_diameter: 6.0)
    assert_equal ['degenerate_edge'], error.warnings.map(&:code)

    short = [[0, 0], [4, 0], [4, 4], [0, 4]]
    error = MarinePlywoodNesting::Geometry::Dogbone.apply(short, cutter_diameter: 6.0)
    assert_equal ['insufficient_edge_length'], error.warnings.map(&:code)
  end

  private

  def rectangle
    [[10.0, 10.0], [40.0, 10.0], [40.0, 30.0], [10.0, 30.0]]
  end

  def narrow_rectangle
    [[0.0, 0.0], [4.0, 0.0], [4.0, 30.0], [0.0, 30.0]]
  end

  def l_shape
    [[0.0, 0.0], [30.0, 0.0], [30.0, 10.0], [20.0, 10.0], [20.0, 20.0], [0.0, 20.0]]
  end
end
