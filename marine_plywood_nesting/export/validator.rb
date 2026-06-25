module MarinePlywoodNesting
  module Export
    class Validator
      def validate(bytes, expected: nil)
        text = bytes.dup.force_encoding('ASCII-8BIT')
        raise ArgumentError, 'DXF is truncated' unless text.include?("\nEOF")
        raise ArgumentError, 'DXF missing ENTITIES section' unless text.include?("ENTITIES")

        lines = text.split(/\n/)
        entities = []
        index = 0
        while index < lines.length - 1
          code = lines[index].strip
          value = lines[index + 1]
          if code == '0' && %w[POLYLINE CIRCLE TEXT].include?(value)
            entity, index = read_entity(value, lines, index + 2)
            entities << entity
          else
            index += 2
          end
        end

        circles = entities.count { |entity| entity[:type] == 'CIRCLE' }
        closed_polylines = entities.count { |entity| entity[:type] == 'POLYLINE' && entity[:closed] }
        layers = Hash.new(0)
        entities.each { |entity| layers[entity[:layer]] += 1 }
        assert_expected(expected, circles, closed_polylines, layers) if expected
        { circles: circles, closed_polylines: closed_polylines, layers: layers }
      end

      private

      def read_entity(type, lines, index)
        entity = { type: type, layer: nil, closed: false }
        while index < lines.length - 1
          code = lines[index].strip
          value = lines[index + 1]
          break if code == '0'

          entity[:layer] = value if code == '8'
          entity[:closed] = value.to_i == 1 if type == 'POLYLINE' && code == '70'
          finite!(value) if %w[10 20 30 40 42].include?(code)
          index += 2
        end
        [entity, index]
      end

      def finite!(value)
        number = Float(value)
        raise ArgumentError, 'non-finite coordinate' unless number.finite?
      rescue TypeError
        raise ArgumentError, 'invalid numeric value'
      end

      def assert_expected(expected, circles, closed_polylines, layers)
        raise ArgumentError, 'circle count mismatch' unless expected.fetch('circles') == circles
        raise ArgumentError, 'closed polyline count mismatch' unless expected.fetch('closed_polylines') == closed_polylines
        expected.fetch('layers').each do |layer, count|
          raise ArgumentError, "layer #{layer} count mismatch" unless layers[layer] == count
        end
      end
    end
  end
end
