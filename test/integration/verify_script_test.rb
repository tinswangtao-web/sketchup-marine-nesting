require_relative '../test_helper'

class VerifyScriptTest < Minitest::Test
  def test_verify_enforces_generated_file_allowlist
    source = File.read(File.expand_path('../../scripts/verify.rb', __dir__))

    assert_includes source, 'verify_generated_file_allowlist'
    assert_includes source, 'marine_plywood_nesting/ui/nesting/vendor/'
    assert_includes source, 'dist/'
  end
end
