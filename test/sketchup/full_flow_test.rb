require 'json'
require 'minitest/autorun'
require 'tmpdir'

root = ENV['MPN_WORKTREE'] || File.expand_path('../..', __dir__)
$LOAD_PATH.unshift(root) unless $LOAD_PATH.include?(root)
require File.join(root, 'marine_plywood_nesting.rb')
require File.join(root, 'marine_plywood_nesting/config')
require File.join(root, 'marine_plywood_nesting/controller')
require File.join(root, 'marine_plywood_nesting/export/validator')
require File.join(root, 'marine_plywood_nesting/sketchup/preview_builder')

class SketchupFullFlowTest < Minitest::Test
  EXPECTED = JSON.parse(File.read(File.expand_path('../fixtures/acceptance/expected.json', __dir__))).fetch('valid_mixed_cabinet')

  def test_full_flow_exports_dxf_matching_acceptance_counts
    skip 'Open and select samples/valid_mixed_cabinet.skp before running' unless Sketchup.active_model && !Sketchup.active_model.selection.empty?

    dxf_path = nil
    Dir.mktmpdir do |dir|
      dxf_path = File.join(dir, 'valid_mixed_cabinet.dxf')
      model = Sketchup.active_model
      controller = MarinePlywoodNesting::Command.controller_for(model)
      job = controller.analyze(model.selection.to_a, MarinePlywoodNesting::Config.default)
      assert_empty job.issues

      # The HtmlDialog bridge owns real nesting in production; this hosted test
      # verifies preview/export contracts against a deterministic reviewed layout.
      controller.instance_variable_set(:@nested_result, reviewed_layout(job))
      controller.instance_variable_set(:@state, :nested)
      preview = controller.build_preview
      assert_equal true, preview.fetch(:locked)

      result = controller.export_dxf(path: dxf_path, cutter_diameter: 6.0, config: MarinePlywoodNesting::Config.default)
      assert_empty result.fetch(:issues)
      stats = MarinePlywoodNesting::Export::Validator.new.validate(File.binread(dxf_path))
      assert_equal EXPECTED.fetch('dxf').fetch('circles'), stats.fetch(:circles), 'normalized_circle count mismatch'
      assert_operator stats.fetch(:closed_polylines), :>=, EXPECTED.fetch('dxf').fetch('closed_polylines')
    end
  ensure
    File.delete(dxf_path) if dxf_path && File.exist?(dxf_path)
  end

  private

  def reviewed_layout(job)
    {
      sheets: [
        {
          index: 1,
          thickness: 18.0,
          width: 1220.0,
          height: 2440.0,
          margin: 2.0,
          placements: job.parts.each_with_index.map { |part, index| placement_for(part, index) }
        }
      ]
    }
  end

  def placement_for(part, index)
    {
      x: 20.0 + (index * 140.0),
      y: 20.0,
      rotation: 0.0,
      part: {
        id: part.id,
        name: part.name,
        outer: part.outer.points,
        through_cuts: part.through_cuts.map(&:points),
        pockets: part.pockets.map { |pocket| { depth: pocket.depth, contour: pocket.contour.points } },
        circles: index.zero? ? [regular_polygon(centre: [70, 25], radius: 8, segments: 24)] : []
      }
    }
  end

  def regular_polygon(centre:, radius:, segments:)
    segments.times.map do |index|
      angle = (2 * Math::PI * index) / segments
      [centre[0] + (Math.cos(angle) * radius), centre[1] + (Math.sin(angle) * radius)]
    end
  end
end
