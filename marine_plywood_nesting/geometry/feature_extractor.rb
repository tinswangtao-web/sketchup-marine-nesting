require_relative '../model/part'

module MarinePlywoodNesting
  module Geometry
    class FeatureExtractor
      class ExtractionError < StandardError
        attr_reader :code

        def initialize(code, message)
          @code = code
          super(message)
        end
      end

      SUPPORTED_BOTTOM = 'parallel_planar'.freeze

      def initialize(tolerance:)
        @tolerance = Float(tolerance)
      end

      def extract(payload)
        data = symbolize_keys(payload)
        raise ExtractionError.new(:disconnected_solid, 'solid contains disconnected volumes') if data[:disconnected]

        validate_pockets(data)
        outer = normalized_outer(data.fetch(:a_face_loops))
        through_cuts = normalized_through_cuts(data.fetch(:a_face_loops))
        pockets = normalized_pockets(data.fetch(:pockets, []), Float(data.fetch(:thickness)))

        Model::Part.new(
          id: data.fetch(:id),
          name: data[:name],
          thickness: data.fetch(:thickness),
          outer: outer.points,
          through_cuts: through_cuts.map(&:points),
          pockets: pockets.map { |pocket| { depth: pocket.fetch(:depth), contour: pocket.fetch(:contour).points } },
          source: data.fetch(:source, {})
        )
      end

      private

      attr_reader :tolerance

      def validate_pockets(data)
        pockets = data.fetch(:pockets, [])
        sides = pockets.map { |pocket| pocket.fetch('side', pocket[:side]) }.compact.uniq
        raise ExtractionError.new(:double_sided_pocket, 'pockets exist on both A and B faces') if sides.include?('a') && sides.include?('b')

        unsupported = pockets.find { |pocket| pocket.fetch('bottom', pocket[:bottom]) != SUPPORTED_BOTTOM }
        return unless unsupported

        code =
          case unsupported.fetch('bottom', unsupported[:bottom])
          when 'sloped' then :unsupported_sloped_bottom
          when 'conical' then :unsupported_conical_bottom
          when 'curved' then :unsupported_curved_bottom
          else :unsupported_bottom
          end
        raise ExtractionError.new(code, 'pocket bottom is not a supported planar parallel face')
      end

      def normalized_outer(loops)
        candidates = loops.select { |loop| loop.fetch('kind', loop[:kind]) == 'outer' }
        raise ExtractionError.new(:missing_outer_loop, 'part has no outer loop') if candidates.empty?

        contour = Model::Contour.new(candidates.max_by { |loop| area_abs(loop.fetch('points', loop[:points])) }.fetch('points'))
        contour.winding == :counter_clockwise ? contour : contour.reversed
      end

      def normalized_through_cuts(loops)
        loops.select { |loop| loop.fetch('through', loop[:through]) }.map do |loop|
          contour = Model::Contour.new(loop.fetch('points', loop[:points]))
          contour.winding == :clockwise ? contour : contour.reversed
        end
      end

      def normalized_pockets(pockets, thickness)
        depth_groups = []
        pockets.map do |pocket|
          depth = merged_depth(Float(pocket.fetch('depth', pocket[:depth])), depth_groups)
          raise ExtractionError.new(:invalid_pocket_depth, 'pocket depth must be inside part thickness') unless depth.positive? && depth < thickness

          contour = Model::Contour.new(pocket.fetch('points', pocket[:points]))
          { depth: depth, contour: contour.winding == :clockwise ? contour : contour.reversed }
        end
      end

      def merged_depth(depth, groups)
        existing = groups.find { |candidate| (candidate - depth).abs <= tolerance }
        return existing unless existing.nil?

        rounded_mm = depth.round
        representative = (depth - rounded_mm).abs <= tolerance ? rounded_mm.to_f : depth.round(3)
        groups << representative
        representative
      end

      def area_abs(points)
        Model::Contour.new(points).signed_area.abs
      end

      def symbolize_keys(hash)
        hash.each_with_object({}) { |(key, value), result| result[key.to_sym] = value }
      end
    end
  end
end
