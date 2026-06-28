require_relative '../test_helper'
require_relative '../../marine_plywood_nesting/export/export_model'

class ExportModelTest < Minitest::Test
  def test_builds_deep_export_copy_with_dogbones_and_circle_normalization_warnings
    job = {
      sheets: [
        {
          index: 0,
          width: 100,
          height: 100,
          margin: 2,
          parts: [
            {
              id: 'P1',
              outer: [[10, 10], [40, 10], [40, 40], [10, 40]],
              inner: [[[15, 15], [25, 15], [25, 25], [15, 25]]],
              circles: [regular_polygon_vertices(centre: [60, 60], radius: 8, segments: 24)]
            }
          ]
        }
      ]
    }
    original = Marshal.load(Marshal.dump(job))

    model = MarinePlywoodNesting::Export::ExportModel.build(job, cutter_diameter: 6.0, tolerance_mm: 0.05)

    assert_equal original, job
    assert_equal 4, model.sheets.first.parts.first.dogbones.length
    assert_equal :circle, model.sheets.first.parts.first.normalized_circles.first.type
    assert_empty model.issues
  end

  def test_blocks_sheet_bounds_and_part_spacing_failures
    job = {
      sheets: [
        {
          index: 0,
          width: 50,
          height: 50,
          margin: 2,
          parts: [
            { id: 'P1', outer: [[1, 1], [20, 1], [20, 20], [1, 20]], inner: [], circles: [] },
            { id: 'P2', outer: [[21, 1], [40, 1], [40, 20], [21, 20]], inner: [], circles: [] }
          ]
        }
      ]
    }

    model = MarinePlywoodNesting::Export::ExportModel.build(job, cutter_diameter: 6.0, tolerance_mm: 0.05, spacing_mm: 6.0)

    assert_equal ['part_spacing', 'sheet_bounds'], model.issues.map(&:code).uniq.sort
  end

  def test_spacing_validation_uses_true_contours_not_overlapping_bounding_boxes
    job = {
      sheets: [
        {
          index: 0,
          width: 100,
          height: 100,
          margin: 2,
          parts: [
            {
              id: 'L',
              outer: [[10, 10], [60, 10], [60, 20], [20, 20], [20, 60], [10, 60]],
              inner: [],
              circles: []
            },
            {
              id: 'NESTED_NEAR_NOTCH',
              outer: [[30, 30], [50, 30], [50, 50], [30, 50]],
              inner: [],
              circles: []
            }
          ]
        }
      ]
    }

    model = MarinePlywoodNesting::Export::ExportModel.build(job, cutter_diameter: 6.0, tolerance_mm: 0.05, spacing_mm: 6.0)

    assert_empty model.issues.select { |issue| issue.code == 'part_spacing' }
  end

  private

  def regular_polygon_vertices(centre:, radius:, segments:)
    segments.times.map do |index|
      angle = (2 * Math::PI * index) / segments
      [centre[0] + (Math.cos(angle) * radius), centre[1] + (Math.sin(angle) * radius)]
    end
  end
end
