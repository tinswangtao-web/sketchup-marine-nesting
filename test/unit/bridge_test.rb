require 'json'
require_relative '../test_helper'
require_relative '../../marine_plywood_nesting/nesting/bridge'

class BridgeTest < Minitest::Test
  class FakeDialog
    attr_reader :callbacks, :events, :scripts, :file

    def initialize
      @callbacks = {}
      @events = []
      @scripts = []
    end

    def add_action_callback(name, &block)
      @events << [:callback, name]
      @callbacks[name] = block
    end

    def set_file(path)
      @events << [:set_file, path]
      @file = path
    end

    def show
      @events << [:show]
    end

    def execute_script(script)
      @scripts << script
    end

    def trigger(name, payload = nil)
      callbacks.fetch(name).call(self, payload)
    end
  end

  def test_registers_callbacks_and_loads_local_file_before_show
    dialog = FakeDialog.new
    bridge = MarinePlywoodNesting::Nesting::Bridge.new(dialog: dialog, ui_path: ui_path)

    bridge.show

    assert_equal 'dialog_ready', dialog.events.first.last
    assert_equal [:show], dialog.events.last
    assert_equal ui_path, dialog.file
    refute_match(%r{\Ahttps?://}, dialog.file)
  end

  def test_starts_after_ready_with_json_escaping_and_one_active_job
    dialog = FakeDialog.new
    bridge = MarinePlywoodNesting::Nesting::Bridge.new(dialog: dialog, ui_path: ui_path)
    bridge.show
    dialog.trigger('dialog_ready')

    bridge.start('job-1', { name: "</script><script>alert('x')</script>" })

    assert_match(/\AMarineNesting\.start\(/, dialog.scripts.last)
    refute_includes dialog.scripts.last, '</script><script>'
    assert_raises(RuntimeError) { bridge.start('job-2', {}) }
  end

  def test_forwards_progress_accepts_matching_result_and_rejects_stale_callbacks
    dialog = FakeDialog.new
    progress = []
    completed = []
    bridge = MarinePlywoodNesting::Nesting::Bridge.new(
      dialog: dialog,
      ui_path: ui_path,
      on_progress: ->(payload) { progress << payload },
      on_complete: ->(payload) { completed << payload }
    )
    bridge.show
    dialog.trigger('dialog_ready')
    bridge.start('job-1', {})

    dialog.trigger('nesting_progress', JSON.generate('jobId' => 'job-1', 'placed' => 1))
    dialog.trigger('nesting_complete', JSON.generate('jobId' => 'stale', 'placements' => []))
    dialog.trigger('nesting_complete', JSON.generate('jobId' => 'job-1', 'placements' => []))

    assert_equal 1, progress.length
    assert_equal 1, completed.length
    assert_nil bridge.active_job_id
  end

  def test_cancel_and_close_cleanup
    dialog = FakeDialog.new
    bridge = MarinePlywoodNesting::Nesting::Bridge.new(dialog: dialog, ui_path: ui_path)
    bridge.show
    dialog.trigger('dialog_ready')
    bridge.start('job-1', {})
    bridge.cancel

    assert_equal "MarineNesting.cancel(\"job-1\")", dialog.scripts.last
    dialog.trigger('dialog_closed')

    assert_nil bridge.active_job_id
  end

  def test_forwards_analysis_request_and_pushes_analysis_result
    dialog = FakeDialog.new
    requests = []
    bridge = MarinePlywoodNesting::Nesting::Bridge.new(
      dialog: dialog,
      ui_path: ui_path,
      on_analyze: ->(payload) { requests << payload }
    )
    bridge.show
    dialog.trigger('analyze_selection', JSON.generate('edgeMargin' => 2, 'partSpacing' => 6))

    bridge.analysis_result(status: 'ready', parts: [{ id: 'P1' }], issues: [])

    assert_equal({ 'edgeMargin' => 2, 'partSpacing' => 6 }, requests.first)
    assert_match(/\AMarineNesting\.analysisResult\(/, dialog.scripts.last)
  end

  def test_forwards_ui_workflow_requests_and_pushes_preview_export_results
    dialog = FakeDialog.new
    requests = []
    bridge = MarinePlywoodNesting::Nesting::Bridge.new(
      dialog: dialog,
      ui_path: ui_path,
      on_start_nesting: ->(payload) { requests << ['nest', payload] },
      on_build_preview: ->(payload) { requests << ['preview', payload] },
      on_export: ->(payload) { requests << ['export', payload] }
    )
    bridge.show

    dialog.trigger('start_nesting', JSON.generate('mode' => 'fast'))
    dialog.trigger('build_preview', JSON.generate('jobId' => 'nest-fast-1'))
    dialog.trigger('export_dxf', JSON.generate('path' => '/tmp/out.dxf'))
    bridge.preview_built(name: 'CNC 排版_1')
    bridge.export_result(written_files: 1, issues: [])

    assert_equal [
      ['nest', { 'mode' => 'fast' }],
      ['preview', { 'jobId' => 'nest-fast-1' }],
      ['export', { 'path' => '/tmp/out.dxf' }]
    ], requests
    assert_match(/\AMarineNesting\.previewBuilt\(/, dialog.scripts[-2])
    assert_match(/\AMarineNesting\.exportResult\(/, dialog.scripts[-1])
  end

  def test_dialog_builder_uses_ruby3_keyword_arguments
    source = File.read(File.expand_path('../../marine_plywood_nesting/ui/dialog.rb', __dir__))

    refute_includes source, 'Bridge.new({'
    assert_includes source, 'Bridge.new(dialog:'
  end

  private

  def ui_path
    File.expand_path('../../marine_plywood_nesting/ui/index.html', __dir__)
  end
end
