require_relative '../test_helper'
require_relative '../../marine_plywood_nesting/sketchup/solid_adapter'

class SolidAdapterTest < Minitest::Test
  Bounds = Struct.new(:width, :height, :depth, keyword_init: true)
  Entity = Struct.new(:persistent_id, :name, :bounds, keyword_init: true)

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
end
