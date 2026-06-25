require_relative '../test_helper'
require_relative '../../marine_plywood_nesting/geometry/thickness_matcher'

class ThicknessMatcherTest < Minitest::Test
  def test_matches_exactly_one_preset_within_tolerance
    result = MarinePlywoodNesting::Geometry::ThicknessMatcher.new([12, 18, 24], 0.2).match(18.05)

    assert_equal :matched, result.status
    assert_equal 18.0, result.value
  end

  def test_reports_unmatched_and_ambiguous_candidates
    unmatched = MarinePlywoodNesting::Geometry::ThicknessMatcher.new([12, 18], 0.2).match(20)
    ambiguous = MarinePlywoodNesting::Geometry::ThicknessMatcher.new([17.9, 18.1], 0.2).match(18.0)

    assert_equal :unmatched, unmatched.status
    assert_equal [], unmatched.candidates
    assert_equal :ambiguous, ambiguous.status
    assert_equal [17.9, 18.1], ambiguous.candidates
  end
end
