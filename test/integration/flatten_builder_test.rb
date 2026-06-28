require_relative '../test_helper'
require_relative '../../marine_plywood_nesting/sketchup/flatten_builder'
require_relative '../../marine_plywood_nesting/sketchup/flatten_collector'

class FlattenBuilderTest < Minitest::Test
  FakeModel = Struct.new(:operations, :active_entities, keyword_init: true) do
    def start_operation(name, disable_ui)
      operations << [:start, name, disable_ui]
    end

    def commit_operation
      operations << [:commit]
    end

    def abort_operation
      operations << [:abort]
    end
  end

  class Entities
    attr_reader :groups, :texts

    def initialize
      @groups = []
      @texts = []
    end

    def add_group
      group = Group.new
      groups << group
      group
    end

    def add_text(text, point)
      texts << [text, point]
    end
  end

  class Group
    attr_accessor :name, :locked
    attr_reader :entities

    def initialize
      @entities = GroupEntities.new
    end
  end

  class GroupEntities
    attr_reader :instances, :texts

    def initialize
      @instances = []
      @texts = []
    end

    def add_instance(definition, transform)
      instances << [definition, transform]
    end

    def add_group(source)
      instances << [source, :copied_group]
    end

    def add_text(text, point)
      texts << [text, point]
    end
  end

  class Source
    attr_reader :definition, :assigned_transform

    def initialize(definition)
      @definition = definition
    end

    def transformation=(transform)
      @assigned_transform = transform
    end
  end
  Item = MarinePlywoodNesting::Sketchup::FlattenCollector::Item

  def test_moves_source_instances_without_generating_locked_text_group
    model = FakeModel.new(operations: [], active_entities: Entities.new)
    source = Source.new(:panel_definition)
    item = Item.new(id: 'P1', name: 'Side panel', source: source, width: 100, height: 50, thickness: 18, normal: [0, 0, 1], layout_min_x: -30, layout_min_y: -10)

    result = MarinePlywoodNesting::Sketchup::FlattenBuilder.new(model: model, clock: Time.utc(2026, 6, 28, 8, 9, 10)).build(
      items: [item],
      ignored_count: 2,
      spacing: 6.0
    )

    assert_equal [[:start, 'Build CNC flatten preview', true], [:commit]], model.operations
    assert_equal [], model.active_entities.groups
    assert_equal({ x: 30.0, y: 10.0, z: 0.0, normal: [0, 0, 1] }, source.assigned_transform)
    assert_equal({ group_name: nil, flattened_count: 1, ignored_count: 2 }, result)
  end

  def test_moves_source_instances_around_reserved_obstacles
    model = FakeModel.new(operations: [], active_entities: Entities.new)
    source = Source.new(:panel_definition)
    item = Item.new(id: 'P1', name: 'Side panel', source: source, width: 100, height: 50, thickness: 18, normal: [0, 0, 1], layout_min_x: 0, layout_min_y: 0)

    MarinePlywoodNesting::Sketchup::FlattenBuilder.new(model: model).build(
      items: [item],
      ignored_count: 1,
      spacing: 10.0,
      obstacles: [{ min_x: 20.0, min_y: -10.0, max_x: 80.0, max_y: 60.0 }]
    )

    assert_equal({ x: 90.0, y: 0.0, z: 0.0, normal: [0, 0, 1] }, source.assigned_transform)
  end

  def test_adds_slot_depth_label_beside_blind_pocket_after_moving_source
    model = FakeModel.new(operations: [], active_entities: Entities.new)
    source = Source.new(:panel_definition)
    item = Item.new(
      id: 'P1',
      name: 'Side panel',
      source: source,
      width: 100,
      height: 50,
      thickness: 18,
      normal: [0, 0, 1],
      layout_min_x: 0,
      layout_min_y: 0,
      pockets: [{ depth: 6.0, contour: [[20.0, 10.0], [40.0, 10.0], [40.0, 20.0], [20.0, 20.0]] }]
    )

    MarinePlywoodNesting::Sketchup::FlattenBuilder.new(model: model).build(
      items: [item],
      ignored_count: 0,
      spacing: 6.0
    )

    assert_equal 1, model.active_entities.texts.length
    assert_equal ['槽深 6mm', [44.0 / 25.4, 15.0 / 25.4, 20.0 / 25.4]], model.active_entities.texts.first
  end

  def test_places_slot_depth_label_above_flattened_source_bounds
    model = FakeModel.new(operations: [], active_entities: Entities.new)
    source = Source.new(:panel_definition)
    item = Item.new(
      id: 'P1',
      name: 'Offset panel',
      source: source,
      width: 100,
      height: 50,
      thickness: 18,
      normal: [0, 0, 1],
      layout_min_x: 0,
      layout_min_y: 0,
      pockets: [{ depth: 6.0, contour: [[20.0, 10.0], [40.0, 10.0], [40.0, 20.0], [20.0, 20.0]] }]
    )
    item.define_singleton_method(:layout_max_z) { 82.0 }

    MarinePlywoodNesting::Sketchup::FlattenBuilder.new(model: model).build(
      items: [item],
      ignored_count: 0,
      spacing: 6.0
    )

    assert_equal 84.0 / 25.4, model.active_entities.texts.first.last[2]
  end

  def test_raises_when_no_items_are_available
    model = FakeModel.new(operations: [], active_entities: Entities.new)

    error = assert_raises(MarinePlywoodNesting::Sketchup::FlattenBuilder::NoPanelsError) do
      MarinePlywoodNesting::Sketchup::FlattenBuilder.new(model: model).build(items: [], ignored_count: 1, spacing: 6.0)
    end

    assert_match(/没有识别到板件/, error.message)
    assert_equal [], model.operations
  end
end
