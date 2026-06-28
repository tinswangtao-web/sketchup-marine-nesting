require 'json'

module MarinePlywoodNesting
  module Nesting
    class Bridge
      CALLBACKS = %w[
        dialog_ready
        analyze_selection
        start_nesting
        nesting_progress
        nesting_complete
        nesting_failed
        build_preview
        export_dxf
        dialog_closed
      ].freeze

      attr_reader :active_job_id

      def initialize(dialog:, ui_path:, on_analyze: nil, on_start_nesting: nil, on_progress: nil, on_complete: nil, on_failed: nil, on_build_preview: nil, on_export: nil)
        @dialog = dialog
        @ui_path = ui_path
        @on_analyze = on_analyze || ->(_payload) {}
        @on_start_nesting = on_start_nesting || ->(_payload) {}
        @on_progress = on_progress || ->(_payload) {}
        @on_complete = on_complete || ->(_payload) {}
        @on_failed = on_failed || ->(_payload) {}
        @on_build_preview = on_build_preview || ->(_payload) {}
        @on_export = on_export || ->(_payload) {}
        @ready = false
        @active_job_id = nil
      end

      def show
        register_callbacks
        dialog.set_file(ui_path)
        dialog.show
      end

      def ready?
        @ready
      end

      def start(job_id, request)
        raise 'Dialog is not ready' unless ready?
        raise 'A nesting job is already active' if active_job_id

        @active_job_id = job_id
        payload = request.merge(jobId: job_id)
        dialog.execute_script("MarineNesting.start(#{safe_json(payload)})")
      end

      def cancel
        return unless active_job_id

        dialog.execute_script("MarineNesting.cancel(#{JSON.generate(active_job_id)})")
      end

      def analysis_result(payload)
        dialog.execute_script("MarineNesting.analysisResult(#{safe_json(payload)})")
      end

      def preview_built(payload)
        dialog.execute_script("MarineNesting.previewBuilt(#{safe_json(payload)})")
      end

      def export_result(payload)
        dialog.execute_script("MarineNesting.exportResult(#{safe_json(payload)})")
      end

      private

      attr_reader :dialog, :ui_path, :on_analyze, :on_start_nesting, :on_progress, :on_complete, :on_failed, :on_build_preview, :on_export

      def register_callbacks
        CALLBACKS.each do |name|
          dialog.add_action_callback(name) { |_context, payload| handle_callback(name, payload) }
        end
      end

      def handle_callback(name, payload)
        case name
        when 'dialog_ready'
          @ready = true
        when 'analyze_selection'
          on_analyze.call(parse(payload))
        when 'start_nesting'
          on_start_nesting.call(parse(payload))
        when 'nesting_progress'
          parsed = parse(payload)
          on_progress.call(parsed) if current_job?(parsed)
        when 'nesting_complete'
          parsed = parse(payload)
          return unless current_job?(parsed)

          @active_job_id = nil
          on_complete.call(parsed)
        when 'nesting_failed'
          parsed = parse(payload)
          return unless current_job?(parsed)

          @active_job_id = nil
          on_failed.call(parsed)
        when 'build_preview'
          on_build_preview.call(parse(payload))
        when 'export_dxf'
          on_export.call(parse(payload))
        when 'dialog_closed'
          @active_job_id = nil
          @ready = false
        end
      end

      def current_job?(payload)
        payload.fetch('jobId', payload[:jobId]) == active_job_id
      end

      def parse(payload)
        return {} if payload.nil? || payload == ''
        return payload if payload.is_a?(Hash)

        JSON.parse(payload)
      end

      def safe_json(payload)
        JSON.generate(payload).gsub('</', '<\/')
      end
    end
  end
end
