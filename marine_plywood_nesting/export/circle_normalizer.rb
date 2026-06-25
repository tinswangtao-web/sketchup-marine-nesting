module MarinePlywoodNesting
  module Export
    Point2D = Struct.new(:x, :y, keyword_init: true)
    Warning = Struct.new(:code, :message, keyword_init: true)
    NormalizationResult = Struct.new(:entity, :warnings, keyword_init: true)

    class ExportContour
      attr_reader :layer, :kind, :vertices, :arcs, :source_contour_id

      def initialize(layer:, kind:, vertices:, arcs: [], source_contour_id: nil)
        @layer = layer
        @kind = kind
        @vertices = vertices.map { |point| [Float(point[0]), Float(point[1])].freeze }.freeze
        @arcs = arcs.freeze
        @source_contour_id = source_contour_id
        freeze
      end
    end

    PolylineEntity = Struct.new(:type, :layer, :kind, :vertices, :source_contour_id, keyword_init: true)
    CircleEntity = Struct.new(:type, :layer, :kind, :centre, :radius, :source_contour_id, keyword_init: true)

    module CircleNormalizer
      module_function

      def normalize(contour:, tolerance_mm:)
        warning = skip_reason(contour, tolerance_mm)
        return polyline(contour, warning) if warning

        centre = opposite_midpoint(contour.vertices, 0)
        radii = contour.vertices.map { |point| distance(point, [centre.x, centre.y]) }
        if radii.max - radii.min > tolerance_mm
          return polyline(contour, Warning.new(code: 'inconsistent_radius', message: 'Vertex radii are not consistent'))
        end

        NormalizationResult.new(
          entity: CircleEntity.new(type: :circle, layer: contour.layer, kind: contour.kind, centre: centre, radius: radii.sum / radii.length, source_contour_id: contour.source_contour_id),
          warnings: []
        )
      end

      def skip_reason(contour, tolerance_mm)
        return Warning.new(code: 'existing_arc', message: 'Contour already contains arcs') unless contour.arcs.empty?
        return Warning.new(code: 'too_few_segments', message: 'Approximate circle needs at least 24 segments') if contour.vertices.length < 24
        return Warning.new(code: 'odd_vertex_count', message: 'Odd vertex approximate circles are intentionally preserved') if contour.vertices.length.odd?
        return Warning.new(code: 'degenerate_edge', message: 'Contour contains duplicate adjacent vertices') if degenerate?(contour.vertices)

        expected = opposite_midpoint(contour.vertices, 0)
        half = contour.vertices.length / 2
        half.times do |index|
          midpoint = opposite_midpoint(contour.vertices, index)
          return Warning.new(code: 'inconsistent_opposite_midpoint', message: 'Opposite vertex midpoints do not agree') if distance([midpoint.x, midpoint.y], [expected.x, expected.y]) > tolerance_mm
        end
        nil
      end

      def polyline(contour, warning)
        NormalizationResult.new(
          entity: PolylineEntity.new(type: :polyline, layer: contour.layer, kind: contour.kind, vertices: contour.vertices, source_contour_id: contour.source_contour_id),
          warnings: [warning]
        )
      end

      def opposite_midpoint(vertices, index)
        opposite = vertices[(index + (vertices.length / 2)) % vertices.length]
        current = vertices[index]
        Point2D.new(x: (current[0] + opposite[0]) / 2.0, y: (current[1] + opposite[1]) / 2.0)
      end

      def degenerate?(vertices)
        vertices.each_with_index.any? { |point, index| point == vertices[(index + 1) % vertices.length] }
      end

      def distance(a, b)
        Math.hypot(a[0] - b[0], a[1] - b[1])
      end
    end
  end
end
