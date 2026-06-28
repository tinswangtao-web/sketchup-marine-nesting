require_relative '../test_helper'

class LoaderTest < Minitest::Test
  def test_root_loader_only_registers_support_entrypoint
    source = File.read(File.expand_path('../../marine_plywood_nesting.rb', __dir__))
    assert_includes source, "SketchupExtension.new('展开板件预览', 'marine_plywood_nesting/main')"
    assert_includes source, "EXTENSION.description = '识别并展开板件，生成 SketchUp 预览。'"
    refute_match(/require_relative .*controller/, source)
  end

  def test_version_is_0_2_0
    require_relative '../../marine_plywood_nesting/version'
    assert_equal '0.2.0', MarinePlywoodNesting::VERSION
    assert_match(/\A\d+\.\d+\.\d+\z/, MarinePlywoodNesting::VERSION)
  end

  def test_main_loader_installs_command_once
    load File.expand_path('../../marine_plywood_nesting/main.rb', __dir__)
    load File.expand_path('../../marine_plywood_nesting/main.rb', __dir__)

    assert_equal 1, MarinePlywoodNesting::Command.install_count
  end
end
