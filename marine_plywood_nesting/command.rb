require_relative 'config'

module MarinePlywoodNesting
  module Command
    MENU_LABEL = '海洋板 CNC 排版'.freeze
    FLATTEN_MENU_LABEL = '展开板件预览'.freeze

    class << self
      attr_reader :install_count

      def install(ui: defined?(::UI) ? ::UI : nil, sketchup: defined?(::Sketchup) ? ::Sketchup : nil)
        return if @installed

        @installed = true
        @install_count = install_count.to_i + 1
        @controllers = {}
        @dialogs = {}
        @ui = ui
        @sketchup = sketchup
        register_menu if @ui && @sketchup
      end

      def controller_for(model)
        install unless @installed
        @controllers[model.object_id] ||= default_controller(model)
      end

      def open_dialog(model = active_model)
        install unless @installed
        dialog = dialog_for(model)
        dialog.show
        dialog
      end

      def reset_for_test
        @installed = false
        @install_count = 0
        @controllers = {}
        @dialogs = {}
        @ui = nil
        @sketchup = nil
      end

      private

      def active_model
        @sketchup.active_model
      end

      def register_menu
        extensions = @ui.menu('Extensions')
        extensions.add_item(FLATTEN_MENU_LABEL) { flatten_current_selection(active_model) }
      end

      def dialog_for(model)
        @dialogs[model.object_id] ||= begin
          return null_bridge unless html_dialog_available?

          require_relative 'ui/dialog'
          UI::Dialog.build(
            create_html_dialog,
            on_analyze: ->(payload) { analyze_current_selection(model, payload) },
            on_start_nesting: ->(payload) { start_nesting(model, payload) },
            on_complete: ->(payload) { controller_for(model).nesting_complete(payload.fetch('jobId'), normalize_nesting_result(payload)) },
            on_failed: ->(_payload) {},
            on_build_preview: ->(payload) { build_preview(model, payload) },
            on_export: ->(payload) { export_dxf(model, payload) }
          )
        end
      end

      def html_dialog_available?
        return true if @ui.respond_to?(:create_dialog)

        @ui && @ui.const_defined?(:HtmlDialog)
      end

      def create_html_dialog
        if @ui.respond_to?(:create_dialog)
          return @ui.create_dialog(dialog_options)
        end

        @ui::HtmlDialog.new(dialog_options)
      end

      def null_bridge
        bridge = Object.new
        def bridge.show; end
        def bridge.start(_job_id, _request); end
        def bridge.cancel; end
        def bridge.analysis_result(_payload); end
        def bridge.preview_built(_payload); end
        def bridge.export_result(_payload); end
        bridge
      end

      def dialog_options
        options = {
          dialog_title: MENU_LABEL,
          preferences_key: 'marine_plywood_nesting.dialog',
          scrollable: true,
          resizable: true,
          width: 720,
          height: 620
        }
        style = @ui.const_defined?(:HtmlDialog) && @ui::HtmlDialog.const_defined?(:STYLE_DIALOG) ? @ui::HtmlDialog::STYLE_DIALOG : nil
        options[:style] = style if style
        options
      end

      def default_controller(model)
        require_relative 'controller'
        require_relative 'sketchup/analyzer'
        require_relative 'sketchup/leaf_collector'
        require_relative 'sketchup/preview_builder'
        require_relative 'sketchup/solid_adapter'
        adapter = Sketchup::SolidAdapter.new(model_guid: model_guid(model))
        Controller.new(
          analyzer: Sketchup::Analyzer.new(collector: Sketchup::LeafCollector.new(adapter)),
          bridge: dialog_for(model),
          previewer: Sketchup::PreviewBuilder.new(model: model)
        )
      end

      def model_guid(model)
        return model.guid if model.respond_to?(:guid)

        model.object_id
      end

      def flatten_current_selection(model)
        selection = model.respond_to?(:selection) ? Array(model.selection) : []
        if selection.empty?
          show_message('请选择完整家具后重试。')
          return
        end

        require_relative 'sketchup/flatten_collector'
        require_relative 'sketchup/flatten_builder'
        require_relative 'sketchup/solid_adapter'
        config = Config.default
        adapter = Sketchup::SolidAdapter.new(model_guid: model_guid(model))
        collected = Sketchup::FlattenCollector.new(adapter, config: config).collect(selection)
        result = Sketchup::FlattenBuilder.new(model: model).build(
          items: collected.items,
          ignored_count: collected.ignored_count,
          spacing: config.part_spacing,
          obstacles: collected.obstacles
        )
        show_message("已展开 #{result.fetch(:flattened_count)} 块板件，忽略 #{result.fetch(:ignored_count)} 个非板件对象。")
      rescue Sketchup::FlattenBuilder::NoPanelsError
        show_message('没有识别到板件。')
      rescue StandardError => e
        warn("[marine_plywood_nesting] flatten failed: #{e.class}: #{e.message}")
        warn(e.backtrace.join("\n")) if e.backtrace
        show_message('展开板件失败，请打开 Ruby Console 查看详情。')
      end

      def show_message(message)
        @ui.messagebox(message) if @ui && @ui.respond_to?(:messagebox)
      end

      def analyze_current_selection(model, payload)
        config = config_from_payload(payload)
        job = controller_for(model).analyze(Array(model.selection), config)
        dialog_for(model).analysis_result(analysis_payload(job))
      rescue StandardError => e
        warn("[marine_plywood_nesting] analysis failed: #{e.class}: #{e.message}")
        warn(e.backtrace.join("\n")) if e.backtrace
        dialog_for(model).analysis_result(
          status: 'blocked',
          parts: [],
          issues: [
            {
              severity: 'blocking',
              code: 'analysis_failed',
              partId: nil,
              name: nil,
              instancePath: [],
              message: "Analysis failed: #{e.class}: #{e.message}",
              suggestion: 'Open SketchUp Ruby Console for details, fix model geometry, and retry.'
            }
          ]
        )
      end

      def start_nesting(model, payload)
        mode = payload.fetch('mode', payload[:mode] || 'fast')
        controller_for(model).start_nesting(mode.to_s)
      rescue StandardError => e
        warn("[marine_plywood_nesting] nesting start failed: #{e.class}: #{e.message}")
        dialog_for(model).export_result(
          written_files: 0,
          issues: [exception_issue('nesting_failed', "Nesting failed: #{e.class}: #{e.message}")],
          warnings: []
        )
      end

      def build_preview(model, _payload)
        preview = controller_for(model).build_preview
        dialog_for(model).preview_built(preview)
      rescue StandardError => e
        warn("[marine_plywood_nesting] preview failed: #{e.class}: #{e.message}")
        dialog_for(model).export_result(
          written_files: 0,
          issues: [exception_issue('preview_failed', "Preview failed: #{e.class}: #{e.message}")],
          warnings: []
        )
      end

      def export_dxf(model, payload)
        path = payload.fetch('path', payload[:path] || export_path)
        unless path
          dialog_for(model).export_result(written_files: 0, issues: [], warnings: [])
          return
        end

        result = controller_for(model).export_dxf(path: path, cutter_diameter: Config.default.cutter_diameter, config: Config.default)
        dialog_for(model).export_result(result)
      rescue StandardError => e
        warn("[marine_plywood_nesting] export callback failed: #{e.class}: #{e.message}")
        dialog_for(model).export_result(
          written_files: 0,
          issues: [exception_issue('export_failed', "Export failed: #{e.class}: #{e.message}")],
          warnings: []
        )
      end

      def config_from_payload(payload)
        config = Config.default
        values = {}
        values[:edge_margin] = payload.fetch('edgeMargin') if payload.key?('edgeMargin')
        values[:part_spacing] = payload.fetch('partSpacing') if payload.key?('partSpacing')
        values.empty? ? config : config.with(**values)
      end

      def analysis_payload(job)
        {
          status: job.issues.any? { |issue| issue.severity == :blocking } || job.parts.empty? ? 'blocked' : 'ready',
          parts: job.parts.map { |part| part_payload(part) },
          issues: job.issues.map { |issue| issue_payload(issue) }
        }
      end

      def part_payload(part)
        { id: part.id, name: part.name, thickness: part.thickness }
      end

      def issue_payload(issue)
        {
          severity: issue.severity,
          code: issue.code,
          partId: issue.part_id,
          name: issue.name,
          instancePath: issue.instance_path,
          message: issue.message,
          suggestion: issue.suggestion
        }
      end

      def normalize_nesting_result(payload)
        payload
      end

      def export_path
        return nil unless @ui && @ui.respond_to?(:savepanel)

        @ui.savepanel('导出 DXF', nil, 'marine_plywood_nesting.dxf')
      end

      def exception_issue(code, message)
        {
          severity: 'blocking',
          code: code,
          partId: nil,
          name: nil,
          instancePath: [],
          message: message,
          suggestion: 'Open SketchUp Ruby Console for details and retry.'
        }
      end
    end
  end
end
