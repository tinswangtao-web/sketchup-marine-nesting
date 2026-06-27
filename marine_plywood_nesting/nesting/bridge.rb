require 'json'

module MarinePlywoodNesting
  module Nesting
    class Bridge
      CALLBACKS = %w[
        dialog_ready
        analyze_selection
        nesting_progress
        nesting_complete
        nesting_failed
        dialog_closed
      ].freeze

      attr_reader :active_job_id

      def initialize(dialog:, ui_path:, on_analyze: nil, on_progress: nil, on_complete: nil, on_failed: nil)
        @dialog = dialog
        @ui_path = ui_path
        @on_analyze = on_analyze || ->(_payload) {}
        @on_progress = on_progress || ->(_payload) {}
        @on_complete = on_complete || ->(_payload) {}
        @on_failed = on_failed || ->(_payload) {}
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

      private

      attr_reader :dialog, :ui_path, :on_analyze, :on_progress, :on_complete, :on_failed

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
