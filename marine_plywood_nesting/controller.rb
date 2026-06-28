require_relative 'config'
require_relative 'errors'
require_relative 'model/job'
require_relative 'export/export_model'
require_relative 'export/safe_writer'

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
      @analysis_config = nil
    end

    def analyze(selection, config)
      transition!(:analyzing, from: [:idle, :analysis_blocked, :ready, :nested, :previewed])
      @analysis_config = config
      @part_by_id = nil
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
      @analysis_job = with_no_parts_issue(analysis_job) if analysis_job.parts.empty? && analysis_job.issues.empty?
      @nested_result = nil
      @export_valid = false
      @state = blocking_issues?(analysis_job) || analysis_job.parts.empty? ? :analysis_blocked : :ready
      analysis_job
    end

    def config_changed(_config)
      @analysis_job = nil
      @analysis_config = nil
      @part_by_id = nil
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

      @nested_result = normalize_nesting_result(result)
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

    def export_dxf(path:, cutter_diameter:, config:)
      transition!(:exporting, from: [:previewed])
      export_model = Export::ExportModel.build(
        export_job(config),
        cutter_diameter: cutter_diameter,
        tolerance_mm: config.modelling_tolerance,
        spacing_mm: config.part_spacing
      )
      issue_hashes = export_model.issues.map { |issue| export_issue_hash(issue) }
      if issue_hashes.any?
        @state = :previewed
        return { written_files: 0, issues: issue_hashes, warnings: [] }
      end

      result = Export::SafeWriter.new.write(path, manifest_for(export_model))
      @state = :previewed
      @export_valid = true
      { written_files: 1, issues: [], warnings: result.warnings.map { |warning| warning_hash(warning) } }
    rescue StandardError => e
      @state = :previewed
      @export_valid = true
      { written_files: 0, issues: [exception_issue_hash(e)], warnings: [] }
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
        schemaVersion: 1,
        mode: mode.to_s,
        seed: 1,
        spacing: analysis_config.part_spacing,
        sheets: nesting_sheets,
        parts: analysis_job.parts.map { |part| part_request(part) }
      }
    end

    def sequence
      @sequence = @sequence.to_i + 1
    end

    def analysis_config
      @analysis_config || Config.default
    end

    def with_no_parts_issue(job)
      Model::Job.new(
        id: job.respond_to?(:id) ? job.id : 'analysis-no-parts',
        parts: [],
        sheets: job.respond_to?(:sheets) ? job.sheets : [],
        issues: [
          Issue.new(
            severity: :blocking,
            code: :no_parts_found,
            part_id: nil,
            name: nil,
            instance_path: [],
            message: '没有识别到板件',
            suggestion: '请选择直接包含实体面的板件组件，或先进入组件内部选择叶级板件后重试。'
          )
        ]
      )
    end

    def nesting_sheets
      analysis_job.parts.map(&:thickness).uniq.sort.map do |thickness|
        {
          thickness: thickness,
          width: analysis_config.sheet_width,
          height: analysis_config.sheet_height,
          margin: analysis_config.edge_margin
        }
      end
    end

    def part_request(part)
      {
        id: part.id,
        name: part.name,
        thickness: part.thickness,
        outer: part.outer.points,
        through_cuts: part.through_cuts.map(&:points),
        pockets: part.pockets.map { |pocket| { depth: pocket.depth, contour: pocket.contour.points } }
      }
    end

    def normalize_nesting_result(result)
      hash = indifferent_hash(result)
      return result unless hash.key?(:sheets)
      return result unless hash.key?(:placements)

      sheets = Array(hash.fetch(:sheets)).each_with_index.map do |sheet, index|
        sheet_hash = indifferent_hash(sheet)
        sheet_index = sheet_hash.fetch(:index, index)
        {
          index: sheet_index,
          thickness: Float(sheet_hash.fetch(:thickness)),
          width: Float(sheet_hash.fetch(:width, analysis_config.sheet_width)),
          height: Float(sheet_hash.fetch(:height, analysis_config.sheet_height)),
          margin: Float(sheet_hash.fetch(:margin, analysis_config.edge_margin)),
          usedArea: sheet_hash[:usedArea],
          placements: placements_for(hash.fetch(:placements, []), sheet_index)
        }
      end
      { sheets: sheets }
    end

    def placements_for(placements, sheet_index)
      Array(placements).each_with_object([]) do |placement, result|
        placement_hash = indifferent_hash(placement)
        next unless Integer(placement_hash.fetch(:sheetIndex)) == Integer(sheet_index)

        part = part_by_id.fetch(placement_hash.fetch(:partId))
        result << {
          partId: part.id,
          x: Float(placement_hash.fetch(:x)),
          y: Float(placement_hash.fetch(:y)),
          rotation: Float(placement_hash.fetch(:rotation, 0.0)),
          mirrored: placement_hash.fetch(:mirrored, false),
          part: part_request(part)
        }
      end
    end

    def part_by_id
      @part_by_id ||= analysis_job.parts.each_with_object({}) { |part, index| index[part.id] = part }
    end

    def indifferent_hash(hash)
      hash.each_with_object({}) do |(key, value), result|
        result[key.to_sym] = value
        result[key] = value
      end
    end

    def export_job(config)
      {
        sheets: Array(@nested_result.fetch(:sheets)).map do |sheet|
          {
            index: sheet.fetch(:index),
            width: sheet.fetch(:width, config.sheet_width),
            height: sheet.fetch(:height, config.sheet_height),
            margin: sheet.fetch(:margin, config.edge_margin),
            parts: Array(sheet.fetch(:placements)).map { |placement| export_part(placement) }
          }
        end
      }
    end

    def export_part(placement)
      part = placement.fetch(:part)
      {
        id: part.fetch(:id),
        outer: transform_points(part.fetch(:outer), placement),
        inner: Array(part.fetch(:through_cuts, [])).map { |loop| transform_points(loop, placement) },
        circles: Array(part.fetch(:circles, [])).map { |loop| transform_points(loop, placement) }
      }
    end

    def transform_points(points, placement)
      angle = Float(placement.fetch(:rotation, 0.0)) * Math::PI / 180.0
      cos = Math.cos(angle)
      sin = Math.sin(angle)
      x = Float(placement.fetch(:x, 0.0))
      y = Float(placement.fetch(:y, 0.0))
      points.map do |point|
        px = Float(point[0])
        py = Float(point[1])
        [(px * cos) - (py * sin) + x, (px * sin) + (py * cos) + y]
      end
    end

    def manifest_for(export_model)
      layers = []
      polylines = []
      circles = []
      labels = []
      export_model.sheets.each do |sheet|
        sheet.parts.each do |part|
          layer = 'T18_CUT'
          layers << layer
          polylines << { layer: layer, points: part.outer, closed: true }
          part.normalized_circles.each do |entity|
            if entity.type == :circle
              circles << { layer: layer, centre: [entity.centre.x, entity.centre.y], radius: entity.radius }
            else
              polylines << { layer: layer, points: entity.vertices, closed: true }
            end
          end
          labels << { layer: 'T18_ANNOTATION', x: part.outer.first[0], y: part.outer.first[1], text: part.id }
          layers << 'T18_ANNOTATION'
        end
      end
      { layers: layers.uniq, polylines: polylines, circles: circles, labels: labels }
    end

    def export_issue_hash(issue)
      {
        severity: 'blocking',
        code: issue.code,
        partId: issue.part_id,
        name: nil,
        instancePath: [],
        message: issue.message,
        suggestion: 'Adjust layout spacing, sheet size, or cutter diameter and export again.'
      }
    end

    def warning_hash(warning)
      { code: warning.code, message: warning.message }
    end

    def exception_issue_hash(error)
      warn("[marine_plywood_nesting] export failed: #{error.class}: #{error.message}")
      {
        severity: 'blocking',
        code: 'export_failed',
        partId: nil,
        name: nil,
        instancePath: [],
        message: 'DXF export failed.',
        suggestion: 'Check the Ruby Console for the diagnostic job log and try again.'
      }
    end
  end
end
