require_relative '../test_helper'

class LoaderTest < Minitest::Test
  def test_root_loader_only_registers_support_entrypoint
    source = File.read(File.expand_path('../../marine_plywood_nesting.rb', __dir__))
    assert_includes source, "SketchupExtension.new('海洋板 CNC 排版', 'marine_plywood_nesting/main')"
    refute_match(/require_relative .*controller/, source)
  end

  def test_version_is_semver
    require_relative '../../marine_plywood_nesting/version'
    assert_match(/\A\d+\.\d+\.\d+\z/, MarinePlywoodNesting::VERSION)
  end

  def test_main_loader_installs_command_once
    load File.expand_path('../../marine_plywood_nesting/main.rb', __dir__)
    load File.expand_path('../../marine_plywood_nesting/main.rb', __dir__)

    assert_equal 1, MarinePlywoodNesting::Command.install_count
  end
end
