require_relative '../geometry/dogbone'
require_relative 'circle_normalizer'

module MarinePlywoodNesting
  module Export
    Issue = Struct.new(:code, :part_id, :message, keyword_init: true)
    ExportPart = Struct.new(:id, :outer, :dogbones, :normalized_circles, keyword_init: true)
    ExportSheet = Struct.new(:index, :width, :height, :margin, :parts, keyword_init: true)
    BuiltExportModel = Struct.new(:sheets, :issues, keyword_init: true)

    module ExportModel
      EPSILON = 1e-9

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
          next if contour_distance(left.outer, right.outer) >= spacing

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

      def contour_distance(left, right)
        return 0.0 if polygons_overlap?(left, right)

        edges(left).product(edges(right)).map do |(left_start, left_end), (right_start, right_end)|
          segment_distance(left_start, left_end, right_start, right_end)
        end.min || Float::INFINITY
      end

      def polygons_overlap?(left, right)
        return true if left.any? { |point| point_in_polygon?(point, right, true) }
        return true if right.any? { |point| point_in_polygon?(point, left, true) }

        edges(left).any? do |left_start, left_end|
          edges(right).any? do |right_start, right_end|
            segments_intersect?(left_start, left_end, right_start, right_end)
          end
        end
      end

      def edges(points)
        points.each_with_index.map { |point, index| [point, points[(index + 1) % points.length]] }
      end

      def point_in_polygon?(point, polygon, boundary_inside)
        inside = false
        edges(polygon).each do |start_point, end_point|
          return boundary_inside if point_on_segment?(point, start_point, end_point)

          crosses = (start_point[1] > point[1]) != (end_point[1] > point[1])
          next unless crosses

          x = ((end_point[0] - start_point[0]) * (point[1] - start_point[1]) / (end_point[1] - start_point[1])) + start_point[0]
          inside = !inside if point[0] < x
        end
        inside
      end

      def segments_intersect?(a, b, c, d)
        orientation_ab_c = orientation(a, b, c)
        orientation_ab_d = orientation(a, b, d)
        orientation_cd_a = orientation(c, d, a)
        orientation_cd_b = orientation(c, d, b)

        return true if orientation_ab_c != orientation_ab_d && orientation_cd_a != orientation_cd_b

        point_on_segment?(c, a, b) ||
          point_on_segment?(d, a, b) ||
          point_on_segment?(a, c, d) ||
          point_on_segment?(b, c, d)
      end

      def orientation(a, b, c)
        value = ((b[1] - a[1]) * (c[0] - b[0])) - ((b[0] - a[0]) * (c[1] - b[1]))
        return 0 if value.abs < EPSILON

        value.positive? ? 1 : 2
      end

      def point_on_segment?(point, start_point, end_point)
        cross = ((point[1] - start_point[1]) * (end_point[0] - start_point[0])) -
                ((point[0] - start_point[0]) * (end_point[1] - start_point[1]))
        return false if cross.abs > EPSILON

        point[0] >= [start_point[0], end_point[0]].min - EPSILON &&
          point[0] <= [start_point[0], end_point[0]].max + EPSILON &&
          point[1] >= [start_point[1], end_point[1]].min - EPSILON &&
          point[1] <= [start_point[1], end_point[1]].max + EPSILON
      end

      def segment_distance(a, b, c, d)
        [
          point_segment_distance(a, c, d),
          point_segment_distance(b, c, d),
          point_segment_distance(c, a, b),
          point_segment_distance(d, a, b)
        ].min
      end

      def point_segment_distance(point, start_point, end_point)
        dx = end_point[0] - start_point[0]
        dy = end_point[1] - start_point[1]
        return Math.hypot(point[0] - start_point[0], point[1] - start_point[1]) if dx.zero? && dy.zero?

        t = (((point[0] - start_point[0]) * dx) + ((point[1] - start_point[1]) * dy)) / ((dx * dx) + (dy * dy))
        t = [[t, 0.0].max, 1.0].min
        Math.hypot(point[0] - (start_point[0] + (t * dx)), point[1] - (start_point[1] + (t * dy)))
      end
    end
  end
end
