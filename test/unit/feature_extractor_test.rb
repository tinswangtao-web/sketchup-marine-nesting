require 'json'
require_relative '../test_helper'
require_relative '../../marine_plywood_nesting/geometry/feature_extractor'

class FeatureExtractorTest < Minitest::Test
  def test_extracts_rectangular_outer_contour_counter_clockwise
    part = extractor.extract(fixture('rectangular_panel'))

    assert_equal 'P001', part.id
    assert_equal [[0.0, 0.0], [100.0, 0.0], [100.0, 50.0], [0.0, 50.0]], part.outer.points
    assert_equal :counter_clockwise, part.outer.winding
    assert_empty part.through_cuts
    assert_empty part.features
  end

  def test_extracts_concave_outer_and_through_hole_slot_clockwise
    part = extractor.extract(fixture('concave_with_hole_slot'))

    assert_equal 6, part.outer.points.length
    assert_equal 2, part.through_cuts.length
    assert part.through_cuts.all?(&:closed?)
    assert part.through_cuts.all? { |cut| cut.winding == :clockwise }
  end

  def test_extracts_stepped_pocket_depths_as_closed_features
    part = extractor.extract(fixture('stepped_hole'))

    assert_equal [6.0, 9.0], part.features.map(&:depth).sort
    assert part.features.all? { |feature| feature.contour.closed? }
    assert part.features.all? { |feature| feature.kind == :pocket }
  end

  def test_merges_equal_depths_within_tolerance_and_handles_noise
    part = extractor.extract(fixture('noisy_equal_depth_pockets'))

    assert_equal [6.0, 6.0], part.features.map(&:depth)
    assert_equal :counter_clockwise, part.outer.winding
  end

  def test_rejects_double_sided_and_unsupported_bottoms
    double_sided = assert_raises(MarinePlywoodNesting::Geometry::FeatureExtractor::ExtractionError) do
      extractor.extract(fixture('double_sided_pocket'))
    end
    assert_equal :double_sided_pocket, double_sided.code

    unsupported = assert_raises(MarinePlywoodNesting::Geometry::FeatureExtractor::ExtractionError) do
      extractor.extract(fixture('unsupported_bottoms'))
    end
    assert_equal :unsupported_sloped_bottom, unsupported.code
  end

  def test_rejects_disconnected_solids
    error = assert_raises(MarinePlywoodNesting::Geometry::FeatureExtractor::ExtractionError) do
      extractor.extract(fixture('disconnected_solid'))
    end

    assert_equal :disconnected_solid, error.code
  end

  private

  def extractor
    MarinePlywoodNesting::Geometry::FeatureExtractor.new(tolerance: 0.05)
  end

  def fixture(name)
    JSON.parse(File.read(File.expand_path("../fixtures/features/#{name}.json", __dir__)))
  end
end
