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
    attr_reader :groups

    def initialize
      @groups = []
    end

    def add_group
      group = Group.new
      groups << group
      group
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

  Source = Struct.new(:definition)
  Item = MarinePlywoodNesting::Sketchup::FlattenCollector::Item

  def test_builds_locked_group_with_copied_instances_labels_and_stats
    model = FakeModel.new(operations: [], active_entities: Entities.new)
    source = Source.new(:panel_definition)
    item = Item.new(id: 'P1', name: 'Side panel', source: source, width: 100, height: 50, thickness: 18, normal: [0, 0, 1])

    result = MarinePlywoodNesting::Sketchup::FlattenBuilder.new(model: model, clock: Time.utc(2026, 6, 28, 8, 9, 10)).build(
      items: [item],
      ignored_count: 2,
      spacing: 6.0
    )

    group = model.active_entities.groups.first
    assert_equal 'CNC 展开_20260628_080910', group.name
    assert_equal true, group.locked
    assert_equal [[:start, 'Build CNC flatten preview', true], [:commit]], model.operations
    assert_equal 1, group.entities.instances.length
    assert_equal :panel_definition, group.entities.instances.first.first
    assert_equal ['P1 Side panel', [50.0 / 25.4, 25.0 / 25.4, 20.0 / 25.4]], group.entities.texts.first
    assert_equal({ group_name: 'CNC 展开_20260628_080910', flattened_count: 1, ignored_count: 2 }, result)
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
