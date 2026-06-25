require_relative '../test_helper'
require_relative '../../marine_plywood_nesting/config'

class ConfigTest < Minitest::Test
  class MemoryStore
    attr_reader :writes

    def initialize(payload = nil)
      @payload = payload
      @writes = []
    end

    def read(dictionary)
      @read_dictionary = dictionary
      @payload
    end

    def write(dictionary, payload)
      @writes << [dictionary, payload]
    end
  end

  def test_default_values_match_first_version_spec
    config = MarinePlywoodNesting::Config.default

    assert_equal [1220.0, 2440.0, 2.0, 6.0],
                 [config.sheet_width, config.sheet_height, config.edge_margin, config.part_spacing]
    assert_equal [6.0, 9.0, 12.0, 15.0, 18.0, 21.0, 24.0], config.thickness_presets
    assert_equal 6.0, config.cutter_diameter
  end

  def test_rejects_invalid_dimensions_and_presets
    config = MarinePlywoodNesting::Config.default

    assert_raises(ArgumentError) { config.with(sheet_width: 0) }
    assert_raises(ArgumentError) { config.with(sheet_height: -1) }
    assert_raises(ArgumentError) { config.with(edge_margin: -0.1) }
    assert_raises(ArgumentError) { config.with(part_spacing: -0.1) }
    assert_raises(ArgumentError) { config.with(cutter_diameter: 0) }
    assert_raises(ArgumentError) { config.with(thickness_presets: [18, 18]) }
  end

  def test_load_merges_store_values_and_save_round_trips_hash
    store = MemoryStore.new('sheet_width' => 2500, 'thickness_presets' => [12, 18])
    config = MarinePlywoodNesting::Config.load(store)

    assert_equal 2500.0, config.sheet_width
    assert_equal 2440.0, config.sheet_height
    assert_equal [12.0, 18.0], config.thickness_presets

    config.save(store)

    assert_equal 'marine_plywood_nesting', store.writes.first.first
    assert_equal 2500.0, store.writes.first.last[:sheet_width]
    assert_equal [12.0, 18.0], store.writes.first.last[:thickness_presets]
  end
end
