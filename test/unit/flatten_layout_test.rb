require_relative '../test_helper'
require_relative '../../marine_plywood_nesting/flatten/layout'

class FlattenLayoutTest < Minitest::Test
  def test_lays_out_parts_in_rows_with_spacing_and_no_overlap
    items = [
      { id: 'P1', width: 100.0, height: 50.0 },
      { id: 'P2', width: 80.0, height: 40.0 },
      { id: 'P3', width: 30.0, height: 70.0 }
    ]

    result = MarinePlywoodNesting::Flatten::Layout.new(spacing: 10.0, max_row_width: 190.0).call(items)

    assert_equal ['P1', 'P2', 'P3'], result.map { |entry| entry.fetch(:id) }
    assert_equal [0.0, 0.0], result[0].values_at(:x, :y)
    assert_equal [110.0, 0.0], result[1].values_at(:x, :y)
    assert_equal [0.0, 60.0], result[2].values_at(:x, :y)
    refute_overlap(result[0], result[1], 10.0)
    refute_overlap(result[0], result[2], 10.0)
    refute_overlap(result[1], result[2], 10.0)
  end

  def test_empty_layout_returns_empty_array
    assert_equal [], MarinePlywoodNesting::Flatten::Layout.new(spacing: 6.0).call([])
  end

  def test_places_parts_around_reserved_obstacles
    items = [{ id: 'P1', width: 100.0, height: 50.0 }]
    obstacles = [{ min_x: 20.0, min_y: -10.0, max_x: 80.0, max_y: 60.0 }]

    result = MarinePlywoodNesting::Flatten::Layout.new(spacing: 10.0, max_row_width: 220.0, obstacles: obstacles).call(items)

    assert_equal [90.0, 0.0], result.first.values_at(:x, :y)
    refute_overlap(result.first, { id: 'wheel', x: 20.0, y: -10.0, width: 60.0, height: 70.0 }, 10.0)
  end

  private

  def refute_overlap(a, b, spacing)
    separated =
      a.fetch(:x) + a.fetch(:width) + spacing <= b.fetch(:x) ||
      b.fetch(:x) + b.fetch(:width) + spacing <= a.fetch(:x) ||
      a.fetch(:y) + a.fetch(:height) + spacing <= b.fetch(:y) ||
      b.fetch(:y) + b.fetch(:height) + spacing <= a.fetch(:y)
    assert separated, "#{a.fetch(:id)} overlaps #{b.fetch(:id)}"
  end
end
