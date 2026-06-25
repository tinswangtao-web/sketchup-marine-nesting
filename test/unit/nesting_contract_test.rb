require_relative '../test_helper'
require_relative '../../marine_plywood_nesting/nesting/contract'

class NestingContractTest < Minitest::Test
  def test_validates_request_schema_and_rejects_unknown_fields
    request = valid_request

    assert_equal 'job-1', MarinePlywoodNesting::Nesting::Contract.validate_request(request).fetch(:job_id)
    assert_raises(ArgumentError) { MarinePlywoodNesting::Nesting::Contract.validate_request(request.merge(schema_version: 99)) }
    assert_raises(ArgumentError) { MarinePlywoodNesting::Nesting::Contract.validate_request(request.merge(extra: true)) }
  end

  def test_rejects_duplicate_part_ids_and_non_finite_coordinates
    duplicate = valid_request
    duplicate[:parts][1] = duplicate[:parts][1].merge(id: 'P1')

    assert_raises(ArgumentError) { MarinePlywoodNesting::Nesting::Contract.validate_request(duplicate) }

    non_finite = valid_request
    non_finite[:parts][0][:outer][0][0] = Float::NAN

    assert_raises(ArgumentError) { MarinePlywoodNesting::Nesting::Contract.validate_request(non_finite) }
  end

  def test_validates_result_schema_and_required_placements
    request = MarinePlywoodNesting::Nesting::Contract.validate_request(valid_request)
    result = {
      schema_version: 1,
      job_id: 'job-1',
      placements: [
        { part_id: 'P1', sheet_index: 0, x: 2, y: 2, rotation: 0, mirrored: false },
        { part_id: 'P2', sheet_index: 0, x: 30, y: 2, rotation: 0, mirrored: false }
      ],
      sheets: [{ index: 0, used_area: 164 }]
    }

    assert_equal result, MarinePlywoodNesting::Nesting::Contract.validate_result(request, result)

    missing = result.merge(placements: result[:placements].take(1))
    assert_raises(ArgumentError) { MarinePlywoodNesting::Nesting::Contract.validate_result(request, missing) }
  end

  private

  def valid_request
    {
      schema_version: 1,
      job_id: 'job-1',
      mode: 'fast',
      seed: 42,
      cancellation_token: 'cancel-1',
      sheets: [{ thickness: 18, width: 100, height: 100, margin: 2 }],
      spacing: 6,
      parts: [
        { id: 'P1', thickness: 18, outer: [[0, 0], [10, 0], [10, 10], [0, 10]], holes: [], dogbone_envelope: 0 },
        { id: 'P2', thickness: 18, outer: [[0, 0], [8, 0], [8, 8], [0, 8]], holes: [], dogbone_envelope: 1 }
      ]
    }
  end
end
