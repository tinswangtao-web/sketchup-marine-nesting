module MarinePlywoodNesting
  module Geometry
    module Dogbone
      Arc = Struct.new(:type, :center, :radius, :corner_index, :corner, :start_point, :end_point, :bulge, :angle, keyword_init: true)
      Warning = Struct.new(:code, :message, keyword_init: true)
      Result = Struct.new(:arcs, :warnings, keyword_init: true)
      EPSILON = 1e-9
      RIGHT_ANGLE_TOLERANCE_DEGREES = 0.01

      module_function

      def apply(loop, cutter_diameter:, loop_type: :inner)
        vertices, arcs = normalize(loop)
        return warning('existing_arc', 'Existing arcs are not dogboned') unless arcs.empty?
        return warning('degenerate_edge', 'Loop contains duplicate adjacent vertices') if degenerate?(vertices)

        radius = Float(cutter_diameter) / 2.0
        area = signed_area(vertices)
        is_hole = loop_type != :outer
        patches = []
        vertices.each_index do |index|
          previous = vertices[(index - 1) % vertices.length]
          current = vertices[index]
          following = vertices[(index + 1) % vertices.length]
          next unless needs_dogbone?(previous, current, following, area, is_hole)

          patch = create_c_patch(previous, current, following, radius, index) ||
                  create_short_leg_c_patch(previous, current, following, radius, index)
          patches << patch if patch
        end

        return warning('insufficient_edge_length', 'Adjacent edge is too short for cutter radius') if patches.empty? && has_dogbone_candidate?(vertices, area, is_hole)

        Result.new(arcs: patches, warnings: [])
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

      def signed_area(vertices)
        vertices.each_with_index.sum do |point, index|
          following = vertices[(index + 1) % vertices.length]
          (point[0] * following[1]) - (following[0] * point[1])
        end / 2.0
      end

      def has_dogbone_candidate?(vertices, area, is_hole)
        vertices.each_index.any? do |index|
          needs_dogbone?(vertices[(index - 1) % vertices.length], vertices[index], vertices[(index + 1) % vertices.length], area, is_hole)
        end
      end

      def needs_dogbone?(previous, current, following, area, is_hole)
        incoming = [current[0] - previous[0], current[1] - previous[1]]
        outgoing = [following[0] - current[0], following[1] - current[1]]
        turn = cross(incoming, outgoing)
        return false if turn.abs < EPSILON || area.abs < EPSILON

        area_sign = area.positive? ? 1.0 : -1.0
        turn_sign = turn.positive? ? 1.0 : -1.0
        is_hole ? area_sign == turn_sign : area_sign != turn_sign
      end

      def create_c_patch(previous, current, following, radius, index)
        v1 = unit([previous[0] - current[0], previous[1] - current[1]])
        v2 = unit([following[0] - current[0], following[1] - current[1]])
        return nil unless v1 && v2

        direction = unit([v1[0] + v2[0], v1[1] + v2[1]])
        return nil unless direction

        theta = Math.acos(clamp(dot(v1, v2), -1.0, 1.0))
        cos_half = Math.cos(theta / 2.0)
        return nil if cos_half <= EPSILON

        theta_degrees = theta * 180.0 / Math::PI
        trim = (theta_degrees - 90.0).abs <= RIGHT_ANGLE_TOLERANCE_DEGREES ? radius * Math.sqrt(2.0) : 2.0 * radius * cos_half
        return nil if trim > distance(previous, current) + EPSILON || trim > distance(following, current) + EPSILON

        center = [current[0] + (direction[0] * radius), current[1] + (direction[1] * radius)]
        start_point = [current[0] + (v1[0] * trim), current[1] + (v1[1] * trim)]
        end_point = [current[0] + (v2[0] * trim), current[1] + (v2[1] * trim)]
        Arc.new(
          type: 'circle-45',
          center: center,
          radius: radius,
          corner_index: index,
          corner: current,
          start_point: start_point,
          end_point: end_point,
          bulge: arc_bulge_near_corner(center, radius, start_point, end_point, current),
          angle: theta
        )
      end

      def create_short_leg_c_patch(previous, current, following, radius, index)
        v1 = unit([previous[0] - current[0], previous[1] - current[1]])
        v2 = unit([following[0] - current[0], following[1] - current[1]])
        return nil unless v1 && v2

        len1 = distance(previous, current)
        len2 = distance(following, current)
        theta = Math.acos(clamp(dot(v1, v2), -1.0, 1.0))
        chord = 2.0 * radius
        short_len, long_len, long_dir = if len1 < len2
                                          [len1, len2, v2]
                                        else
                                          [len2, len1, v1]
                                        end
        disc = (chord * chord) - (short_len * short_len * (Math.sin(theta)**2))
        return nil unless (len1 - len2).abs > EPSILON && disc > EPSILON && short_len < chord

        long_trim = (short_len * Math.cos(theta)) + Math.sqrt(disc)
        return nil unless long_trim > EPSILON && long_trim <= long_len + EPSILON

        start_point, end_point = if len1 < len2
                                   [previous, [current[0] + (long_dir[0] * long_trim), current[1] + (long_dir[1] * long_trim)]]
                                 else
                                   [[current[0] + (long_dir[0] * long_trim), current[1] + (long_dir[1] * long_trim)], following]
                                 end
        center = [(start_point[0] + end_point[0]) / 2.0, (start_point[1] + end_point[1]) / 2.0]
        Arc.new(
          type: 'circle-short-leg',
          center: center,
          radius: radius,
          corner_index: index,
          corner: current,
          start_point: start_point,
          end_point: end_point,
          bulge: arc_bulge_near_corner(center, radius, start_point, end_point, current),
          angle: theta
        )
      end

      def unit(vector)
        length = Math.sqrt((vector[0] * vector[0]) + (vector[1] * vector[1]))
        return nil if length < EPSILON

        [vector[0] / length, vector[1] / length]
      end

      def dot(a, b)
        (a[0] * b[0]) + (a[1] * b[1])
      end

      def cross(a, b)
        (a[0] * b[1]) - (a[1] * b[0])
      end

      def distance(a, b)
        Math.hypot(a[0] - b[0], a[1] - b[1])
      end

      def arc_bulge_near_corner(center, radius, start_point, end_point, corner)
        a1 = angle([start_point[0] - center[0], start_point[1] - center[1]])
        angle_delta = signed_angle([start_point[0] - center[0], start_point[1] - center[1]], [end_point[0] - center[0], end_point[1] - center[1]])
        alternative = angle_delta.positive? ? angle_delta - (2.0 * Math::PI) : angle_delta + (2.0 * Math::PI)
        midpoint1 = point_on_circle(center, radius, a1 + (angle_delta / 2.0))
        midpoint2 = point_on_circle(center, radius, a1 + (alternative / 2.0))
        chosen = distance(midpoint1, corner) < distance(midpoint2, corner) ? angle_delta : alternative
        Math.tan(chosen / 4.0)
      end

      def angle(vector)
        Math.atan2(vector[1], vector[0])
      end

      def signed_angle(from, to)
        value = angle(to) - angle(from)
        value -= 2.0 * Math::PI while value > Math::PI
        value += 2.0 * Math::PI while value < -Math::PI
        value
      end

      def point_on_circle(center, radius, angle)
        [center[0] + (radius * Math.cos(angle)), center[1] + (radius * Math.sin(angle))]
      end

      def clamp(value, minimum, maximum)
        [[value, minimum].max, maximum].min
      end
    end
  end
end
