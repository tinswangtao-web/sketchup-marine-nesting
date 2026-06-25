module MarinePlywoodNesting
  module Geometry
    class Vector
      attr_reader :x, :y, :z

      def initialize(x, y, z = 0.0)
        @x = Float(x)
        @y = Float(y)
        @z = Float(z)
        freeze
      end

      def +(other)
        self.class.new(x + other.x, y + other.y, z + other.z)
      end

      def -(other)
        self.class.new(x - other.x, y - other.y, z - other.z)
      end

      def *(scalar)
        self.class.new(x * scalar, y * scalar, z * scalar)
      end

      def dot(other)
        (x * other.x) + (y * other.y) + (z * other.z)
      end

      def cross(other)
        self.class.new(
          (y * other.z) - (z * other.y),
          (z * other.x) - (x * other.z),
          (x * other.y) - (y * other.x)
        )
      end

      def length
        Math.sqrt(dot(self))
      end

      def normalize
        magnitude = length
        raise ArgumentError, 'zero-length vector' if magnitude.zero?

        self * (1.0 / magnitude)
      end

      def to_a
        [x, y, z]
      end
    end

    Point = Vector
  end
end
