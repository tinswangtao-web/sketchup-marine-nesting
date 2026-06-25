require_relative 'config'
require_relative 'errors'
require_relative 'model/job'

module MarinePlywoodNesting
  class Controller
    STATES = [:idle, :analyzing, :analysis_blocked, :ready, :nesting, :nested, :previewed, :exporting].freeze

    attr_reader :state, :analysis_job, :last_valid_preview

    def initialize(analyzer:, bridge:, previewer:)
      @analyzer = analyzer
      @bridge = bridge
      @previewer = previewer
      @state = :idle
      @analysis_job = nil
      @nested_result = nil
      @active_nesting_job_id = nil
      @last_valid_preview = nil
      @export_valid = false
    end

    def analyze(selection, config)
      transition!(:analyzing, from: [:idle, :analysis_blocked, :ready, :nested, :previewed])
      if Array(selection).empty?
        @analysis_job = Model::Job.new(id: 'analysis-empty', parts: [], issues: [
          Issue.new(
            severity: :blocking,
            code: :empty_selection,
            part_id: nil,
            name: nil,
            instance_path: [],
            message: '选择为空',
            suggestion: '请选择完整家具后重试。'
          )
        ])
        @state = :analysis_blocked
        return analysis_job
      end

      @analysis_job = analyzer.call(selection, config)
      @nested_result = nil
      @export_valid = false
      @state = blocking_issues?(analysis_job) || analysis_job.parts.empty? ? :analysis_blocked : :ready
      analysis_job
    end

    def config_changed(_config)
      @analysis_job = nil
      @nested_result = nil
      @active_nesting_job_id = nil
      @export_valid = false
      @state = :idle
    end

    def cutter_changed
      @export_valid = false
    end

    def start_nesting(mode)
      transition!(:nesting, from: [:ready, :nested, :previewed])
      @export_valid = false
      @active_nesting_job_id = "nest-#{mode}-#{sequence}"
      bridge.start(@active_nesting_job_id, nesting_request(mode))
      @active_nesting_job_id
    end

    def cancel_nesting
      return unless state == :nesting

      bridge.cancel
      @active_nesting_job_id = nil
      @state = analysis_job ? :ready : :idle
    end

    def nesting_complete(job_id, result)
      return unless state == :nesting && job_id == @active_nesting_job_id

      @nested_result = result
      @active_nesting_job_id = nil
      @state = :nested
      @export_valid = false
    end

    def build_preview
      transition!(:previewed, from: [:nested])
      @last_valid_preview = previewer.build(@nested_result)
      @export_valid = true
      last_valid_preview
    rescue StandardError
      @state = :nested
      @export_valid = false
      raise
    end

    def export_enabled?
      state == :previewed && @export_valid
    end

    private

    attr_reader :analyzer, :bridge, :previewer

    def transition!(target, from:)
      raise "Invalid transition #{state} -> #{target}" unless from.include?(state)

      @state = target
    end

    def blocking_issues?(job)
      job.issues.any? { |issue| issue.severity == :blocking }
    end

    def nesting_request(mode)
      {
        mode: mode,
        parts: analysis_job.parts.map { |part| { id: part.id, thickness: part.thickness, outer: part.outer.points } }
      }
    end

    def sequence
      @sequence = @sequence.to_i + 1
    end
  end
end
