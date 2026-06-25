require_relative 'vector'

module MarinePlywoodNesting
  module Geometry
    class LocalTransform
      def initialize(origin:, x_axis:, y_axis:, z_axis:)
        @origin = origin
        @x_axis = x_axis
        @y_axis = y_axis
        @z_axis = z_axis
        freeze
      end

      def apply(point)
        relative = point - @origin
        Vector.new(relative.dot(@x_axis), relative.dot(@y_axis), relative.dot(@z_axis))
      end
    end

    class PlaneFrame
      attr_reader :thickness, :a_origin, :b_origin, :world_to_local

      Plane = Struct.new(:indices, :vertices, :normal, :origin, :area, keyword_init: true)

      def self.build(solid, tolerance:)
        new(solid, Float(tolerance)).build
      end

      def initialize(solid, tolerance)
        @solid = solid
        @tolerance = tolerance
      end

      def build
        reject_two_sided_pockets
        vertices = @solid.fetch(:vertices).map { |point| Point.new(point[0], point[1], point[2]) }
        planes = @solid.fetch(:faces).map { |face| build_plane(face, vertices) }
        selected = select_opposed_face_pair(planes)
        a_plane, b_plane = orient_pair(*selected)
        thickness = (b_plane.origin - a_plane.origin).dot(a_plane.normal).abs
        verify_vertices_between_planes(vertices, a_plane.normal, a_plane.origin, thickness)

        x_axis = (a_plane.vertices[1] - a_plane.vertices[0]).normalize
        z_axis = ((b_plane.origin - a_plane.origin).dot(a_plane.normal).positive? ? a_plane.normal : a_plane.normal * -1.0).normalize
        y_axis = z_axis.cross(x_axis).normalize
        x_axis = y_axis.cross(z_axis).normalize

        self.class.allocate.tap do |frame|
          frame.instance_variable_set(:@thickness, thickness)
          frame.instance_variable_set(:@a_origin, a_plane.origin)
          frame.instance_variable_set(:@b_origin, b_plane.origin)
          frame.instance_variable_set(
            :@world_to_local,
            LocalTransform.new(origin: a_plane.origin, x_axis: x_axis, y_axis: y_axis, z_axis: z_axis)
          )
          frame.freeze
        end
      end

      private

      def reject_two_sided_pockets
        pockets = Array(@solid[:pockets])
        raise ArgumentError, 'two-sided pockets are unsupported' if pockets.include?(:a) && pockets.include?(:b)
      end

      def build_plane(face, vertices)
        face_vertices = face.map { |index| vertices.fetch(index) }
        normal = area_vector(face_vertices)
        area = normal.length * 0.5
        raise ArgumentError, 'degenerate face' if area <= @tolerance

        unit_normal = normal.normalize
        origin = face_vertices.first
        face_vertices.each do |vertex|
          distance = (vertex - origin).dot(unit_normal).abs
          raise ArgumentError, 'non-planar face' if distance > @tolerance
        end

        Plane.new(indices: face, vertices: face_vertices, normal: unit_normal, origin: origin, area: area)
      end

      def area_vector(vertices)
        sum = Vector.new(0, 0, 0)
        vertices.each_with_index do |current, index|
          following = vertices[(index + 1) % vertices.length]
          sum += current.cross(following)
        end
        sum
      end

      def select_opposed_face_pair(planes)
        candidates = []
        planes.combination(2) do |left, right|
          next unless left.normal.dot(right.normal).abs >= 1.0 - 1e-6

          separation = (right.origin - left.origin).dot(left.normal).abs
          next if separation <= @tolerance

          candidates << [left.area + right.area, separation, left, right]
        end
        raise ArgumentError, 'no opposed face pair found' if candidates.empty?

        candidates.max_by { |area_sum, _separation, _left, _right| area_sum }.last(2)
      end

      def orient_pair(left, right)
        return [left, right] if (right.origin - left.origin).dot(left.normal).positive?

        [right, left]
      end

      def verify_vertices_between_planes(vertices, normal, origin, thickness)
        vertices.each do |vertex|
          distance = (vertex - origin).dot(normal)
          on_a = distance.abs <= @tolerance
          on_b = (distance - thickness).abs <= @tolerance
          between = distance > -@tolerance && distance < thickness + @tolerance
          raise ArgumentError, 'variable thickness geometry' unless on_a || on_b || between
        end
      end
    end
  end
end
