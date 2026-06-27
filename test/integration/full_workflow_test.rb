require 'tmpdir'
require_relative '../test_helper'
require_relative '../../marine_plywood_nesting/controller'
require_relative '../../marine_plywood_nesting/export/validator'

class FullWorkflowTest < Minitest::Test
  FakeJob = Struct.new(:parts, :issues, keyword_init: true)

  class Analyzer
    def initialize(job)
      @job = job
    end

    def call(_selection, _config)
      @job
    end
  end

  class Bridge
    attr_reader :started

    def initialize
      @started = []
    end

    def start(job_id, request)
      @started << [job_id, request]
    end

    def cancel; end
  end

  class Previewer
    def build(job)
      job
    end
  end

  def test_reviewed_layout_exports_after_revalidation_and_remains_previewed
    controller = controller_with(parts: [part])
    controller.analyze([:selection], config)
    job_id = controller.start_nesting(:fast)
    controller.nesting_complete(job_id, nested_result)
    controller.build_preview

    Dir.mktmpdir do |dir|
      path = File.join(dir, 'out.dxf')
      result = controller.export_dxf(path: path, cutter_diameter: 6.0, config: config)

      assert_equal :previewed, controller.state
      assert controller.export_enabled?
      assert_equal 1, result.fetch(:written_files)
      assert_empty result.fetch(:issues)
      assert File.exist?(path)
      stats = MarinePlywoodNesting::Export::Validator.new.validate(File.binread(path))
      assert_equal 1, stats.fetch(:closed_polylines)
      assert_equal 1, stats.fetch(:circles)
    end
  end

  def test_export_revalidation_blocks_write_and_preserves_last_preview
    controller = controller_with(parts: [part])
    controller.analyze([:selection], config)
    job_id = controller.start_nesting(:fast)
    controller.nesting_complete(job_id, nested_result_with_spacing_failure)
    preview = controller.build_preview

    Dir.mktmpdir do |dir|
      path = File.join(dir, 'blocked.dxf')
      result = controller.export_dxf(path: path, cutter_diameter: 6.0, config: config)

      assert_equal :previewed, controller.state
      assert_same preview, controller.last_valid_preview
      refute File.exist?(path)
      assert_includes result.fetch(:issues).map { |issue| issue.fetch(:code) }, 'part_spacing'
    end
  end

  private

  def controller_with(parts:)
    MarinePlywoodNesting::Controller.new(
      analyzer: Analyzer.new(FakeJob.new(parts: parts, issues: [])),
      bridge: Bridge.new,
      previewer: Previewer.new
    )
  end

  def config
    MarinePlywoodNesting::Config.default
  end

  def part
    MarinePlywoodNesting::Model::Part.new(
      id: 'P1',
      name: 'Side panel',
      thickness: 18,
      outer: [[0, 0], [100, 0], [100, 50], [0, 50]]
    )
  end

  def nested_result
    {
      sheets: [
        {
          index: 1,
          thickness: 18.0,
          width: 1220.0,
          height: 2440.0,
          margin: 2.0,
          placements: [
            {
              x: 10.0,
              y: 10.0,
              rotation: 0.0,
              part: {
                id: 'P1',
                name: 'Side panel',
                outer: [[0, 0], [100, 0], [100, 50], [0, 50]],
                through_cuts: [[[20, 10], [40, 10], [40, 30], [20, 30]]],
                pockets: [],
                circles: [regular_polygon(centre: [70, 25], radius: 8, segments: 24)]
              }
            }
          ]
        }
      ]
    }
  end

  def nested_result_with_spacing_failure
    first = nested_result.fetch(:sheets).first
    {
      sheets: [
        first.merge(
          placements: [
            first.fetch(:placements).first,
            first.fetch(:placements).first.merge(
              x: 12.0,
              part: first.fetch(:placements).first.fetch(:part).merge(id: 'P2', name: 'Adjacent panel')
            )
          ]
        )
      ]
    }
  end

  def regular_polygon(centre:, radius:, segments:)
    segments.times.map do |index|
      angle = (2 * Math::PI * index) / segments
      [centre[0] + (Math.cos(angle) * radius), centre[1] + (Math.sin(angle) * radius)]
    end
  end
end
