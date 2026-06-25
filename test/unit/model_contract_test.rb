require_relative '../test_helper'
require_relative '../../marine_plywood_nesting/errors'
require_relative '../../marine_plywood_nesting/model/part'
require_relative '../../marine_plywood_nesting/model/job'

class ModelContractTest < Minitest::Test
  def test_issue_serializes_user_actionable_payload
    issue = MarinePlywoodNesting::Issue.new(
      severity: :blocking,
      code: :empty_selection,
      part_id: nil,
      name: nil,
      instance_path: [],
      message: '未选择任何对象',
      suggestion: '请选择完整家具后重试'
    )

    assert_equal :blocking, issue.severity
    assert_equal :empty_selection, issue.code
    assert issue.instance_path.frozen?
  end

  def test_part_freezes_nested_payloads
    part = MarinePlywoodNesting::Model::Part.new(
      id: 'P001',
      name: '侧板',
      thickness: 18,
      outer: [[0, 0], [100, 0], [100, 50], [0, 50], [0, 0]],
      through_cuts: [
        [[10, 10], [20, 10], [20, 20], [10, 20], [10, 10]]
      ],
      pockets: [
        { depth: 6, contour: [[30, 10], [40, 10], [40, 20], [30, 20], [30, 10]] }
      ],
      source: { persistent_id: 42, instance_path: [1, 2, 3] }
    )

    assert part.frozen?
    assert part.outer.frozen?
    assert part.outer.points.frozen?
    assert part.through_cuts.first.points.frozen?
    assert part.pockets.first.frozen?
    assert_equal [[0.0, 0.0], [100.0, 0.0], [100.0, 50.0], [0.0, 50.0]], part.outer.points
  end

  def test_part_rejects_invalid_contracts
    assert_raises(ArgumentError) do
      MarinePlywoodNesting::Model::Part.new(id: '', thickness: 18, outer: rectangle)
    end
    assert_raises(ArgumentError) do
      MarinePlywoodNesting::Model::Part.new(id: 'P001', thickness: 0, outer: rectangle)
    end
    assert_raises(ArgumentError) do
      MarinePlywoodNesting::Model::Part.new(id: 'P001', thickness: 18, outer: [[0, 0], [10, 0], [10, 0], [0, 0]])
    end
    assert_raises(ArgumentError) do
      MarinePlywoodNesting::Model::Part.new(
        id: 'P001',
        thickness: 18,
        outer: rectangle,
        pockets: [{ depth: 18, contour: rectangle }]
      )
    end
  end

  def test_job_freezes_parts_sheets_and_issues
    part = MarinePlywoodNesting::Model::Part.new(id: 'P001', thickness: 18, outer: rectangle)
    placement = MarinePlywoodNesting::Model::Placement.new(part_id: 'P001', x: 2, y: 3, rotation: 90)
    sheet = MarinePlywoodNesting::Model::Sheet.new(thickness: 18, index: 1, placements: [placement])
    issue = MarinePlywoodNesting::Issue.new(
      severity: :warning,
      code: :name_gbk_fallback,
      part_id: 'P001',
      name: '侧板',
      instance_path: [],
      message: '名称无法完整转换为 GBK',
      suggestion: 'DXF 将使用稳定编号'
    )

    job = MarinePlywoodNesting::Model::Job.new(id: 'J001', parts: [part], sheets: [sheet], issues: [issue])

    assert job.frozen?
    assert job.parts.frozen?
    assert job.sheets.first.placements.frozen?
    assert job.issues.first.frozen?
  end

  private

  def rectangle
    [[0, 0], [100, 0], [100, 50], [0, 50], [0, 0]]
  end
end
