require 'json'
require_relative '../test_helper'
require_relative '../../marine_plywood_nesting/export/dxf_writer'
require_relative '../../marine_plywood_nesting/export/validator'

class DxfWriterTest < Minitest::Test
  def test_writes_r12_header_layers_polylines_circles_and_gbk_text
    result = MarinePlywoodNesting::Export::DxfWriter.new.write(sample_manifest)
    dxf = result.bytes

    assert_includes dxf, "$ACADVER\n  1\nAC1009"
    assert_includes dxf, "$DWGCODEPAGE\n  3\nANSI_936"
    assert_includes dxf, "T18_SHEET"
    assert_includes dxf, "T18_CUT"
    assert_includes dxf, "T18_POCKET_D6"
    assert_includes dxf, "POLYLINE"
    assert_includes dxf, "\n70\n1\n"
    assert_includes dxf, "CIRCLE"
    assert_includes dxf, "\n42\n"
    assert_equal Encoding::ASCII_8BIT, dxf.encoding
    assert_empty result.warnings

    validation = MarinePlywoodNesting::Export::Validator.new.validate(dxf, expected: expected)
    assert_equal expected.fetch('circles'), validation.fetch(:circles)
  end

  def test_falls_back_to_stable_id_when_name_is_not_gbk_encodable
    manifest = sample_manifest
    manifest[:labels] << { layer: 'T18_ANNOTATION', x: 0, y: 20, text: "P2-\u{1F600}" }

    result = MarinePlywoodNesting::Export::DxfWriter.new.write(manifest)

    assert_equal ['gbk_fallback'], result.warnings.map(&:code)
    assert_includes result.bytes, 'P2'
  end

  def test_validator_rejects_malformed_or_truncated_dxf
    assert_raises(ArgumentError) do
      MarinePlywoodNesting::Export::Validator.new.validate("0\nSECTION\n2\nENTITIES\n")
    end
  end

  private

  def expected
    JSON.parse(File.read(File.expand_path('../fixtures/dxf/expected_entities.json', __dir__)))
  end

  def sample_manifest
    {
      layers: %w[T18_SHEET T18_CUT T18_POCKET_D6 T18_ANNOTATION],
      polylines: [
        { layer: 'T18_SHEET', points: [[0, 0], [1220, 0], [1220, 2440], [0, 2440]], closed: true },
        { layer: 'T18_CUT', points: [[10, 10, 0.0], [100, 10, 0.25], [100, 50, 0.0], [10, 50, 0.25]], closed: true },
        { layer: 'T18_POCKET_D6', points: [[20, 20], [40, 20], [40, 40], [20, 40]], closed: true }
      ],
      circles: [
        { layer: 'T18_CUT', centre: [60, 60], radius: 8 }
      ],
      labels: [
        { layer: 'T18_ANNOTATION', x: 10, y: 10, text: 'P1-侧板' }
      ]
    }
  end
end
