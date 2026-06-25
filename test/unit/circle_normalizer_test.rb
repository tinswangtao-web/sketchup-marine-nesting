require_relative '../test_helper'
require_relative '../../marine_plywood_nesting/export/circle_normalizer'

class CircleNormalizerTest < Minitest::Test
  def test_converts_even_vertex_approximate_circle_to_circle_entity
    polygon = regular_polygon_vertices(centre: [120.0, 80.0], radius: 15.0, segments: 24)
    contour = MarinePlywoodNesting::Export::ExportContour.new(layer: 'T18_CUT', kind: :cut, vertices: polygon, source_contour_id: 'P1-H1')

    result = MarinePlywoodNesting::Export::CircleNormalizer.normalize(contour: contour, tolerance_mm: 0.05)

    assert_equal :circle, result.entity.type
    assert_in_delta 120.0, result.entity.centre.x, 1e-6
    assert_in_delta 80.0, result.entity.centre.y, 1e-6
    assert_in_delta 15.0, result.entity.radius, 0.05
    assert_equal 'T18_CUT', result.entity.layer
    assert_empty result.warnings
    assert_equal polygon, contour.vertices
  end

  def test_skips_odd_vertex_approximate_circle_with_warning
    polygon = regular_polygon_vertices(centre: [0.0, 0.0], radius: 10.0, segments: 25)
    contour = MarinePlywoodNesting::Export::ExportContour.new(layer: 'T18_CUT', kind: :cut, vertices: polygon)

    skipped = MarinePlywoodNesting::Export::CircleNormalizer.normalize(contour: contour, tolerance_mm: 0.05)

    assert_equal :polyline, skipped.entity.type
    assert_equal 'odd_vertex_count', skipped.warnings.first.code
  end

  def test_skips_non_symmetric_or_arc_contours
    polygon = regular_polygon_vertices(centre: [0.0, 0.0], radius: 10.0, segments: 24)
    polygon[3] = [polygon[3][0] + 2.0, polygon[3][1]]
    contour = MarinePlywoodNesting::Export::ExportContour.new(layer: 'T18_CUT', kind: :cut, vertices: polygon)
    skipped = MarinePlywoodNesting::Export::CircleNormalizer.normalize(contour: contour, tolerance_mm: 0.05)
    assert_equal 'inconsistent_opposite_midpoint', skipped.warnings.first.code

    arc_contour = MarinePlywoodNesting::Export::ExportContour.new(layer: 'T18_CUT', kind: :cut, vertices: regular_polygon_vertices(centre: [0, 0], radius: 10, segments: 24), arcs: [:arc])
    skipped = MarinePlywoodNesting::Export::CircleNormalizer.normalize(contour: arc_contour, tolerance_mm: 0.05)
    assert_equal 'existing_arc', skipped.warnings.first.code
  end

  def test_skips_symmetric_radius_consistent_vertices_that_are_not_ordered_around_circle
    ordered = regular_polygon_vertices(centre: [0.0, 0.0], radius: 10.0, segments: 24)
    shuffled = ordered.each_slice(2).flat_map(&:reverse)
    contour = MarinePlywoodNesting::Export::ExportContour.new(layer: 'T18_CUT', kind: :cut, vertices: shuffled)

    skipped = MarinePlywoodNesting::Export::CircleNormalizer.normalize(contour: contour, tolerance_mm: 0.05)

    assert_equal :polyline, skipped.entity.type
    assert_equal 'unordered_vertices', skipped.warnings.first.code
  end

  private

  def regular_polygon_vertices(centre:, radius:, segments:)
    segments.times.map do |index|
      angle = (2 * Math::PI * index) / segments
      [centre[0] + (Math.cos(angle) * radius), centre[1] + (Math.sin(angle) * radius)]
    end
  end
end
