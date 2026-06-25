require_relative '../test_helper'
require_relative '../../marine_plywood_nesting/geometry/plane_frame'

class PlaneFrameTest < Minitest::Test
  def test_builds_frame_for_axis_aligned_box
    frame = MarinePlywoodNesting::Geometry::PlaneFrame.build(box(width: 100, depth: 50, thickness: 18), tolerance: 0.05)

    assert_in_delta 18.0, frame.thickness, 0.05
    assert_in_delta 0.0, frame.world_to_local.apply(frame.a_origin).z, 1e-6
    assert_in_delta 18.0, frame.world_to_local.apply(frame.b_origin).z, 1e-6
  end

  def test_builds_frame_for_rotated_and_translated_box
    solid = box(width: 120, depth: 40, thickness: 18, translate: [20, 30, 7], rotate_degrees: 30)
    frame = MarinePlywoodNesting::Geometry::PlaneFrame.build(solid, tolerance: 0.05)

    assert_in_delta 18.0, frame.thickness, 0.05
    assert_in_delta 0.0, frame.world_to_local.apply(frame.a_origin).z, 1e-6
  end

  def test_rejects_two_sided_pockets_and_variable_thickness
    assert_raises(ArgumentError) do
      MarinePlywoodNesting::Geometry::PlaneFrame.build(box(width: 100, depth: 50, thickness: 18, pockets: [:a, :b]), tolerance: 0.05)
    end

    tapered = box(width: 100, depth: 50, thickness: 18)
    tapered[:vertices][4][2] = 21

    assert_raises(ArgumentError) do
      MarinePlywoodNesting::Geometry::PlaneFrame.build(tapered, tolerance: 0.05)
    end
  end

  private

  def box(width:, depth:, thickness:, translate: [0, 0, 0], rotate_degrees: 0, pockets: [])
    radians = rotate_degrees * Math::PI / 180.0
    cos = Math.cos(radians)
    sin = Math.sin(radians)
    vertices = [
      [0, 0, 0], [width, 0, 0], [width, depth, 0], [0, depth, 0],
      [0, 0, thickness], [width, 0, thickness], [width, depth, thickness], [0, depth, thickness]
    ].map do |x, y, z|
      [(x * cos) - (y * sin) + translate[0], (x * sin) + (y * cos) + translate[1], z + translate[2]]
    end

    {
      vertices: vertices,
      faces: [
        [0, 1, 2, 3],
        [4, 7, 6, 5],
        [0, 4, 5, 1],
        [1, 5, 6, 2],
        [2, 6, 7, 3],
        [3, 7, 4, 0]
      ],
      pockets: pockets
    }
  end
end
