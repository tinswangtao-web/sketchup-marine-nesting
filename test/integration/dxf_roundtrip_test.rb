require 'tmpdir'
require_relative '../test_helper'
require_relative '../../marine_plywood_nesting/export/dxf_writer'
require_relative '../../marine_plywood_nesting/export/validator'
require_relative '../../marine_plywood_nesting/export/safe_writer'

class DxfRoundtripTest < Minitest::Test
  def test_safe_writer_atomically_replaces_target_after_validation
    Dir.mktmpdir do |dir|
      path = File.join(dir, 'out.dxf')
      File.write(path, 'old target')
      manifest = {
        layers: ['T18_CUT'],
        polylines: [{ layer: 'T18_CUT', points: [[0, 0], [10, 0], [10, 10], [0, 10]], closed: true }],
        circles: [],
        labels: []
      }

      MarinePlywoodNesting::Export::SafeWriter.new.write(path, manifest)

      assert_includes File.binread(path), 'AC1009'
      assert_empty Dir.children(dir).grep(/tmp/)
    end
  end

  def test_safe_writer_preserves_existing_target_on_validation_failure
    Dir.mktmpdir do |dir|
      path = File.join(dir, 'out.dxf')
      File.write(path, 'old target')
      writer = Object.new
      def writer.write(_manifest)
        Struct.new(:bytes, :warnings).new("0\nSECTION\n2\nENTITIES\n", [])
      end

      assert_raises(ArgumentError) do
        MarinePlywoodNesting::Export::SafeWriter.new(writer: writer).write(path, {})
      end

      assert_equal 'old target', File.read(path)
      assert_empty Dir.children(dir).grep(/tmp/)
    end
  end
end
