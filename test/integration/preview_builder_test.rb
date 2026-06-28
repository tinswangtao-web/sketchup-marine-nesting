require_relative '../test_helper'
require_relative '../../marine_plywood_nesting/sketchup/preview_builder'
require_relative '../../marine_plywood_nesting/sketchup/operation'

class PreviewBuilderTest < Minitest::Test
  FakeModel = Struct.new(:operations, :groups, :source_snapshot, keyword_init: true) do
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

  class FakeEntities
    attr_reader :groups

    def initialize
      @groups = []
    end

    def add_group
      group = FakeSketchupGroup.new
      groups << group
      group
    end
  end

  class FakeSketchupGroup
    attr_accessor :name, :locked
    attr_reader :entities

    def initialize
      @entities = FakeGroupEntities.new
    end
  end

  class FakeGroupEntities
    attr_reader :faces, :lines, :texts

    def initialize
      @faces = []
      @lines = []
      @texts = []
    end

    def add_face(*points)
      @faces << points
    end

    def add_line(start_point, end_point)
      @lines << [start_point, end_point]
    end

    def add_text(text, point)
      @texts << [text, point]
    end
  end

  FakeSketchupModel = Struct.new(:operations, :active_entities, keyword_init: true) do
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

  def test_operation_commits_and_aborts
    model = FakeModel.new(operations: [], groups: [], source_snapshot: {})

    result = MarinePlywoodNesting::Sketchup::Operation.run(model, 'Preview') { :ok }
    assert_equal :ok, result
    assert_equal [[:start, 'Preview', true], [:commit]], model.operations

    assert_raises(RuntimeError) do
      MarinePlywoodNesting::Sketchup::Operation.run(model, 'Broken') { raise 'boom' }
    end
    assert_equal [:abort], model.operations.last
  end

  def test_builds_locked_versioned_preview_hierarchy_without_source_mutation
    model = FakeModel.new(operations: [], groups: [], source_snapshot: { ids: [1, 2], transforms: ['a'] })
    job = preview_job
    before = Marshal.load(Marshal.dump(model.source_snapshot))

    preview = MarinePlywoodNesting::Sketchup::PreviewBuilder.new(model: model, clock: Time.utc(2026, 6, 25, 8, 9, 10)).build(job)

    assert_equal before, model.source_snapshot
    assert_equal 'CNC 排版_20260625_080910', preview.fetch(:name)
    assert_equal true, preview.fetch(:locked)
    assert_equal 1220.0, preview.fetch(:origin_x)
    assert_equal [18.0], preview.fetch(:thicknesses)
    assert_equal 'T18_S1', preview.fetch(:sheets).first.fetch(:name)
    assert_equal ['sheet_border', 'part:P1', 'through:P1:1', 'pocket:P1:6.0', 'label:P1', 'stats'], preview.fetch(:sheets).first.fetch(:helpers)
    assert_equal false, preview.to_s.include?('dogbone')
  end

  def test_new_version_on_rerun
    model = FakeModel.new(operations: [], groups: [], source_snapshot: {})
    builder = MarinePlywoodNesting::Sketchup::PreviewBuilder.new(model: model, clock: Time.utc(2026, 6, 25, 8, 9, 10))

    first = builder.build(preview_job)
    second = builder.build(preview_job)

    assert_equal 'CNC 排版_20260625_080910', first.fetch(:name)
    assert_equal 'CNC 排版_20260625_080910_v2', second.fetch(:name)
  end

  def test_builds_preview_from_javascript_nesting_result_without_source_bounds
    model = FakeModel.new(operations: [], groups: [], source_snapshot: {})

    preview = MarinePlywoodNesting::Sketchup::PreviewBuilder.new(model: model, clock: Time.utc(2026, 6, 25, 8, 9, 10)).build(
      sheets: [
        {
          index: 0,
          thickness: 18.0,
          width: 1220.0,
          height: 2440.0,
          placements: [
            {
              part: {
                id: 'P1',
                outer: [[0, 0], [100, 0], [100, 50], [0, 50]],
                through_cuts: [],
                pockets: []
              },
              x: 2.0,
              y: 2.0,
              rotation: 0.0
            }
          ]
        }
      ]
    )

    assert_equal 0.0, preview.fetch(:origin_x)
    assert_equal 'T18_S0', preview.fetch(:sheets).first.fetch(:name)
    assert_includes preview.fetch(:sheets).first.fetch(:helpers), 'part:P1'
  end

  def test_creates_locked_sketchup_group_when_model_has_active_entities
    entities = FakeEntities.new
    model = FakeSketchupModel.new(operations: [], active_entities: entities)

    preview = MarinePlywoodNesting::Sketchup::PreviewBuilder.new(model: model, clock: Time.utc(2026, 6, 25, 8, 9, 10)).build(preview_job)

    assert_equal 'CNC 排版_20260625_080910', preview.fetch(:name)
    assert_equal 1, entities.groups.length
    assert_equal 'CNC 排版_20260625_080910', entities.groups.first.name
    assert_equal true, entities.groups.first.locked
    assert_equal 2, entities.groups.first.entities.faces.length
  end

  def test_draws_transformed_part_and_feature_geometry_in_sketchup_preview
    entities = FakeEntities.new
    model = FakeSketchupModel.new(operations: [], active_entities: entities)

    MarinePlywoodNesting::Sketchup::PreviewBuilder.new(model: model, clock: Time.utc(2026, 6, 25, 8, 9, 10)).build(preview_job)

    group_entities = entities.groups.first.entities
    assert_equal 2, group_entities.faces.length
    assert_equal [
      [1222.0 / 25.4, 2.0 / 25.4, 0.2 / 25.4],
      [1322.0 / 25.4, 2.0 / 25.4, 0.2 / 25.4],
      [1322.0 / 25.4, 52.0 / 25.4, 0.2 / 25.4],
      [1222.0 / 25.4, 52.0 / 25.4, 0.2 / 25.4]
    ], group_entities.faces.fetch(1)
    assert_equal 8, group_entities.lines.length
    assert_equal ['P1', [1272.0 / 25.4, 27.0 / 25.4, 0.4 / 25.4]], group_entities.texts.first
  end

  private

  def preview_job
    {
      source_bounds: { max_x: 0.0 },
      sheet_width: 1220.0,
      sheets: [
        {
          thickness: 18.0,
          index: 1,
          width: 1220.0,
          height: 2440.0,
          placements: [
            {
              part: {
                id: 'P1',
                name: '侧板',
                outer: [[0, 0], [100, 0], [100, 50], [0, 50]],
                through_cuts: [[[10, 10], [20, 10], [20, 20], [10, 20]]],
                pockets: [{ depth: 6.0, contour: [[30, 10], [45, 10], [45, 25], [30, 25]] }]
              },
              x: 2.0,
              y: 2.0,
              rotation: 0.0
            }
          ]
        }
      ]
    }
  end
end
