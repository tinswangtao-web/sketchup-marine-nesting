module MarinePlywoodNesting
  module Geometry
    module Dogbone
      Arc = Struct.new(:center, :radius, :corner_index, keyword_init: true)
      Warning = Struct.new(:code, :message, keyword_init: true)
      Result = Struct.new(:arcs, :warnings, keyword_init: true)

      module_function

      def apply(loop, cutter_diameter:, loop_type: :inner)
        return Result.new(arcs: [], warnings: []) if loop_type == :outer

        vertices, arcs = normalize(loop)
        return warning('existing_arc', 'Existing arcs are not dogboned') unless arcs.empty?
        return warning('degenerate_edge', 'Loop contains duplicate adjacent vertices') if degenerate?(vertices)

        radius = Float(cutter_diameter) / 2.0
        return warning('insufficient_edge_length', 'Adjacent edge is too short for cutter radius') if short_edge?(vertices, radius * 2.0)

        Result.new(
          arcs: vertices.each_with_index.map { |point, index| Arc.new(center: dogbone_center(vertices, index, radius), radius: radius, corner_index: index) },
          warnings: []
        )
      end

      def normalize(loop)
        if loop.is_a?(Hash)
          [loop.fetch(:vertices), Array(loop[:arcs])]
        else
          [loop, []]
        end
      end

      def warning(code, message)
        Result.new(arcs: [], warnings: [Warning.new(code: code, message: message)])
      end

      def degenerate?(vertices)
        vertices.each_with_index.any? { |point, index| point == vertices[(index + 1) % vertices.length] }
      end

      def short_edge?(vertices, minimum)
        vertices.each_with_index.any? { |point, index| distance(point, vertices[(index + 1) % vertices.length]) < minimum }
      end

      def dogbone_center(vertices, index, radius)
        previous = vertices[(index - 1) % vertices.length]
        current = vertices[index]
        following = vertices[(index + 1) % vertices.length]
        v1 = unit([previous[0] - current[0], previous[1] - current[1]])
        v2 = unit([following[0] - current[0], following[1] - current[1]])
        bisector = unit([v1[0] + v2[0], v1[1] + v2[1]])
        [current[0] + (bisector[0] * radius), current[1] + (bisector[1] * radius)]
      end

      def unit(vector)
        length = Math.sqrt((vector[0] * vector[0]) + (vector[1] * vector[1]))
        return [0.0, 0.0] if length.zero?

        [vector[0] / length, vector[1] / length]
      end

      def distance(a, b)
        Math.hypot(a[0] - b[0], a[1] - b[1])
      end
    end
  end
end
