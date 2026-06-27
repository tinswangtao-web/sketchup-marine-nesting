require 'json'
require_relative '../test_helper'

class AcceptanceAssetsTest < Minitest::Test
  def test_acceptance_matrix_documents_valid_and_invalid_samples
    readme = File.read(File.expand_path('../../samples/README.md', __dir__))
    expected = JSON.parse(File.read(File.expand_path('../fixtures/acceptance/expected.json', __dir__)))

    assert_includes readme, 'valid_mixed_cabinet'
    assert_includes readme, 'invalid_double_sided_pocket'
    assert_includes readme, 'invalid_sloped_bottom'
    assert_equal 6, expected.fetch('valid_mixed_cabinet').fetch('part_count')
    assert_includes expected.fetch('invalid_double_sided_pocket').fetch('blocking_issue_codes'), 'double_sided_pocket'
  end

  def test_sketchup_hosted_acceptance_tests_are_present
    analyze = File.read(File.expand_path('../sketchup/analyze_samples_test.rb', __dir__))
    full_flow = File.read(File.expand_path('../sketchup/full_flow_test.rb', __dir__))

    assert_includes analyze, 'expected.json'
    assert_includes analyze, 'persistent_id'
    assert_includes full_flow, 'Export::Validator'
    assert_includes full_flow, 'normalized_circle'
  end
end
