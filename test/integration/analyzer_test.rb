require 'json'
require_relative '../test_helper'
require_relative '../../marine_plywood_nesting/config'
require_relative '../../marine_plywood_nesting/sketchup/analyzer'

class AnalyzerTest < Minitest::Test
  FixtureLeaf = Struct.new(:id, :name, :instance_path, :world_transform, :node, keyword_init: true)
  FixtureCollector = Struct.new(:leaves) do
    def collect(_selection)
      leaves
    end
  end

  def test_analyzer_returns_job_for_valid_leaves
    leaves = [
      FixtureLeaf.new(id: 'P001', name: 'Panel', instance_path: '12/31', world_transform: identity, node: fixture('stepped_hole'))
    ]
    job = MarinePlywoodNesting::Sketchup::Analyzer.new(collector: FixtureCollector.new(leaves)).call([:root], MarinePlywoodNesting::Config.default)

    assert_equal 1, job.parts.length
    assert_equal 'P001', job.parts.first.id
    assert_equal [6.0, 9.0], job.parts.first.pockets.map(&:depth).sort
    assert_empty job.issues
  end

  def test_analyzer_accumulates_all_feature_errors
    leaves = [
      FixtureLeaf.new(id: 'P005', name: 'Double', instance_path: '1/5', world_transform: identity, node: fixture('double_sided_pocket')),
      FixtureLeaf.new(id: 'P006', name: 'Unsupported', instance_path: '1/6', world_transform: identity, node: fixture('unsupported_bottoms'))
    ]
    job = MarinePlywoodNesting::Sketchup::Analyzer.new(collector: FixtureCollector.new(leaves)).call([:root], MarinePlywoodNesting::Config.default)

    assert_empty job.parts
    assert_equal [:double_sided_pocket, :unsupported_sloped_bottom], job.issues.map(&:code)
    assert job.issues.all? { |issue| issue.severity == :blocking }
  end

  private

  def identity
    MarinePlywoodNesting::Sketchup::LeafCollector::IDENTITY
  end

  def fixture(name)
    JSON.parse(File.read(File.expand_path("../fixtures/features/#{name}.json", __dir__)))
  end
end
