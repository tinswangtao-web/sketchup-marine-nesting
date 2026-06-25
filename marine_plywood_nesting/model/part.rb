module MarinePlywoodNesting
  module Model
    class Contour
      attr_reader :points

      def initialize(points)
        normalized = Array(points).map { |point| normalize_point(point) }
        normalized.pop if normalized.length > 1 && normalized.first == normalized.last
        raise ArgumentError, 'contour must have at least four vertices' if normalized.length < 4
        raise ArgumentError, 'contour has duplicate adjacent vertices' if duplicate_adjacent?(normalized)

        @points = normalized.map(&:freeze).freeze
        freeze
      end

      def closed?
        true
      end

      def winding
        signed_area.positive? ? :counter_clockwise : :clockwise
      end

      def reversed
        self.class.new(points.reverse)
      end

      def signed_area
        points.each_with_index.sum do |(x1, y1), index|
          x2, y2 = points[(index + 1) % points.length]
          (x1 * y2) - (x2 * y1)
        end * 0.5
      end

      private

      def normalize_point(point)
        raise ArgumentError, 'point must contain x and y' unless point.respond_to?(:[]) && point.length == 2

        [Float(point[0]), Float(point[1])]
      rescue TypeError
        raise ArgumentError, 'point coordinates must be numeric'
      end

      def duplicate_adjacent?(points)
        points.each_cons(2).any? { |a, b| a == b } || points.first == points.last
      end
    end

    class Pocket
      attr_reader :depth, :contour

      def initialize(depth:, contour:, thickness:)
        @depth = Float(depth)
        raise ArgumentError, 'pocket depth must be positive' unless @depth.positive?
        raise ArgumentError, 'pocket depth must be less than thickness' unless @depth < Float(thickness)

        @contour = Contour.new(contour)
        freeze
      rescue TypeError
        raise ArgumentError, 'pocket depth must be numeric'
      end

      def kind
        :pocket
      end
    end

    class Part
      attr_reader :id, :name, :thickness, :outer, :through_cuts, :pockets, :source

      def initialize(id:, thickness:, outer:, name: nil, through_cuts: [], pockets: [], source: {})
        @id = id.to_s
        raise ArgumentError, 'part id is required' if @id.empty?

        @name = name
        @thickness = Float(thickness)
        raise ArgumentError, 'thickness must be positive' unless @thickness.positive?

        @outer = Contour.new(outer)
        @through_cuts = Array(through_cuts).map { |contour| Contour.new(contour) }.freeze
        @pockets = Array(pockets).map { |pocket| Pocket.new(**symbolize_keys(pocket), thickness: @thickness) }.freeze
        @source = deep_freeze_hash(symbolize_keys(source))
        freeze
      rescue TypeError
        raise ArgumentError, 'thickness must be numeric'
      end

      def features
        pockets
      end

      private

      def symbolize_keys(hash)
        hash.each_with_object({}) { |(key, value), result| result[key.to_sym] = value }
      end

      def deep_freeze_hash(hash)
        hash.each_with_object({}) do |(key, value), result|
          result[key] =
            case value
            when Array
              value.map { |entry| entry.is_a?(Hash) ? deep_freeze_hash(entry) : entry }.freeze
            when Hash
              deep_freeze_hash(value)
            else
              value
            end
        end.freeze
      end
    end
  end
end
