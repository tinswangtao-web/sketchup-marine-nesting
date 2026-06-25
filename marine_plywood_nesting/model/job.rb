require_relative 'part'

module MarinePlywoodNesting
  module Model
    class Placement
      attr_reader :part_id, :x, :y, :rotation

      def initialize(part_id:, x:, y:, rotation:)
        @part_id = part_id.to_s
        raise ArgumentError, 'placement part_id is required' if @part_id.empty?

        @x = Float(x)
        @y = Float(y)
        @rotation = Float(rotation)
        freeze
      rescue TypeError
        raise ArgumentError, 'placement coordinates must be numeric'
      end
    end

    class Sheet
      attr_reader :thickness, :index, :placements

      def initialize(thickness:, index:, placements: [])
        @thickness = Float(thickness)
        raise ArgumentError, 'sheet thickness must be positive' unless @thickness.positive?

        @index = Integer(index)
        raise ArgumentError, 'sheet index must be positive' unless @index.positive?

        @placements = Array(placements).freeze
        freeze
      rescue TypeError
        raise ArgumentError, 'sheet values must be numeric'
      end
    end

    class Job
      attr_reader :id, :parts, :sheets, :issues

      def initialize(id:, parts:, sheets: [], issues: [])
        @id = id.to_s
        raise ArgumentError, 'job id is required' if @id.empty?

        @parts = Array(parts).freeze
        @sheets = Array(sheets).freeze
        @issues = Array(issues).freeze
        freeze
      end
    end
  end
end
