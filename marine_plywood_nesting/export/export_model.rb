require_relative '../geometry/dogbone'
require_relative 'circle_normalizer'

module MarinePlywoodNesting
  module Export
    Issue = Struct.new(:code, :part_id, :message, keyword_init: true)
    ExportPart = Struct.new(:id, :outer, :dogbones, :normalized_circles, keyword_init: true)
    ExportSheet = Struct.new(:index, :width, :height, :margin, :parts, keyword_init: true)
    BuiltExportModel = Struct.new(:sheets, :issues, keyword_init: true)

    module ExportModel
      module_function

      def build(job, cutter_diameter:, tolerance_mm:, spacing_mm: 6.0)
        copy = Marshal.load(Marshal.dump(job))
        issues = []
        sheets = copy.fetch(:sheets).map do |sheet|
          parts = sheet.fetch(:parts).map do |part|
            issues.concat(validate_part(sheet, part))
            dogbones = part.fetch(:inner, []).flat_map do |loop|
              result = Geometry::Dogbone.apply(loop, cutter_diameter: cutter_diameter)
              issues.concat(result.warnings.map { |warning| Issue.new(code: warning.code, part_id: part.fetch(:id), message: warning.message) })
              result.arcs
            end
            circles = part.fetch(:circles, []).map do |circle|
              contour = ExportContour.new(layer: 'T18_CUT', kind: :cut, vertices: circle, source_contour_id: part.fetch(:id))
              result = CircleNormalizer.normalize(contour: contour, tolerance_mm: tolerance_mm)
              issues.concat(result.warnings.map { |warning| Issue.new(code: warning.code, part_id: part.fetch(:id), message: warning.message) })
              result.entity
            end
            ExportPart.new(id: part.fetch(:id), outer: part.fetch(:outer), dogbones: dogbones, normalized_circles: circles)
          end
          issues.concat(validate_spacing(parts, spacing_mm))
          ExportSheet.new(index: sheet.fetch(:index), width: sheet.fetch(:width), height: sheet.fetch(:height), margin: sheet.fetch(:margin), parts: parts)
        end
        BuiltExportModel.new(sheets: sheets, issues: issues)
      end

      def validate_part(sheet, part)
        box = bounds(part.fetch(:outer))
        margin = Float(sheet.fetch(:margin))
        width = Float(sheet.fetch(:width))
        height = Float(sheet.fetch(:height))
        return [] if box[:min_x] >= margin && box[:min_y] >= margin && box[:max_x] <= width - margin && box[:max_y] <= height - margin

        [Issue.new(code: 'sheet_bounds', part_id: part.fetch(:id), message: 'Part violates sheet margin')]
      end

      def validate_spacing(parts, spacing)
        issues = []
        parts.combination(2) do |left, right|
          next if box_distance(bounds(left.outer), bounds(right.outer)) >= spacing

          issues << Issue.new(code: 'part_spacing', part_id: "#{left.id}/#{right.id}", message: 'Parts are too close')
        end
        issues
      end

      def bounds(points)
        xs = points.map { |point| point[0] }
        ys = points.map { |point| point[1] }
        { min_x: xs.min, max_x: xs.max, min_y: ys.min, max_y: ys.max }
      end

      def box_distance(a, b)
        dx = [a[:min_x] - b[:max_x], b[:min_x] - a[:max_x], 0].max
        dy = [a[:min_y] - b[:max_y], b[:min_y] - a[:max_y], 0].max
        Math.hypot(dx, dy)
      end
    end
  end
end
