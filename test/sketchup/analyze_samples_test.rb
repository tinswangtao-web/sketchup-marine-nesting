require 'json'
require 'minitest/autorun'

root = ENV['MPN_WORKTREE'] || File.expand_path('../..', __dir__)
$LOAD_PATH.unshift(root) unless $LOAD_PATH.include?(root)
require File.join(root, 'marine_plywood_nesting.rb')
require File.join(root, 'marine_plywood_nesting/config')
require File.join(root, 'marine_plywood_nesting/sketchup/analyzer')
require File.join(root, 'marine_plywood_nesting/sketchup/leaf_collector')
require File.join(root, 'marine_plywood_nesting/sketchup/solid_adapter')

class SketchupAnalyzeSamplesTest < Minitest::Test
  EXPECTED = JSON.parse(File.read(File.expand_path('../fixtures/acceptance/expected.json', __dir__)))

  def test_valid_mixed_cabinet_analysis_matches_expected_counts
    skip 'Open a copy of samples/valid_mixed_cabinet.skp before running' unless Sketchup.active_model && !Sketchup.active_model.selection.empty?

    before = source_signature(Sketchup.active_model.selection.to_a)
    job = analyze_selection
    expected = EXPECTED.fetch('valid_mixed_cabinet')

    assert_empty job.issues
    assert_equal expected.fetch('part_count'), job.parts.length
    assert_equal expected.fetch('thickness_groups'), thickness_groups(job)
    assert_equal before, source_signature(Sketchup.active_model.selection.to_a), 'persistent_id paths and transforms changed during analysis'
  end

  def test_invalid_sample_reports_expected_blocking_code
    skip 'Open an invalid sample copy before running' unless Sketchup.active_model && !Sketchup.active_model.selection.empty?

    job = analyze_selection
    codes = job.issues.map { |issue| issue.code.to_s }
    assert(codes.include?('double_sided_pocket') || codes.include?('unsupported_sloped_bottom'), "unexpected issue codes: #{codes.inspect}")
  end

  private

  def analyze_selection
    model = Sketchup.active_model
    adapter = MarinePlywoodNesting::Sketchup::SolidAdapter.new(model_guid: model.respond_to?(:guid) ? model.guid : model.object_id)
    collector = MarinePlywoodNesting::Sketchup::LeafCollector.new(adapter)
    MarinePlywoodNesting::Sketchup::Analyzer.new(collector: collector).call(model.selection.to_a, MarinePlywoodNesting::Config.default)
  end

  def thickness_groups(job)
    job.parts.group_by { |part| part.thickness.to_i.to_s }.transform_values(&:length)
  end

  def source_signature(selection)
    selection.map do |entity|
      {
        persistent_id: entity.respond_to?(:persistent_id) ? entity.persistent_id : entity.object_id,
        transform: entity.respond_to?(:transformation) ? entity.transformation.to_a.map { |value| value.round(8) } : []
      }
    end
  end
end
