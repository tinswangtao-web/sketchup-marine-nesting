module MarinePlywoodNesting
  module Geometry
    class ThicknessMatcher
      Match = Struct.new(:status, :value, :candidates, keyword_init: true)

      def initialize(presets, tolerance)
        @presets = Array(presets).map { |value| Float(value) }.sort.freeze
        @tolerance = Float(tolerance)
      end

      def match(thickness)
        measured = Float(thickness)
        candidates = @presets.select { |preset| (preset - measured).abs <= @tolerance }

        case candidates.length
        when 0
          Match.new(status: :unmatched, value: nil, candidates: [])
        when 1
          Match.new(status: :matched, value: candidates.first, candidates: candidates)
        else
          Match.new(status: :ambiguous, value: nil, candidates: candidates)
        end
      end
    end
  end
end
