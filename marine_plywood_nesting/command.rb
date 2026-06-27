require_relative 'config'

module MarinePlywoodNesting
  module Command
    MENU_LABEL = '海洋板 CNC 排版'.freeze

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
        @ui.menu('Extensions').add_item(MENU_LABEL) { open_dialog(active_model) }
      end

      def dialog_for(model)
        @dialogs[model.object_id] ||= begin
          return null_bridge unless html_dialog_available?

          require_relative 'ui/dialog'
          UI::Dialog.build(
            create_html_dialog,
            on_analyze: ->(payload) { analyze_current_selection(model, payload) },
            on_complete: ->(payload) { controller_for(model).nesting_complete(payload.fetch('jobId'), normalize_nesting_result(payload)) },
            on_failed: ->(_payload) {}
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
    end
  end
end
