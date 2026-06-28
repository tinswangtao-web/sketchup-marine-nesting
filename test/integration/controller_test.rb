require_relative '../test_helper'
require_relative '../../marine_plywood_nesting/controller'
require_relative '../../marine_plywood_nesting/command'

class ControllerTest < Minitest::Test
  FakeJob = Struct.new(:parts, :issues, keyword_init: true)
  FakeIssue = Struct.new(:severity, :code, keyword_init: true)

  class Analyzer
    attr_reader :calls
    attr_accessor :job

    def initialize(job)
      @job = job
      @calls = []
    end

    def call(selection, config)
      calls << [selection, config]
      job
    end
  end

  class Bridge
    attr_reader :started, :cancelled

    def initialize
      @started = []
      @cancelled = []
    end

    def start(job_id, request)
      @started << [job_id, request]
    end

    def cancel
      @cancelled << true
    end
  end

  class Previewer
    attr_reader :jobs

    def initialize(fail: false)
      @fail = fail
      @jobs = []
    end

    def build(job)
      raise 'preview failed' if @fail

      jobs << job
      :preview
    end
  end

  class Menu
    attr_reader :items

    def initialize
      @items = []
    end

    def add_item(label, &block)
      @items << [label, block]
    end
  end

  class Dialog
    attr_reader :options, :file, :shown, :callbacks, :scripts

    def initialize(options)
      @options = options
      @callbacks = {}
      @scripts = []
    end

    def add_action_callback(name, &block)
      callbacks[name] = block
    end

    def set_file(path)
      @file = path
    end

    def show
      @shown = true
    end

    def execute_script(script)
      scripts << script
    end
  end

  module FakeUI
    class << self
      attr_reader :menu_instance, :dialogs

      def reset
        @menu_instance = Menu.new
        @dialogs = []
        @last_message = nil
      end

      def menu(name)
        raise "unexpected menu #{name}" unless name == 'Extensions'

        @menu_instance
      end

      def create_dialog(options)
        dialog = Dialog.new(options)
        dialogs << dialog
        dialog
      end

      def messagebox(message)
        @last_message = message
      end

      def last_message
        @last_message
      end
    end
  end

  class FakeSketchupRuntime
    class << self
      attr_accessor :active_model
    end
  end

  Bounds = Struct.new(:width, :height, :depth, keyword_init: true)
  Face = Struct.new(:normal)
  Entity = Struct.new(:persistent_id, :name, :bounds, :entities, keyword_init: true) do
    attr_reader :assigned_transform

    def manifold?
      true
    end

    def transformation=(transform)
      @assigned_transform = transform
    end
  end

  class FlattenModel
    attr_reader :selection, :active_entities, :operations

    def initialize(selection)
      @selection = selection
      @active_entities = FlattenEntities.new
      @operations = []
    end

    def start_operation(name, disable_ui)
      operations << [:start, name, disable_ui]
    end

    def commit_operation
      operations << [:commit]
    end

    def abort_operation
      operations << [:abort]
    end
  end

  class FlattenEntities
    attr_reader :groups

    def initialize
      @groups = []
    end

    def add_group
      group = FlattenGroup.new
      groups << group
      group
    end
  end

  class FlattenGroup
    attr_accessor :name, :locked
    attr_reader :entities

    def initialize
      @entities = FlattenGroupEntities.new
    end
  end

  class FlattenGroupEntities
    attr_reader :texts

    def initialize
      @texts = []
    end

    def add_text(text, point)
      texts << [text, point]
    end
  end

  def test_empty_selection_blocks_analysis
    controller = controller_with(job: FakeJob.new(parts: [], issues: []))

    report = controller.analyze([], config)

    assert_equal :analysis_blocked, controller.state
    assert_equal :empty_selection, report.issues.first.code
  end

  def test_successful_analysis_and_config_change_state
    analyzer = Analyzer.new(FakeJob.new(parts: [part], issues: []))
    controller = controller_with(analyzer: analyzer)

    report = controller.analyze([:root], config)

    assert_equal :ready, controller.state
    assert_equal 1, report.parts.length

    controller.config_changed(config.with(sheet_width: 2000))
    assert_equal :idle, controller.state
    assert_nil controller.analysis_job
  end

  def test_analysis_accumulates_blocking_issues
    issues = [
      FakeIssue.new(severity: :blocking, code: :unmatched_thickness),
      FakeIssue.new(severity: :blocking, code: :double_sided_pocket)
    ]
    controller = controller_with(job: FakeJob.new(parts: [], issues: issues))

    report = controller.analyze([:root], config)

    assert_equal :analysis_blocked, controller.state
    assert_equal [:unmatched_thickness, :double_sided_pocket], report.issues.map(&:code)
  end

  def test_analysis_without_parts_reports_actionable_issue
    controller = controller_with(job: FakeJob.new(parts: [], issues: []))

    report = controller.analyze([:root], config)

    assert_equal :analysis_blocked, controller.state
    assert_equal [:no_parts_found], report.issues.map(&:code)
    assert_match(/没有识别到板件/, report.issues.first.message)
  end

  def test_nesting_request_uses_complete_javascript_contract
    bridge = Bridge.new
    controller = controller_with(bridge: bridge, job: FakeJob.new(parts: [part], issues: []))
    controller.analyze([:root], config.with(sheet_width: 900, sheet_height: 1200, edge_margin: 3, part_spacing: 7))

    job_id = controller.start_nesting(:fast)
    request = bridge.started.last.last

    assert_match(/\Anest-fast-\d+\z/, job_id)
    assert_equal 1, request.fetch(:schemaVersion)
    assert_equal 'fast', request.fetch(:mode)
    assert_equal 7.0, request.fetch(:spacing)
    assert_equal [{ thickness: 18.0, width: 900.0, height: 1200.0, margin: 3.0 }], request.fetch(:sheets)
    assert_equal [{ id: 'P1', name: nil, thickness: 18.0, outer: [[0.0, 0.0], [10.0, 0.0], [10.0, 10.0], [0.0, 10.0]], through_cuts: [], pockets: [] }],
                 request.fetch(:parts)
  end

  def test_nesting_complete_embeds_analysis_parts_into_sheet_placements
    bridge = Bridge.new
    previewer = Previewer.new
    controller = controller_with(bridge: bridge, previewer: previewer, job: FakeJob.new(parts: [part], issues: []))
    controller.analyze([:root], config)
    job_id = controller.start_nesting(:fast)

    controller.nesting_complete(job_id, js_nesting_result)
    controller.build_preview

    preview_job = previewer.jobs.last
    placement = preview_job.fetch(:sheets).first.fetch(:placements).first
    assert_equal 'P1', placement.fetch(:part).fetch(:id)
    assert_equal [[0.0, 0.0], [10.0, 0.0], [10.0, 10.0], [0.0, 10.0]], placement.fetch(:part).fetch(:outer)
    assert_equal 2.0, placement.fetch(:x)
    assert_equal 3.0, placement.fetch(:y)
  end

  def test_nesting_dispatch_cancel_stale_result_preview_and_export_guard
    bridge = Bridge.new
    previewer = Previewer.new
    controller = controller_with(bridge: bridge, previewer: previewer, job: FakeJob.new(parts: [part], issues: []))
    controller.analyze([:root], config)

    job_id = controller.start_nesting(:fast)
    assert_equal :nesting, controller.state
    assert_equal 'fast', bridge.started.first.last[:mode]
    refute controller.export_enabled?

    controller.nesting_complete('stale', placements: [])
    assert_equal :nesting, controller.state

    controller.cancel_nesting
    assert_equal [true], bridge.cancelled
    assert_equal :ready, controller.state

    job_id = controller.start_nesting(:fine)
    controller.nesting_complete(job_id, placements: [{ part_id: 'P1' }])
    assert_equal :nested, controller.state

    controller.build_preview
    assert_equal :previewed, controller.state
    assert controller.export_enabled?

    controller.start_nesting(:fast)
    assert_equal :nesting, controller.state
    assert_equal :preview, controller.last_valid_preview
  end

  def test_command_installs_once_and_reuses_controller_per_model
    model = Object.new
    command = MarinePlywoodNesting::Command
    command.reset_for_test
    command.install
    command.install

    assert_equal 1, command.install_count
    assert_same command.controller_for(model), command.controller_for(model)
  end

  def test_command_registers_only_flatten_menu_item
    model = Object.new
    command = MarinePlywoodNesting::Command
    command.reset_for_test
    FakeUI.reset
    FakeSketchupRuntime.active_model = model

    command.install(ui: FakeUI, sketchup: FakeSketchupRuntime)

    labels = FakeUI.menu_instance.items.map(&:first)
    assert_equal ['展开板件预览'], labels
    refute_includes labels, '海洋板 CNC 排版'
  end

  def test_command_flatten_empty_selection_shows_actionable_message
    model = Struct.new(:selection).new([])
    command = MarinePlywoodNesting::Command
    command.reset_for_test
    FakeUI.reset
    FakeSketchupRuntime.active_model = model

    command.install(ui: FakeUI, sketchup: FakeSketchupRuntime)
    FakeUI.menu_instance.items.assoc('展开板件预览').last.call

    assert_match(/请选择完整家具后重试/, FakeUI.last_message)
  end

  def test_command_flatten_moves_matching_selection_and_reports_stats
    selected = Entity.new(
      persistent_id: 202,
      name: '18mm preview board',
      bounds: Bounds.new(width: 100.0 / 25.4, height: 50.0 / 25.4, depth: 18.0 / 25.4),
      entities: [Face.new([0, 0, 1])]
    )
    model = FlattenModel.new([selected])
    command = MarinePlywoodNesting::Command
    command.reset_for_test
    FakeUI.reset
    FakeSketchupRuntime.active_model = model

    command.install(ui: FakeUI, sketchup: FakeSketchupRuntime)
    FakeUI.menu_instance.items.assoc('展开板件预览').last.call

    assert_match(/已展开 1 块板件，忽略 0 个非板件对象/, FakeUI.last_message)
    assert_equal({ x: 0.0, y: 0.0, z: 0.0, normal: [0, 0, 1] }, selected.assigned_transform)
    assert_equal [[:start, 'Build CNC flatten preview', true], [:commit]], model.operations
  end

  def test_command_analyzes_current_selection_from_dialog_callback
    selected = Entity.new(
      persistent_id: 101,
      name: 'Panel',
      bounds: Bounds.new(width: 100.0 / 25.4, height: 50.0 / 25.4, depth: 18.0 / 25.4),
      entities: [Face.new([0, 0, 1])]
    )
    model = Struct.new(:selection).new([selected])
    command = MarinePlywoodNesting::Command
    command.reset_for_test
    FakeUI.reset
    FakeSketchupRuntime.active_model = model

    command.install(ui: FakeUI, sketchup: FakeSketchupRuntime)
    command.open_dialog(model)
    dialog = FakeUI.dialogs.first
    dialog.callbacks.fetch('dialog_ready').call(dialog, nil)
    dialog.callbacks.fetch('analyze_selection').call(dialog, JSON.generate('edgeMargin' => 2, 'partSpacing' => 6))

    assert_match(/analysisResult/, dialog.scripts.last)
    assert_match(/ready/, dialog.scripts.last)
  end

  def test_command_uses_ruby3_keyword_arguments_for_config_payload
    source = File.read(File.expand_path('../../marine_plywood_nesting/command.rb', __dir__))

    refute_includes source, 'config.with(values)'
    assert_includes source, 'config.with(**values)'
  end

  private

  def controller_with(job: nil, analyzer: nil, bridge: Bridge.new, previewer: Previewer.new)
    MarinePlywoodNesting::Controller.new(
      analyzer: analyzer || Analyzer.new(job),
      bridge: bridge,
      previewer: previewer
    )
  end

  def config
    MarinePlywoodNesting::Config.default
  end

  def part
    MarinePlywoodNesting::Model::Part.new(id: 'P1', thickness: 18, outer: [[0, 0], [10, 0], [10, 10], [0, 10]])
  end

  def js_nesting_result
    {
      'schemaVersion' => 1,
      'jobId' => 'nest-fast-1',
      'placements' => [
        { 'partId' => 'P1', 'sheetIndex' => 0, 'x' => 2.0, 'y' => 3.0, 'rotation' => 90.0, 'mirrored' => false }
      ],
      'sheets' => [
        { 'index' => 0, 'thickness' => 18.0, 'width' => 1220.0, 'height' => 2440.0, 'margin' => 2.0, 'usedArea' => 100.0 }
      ]
    }
  end
end
