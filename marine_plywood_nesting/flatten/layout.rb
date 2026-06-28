module MarinePlywoodNesting
  module Flatten
    class Layout
      DEFAULT_MAX_ROW_WIDTH = 2400.0

      def initialize(spacing:, max_row_width: DEFAULT_MAX_ROW_WIDTH, obstacles: [])
        @spacing = Float(spacing)
        @max_row_width = Float(max_row_width)
        @obstacles = Array(obstacles).map { |obstacle| normalize_obstacle(obstacle) }.compact
      end

      def call(items)
        cursor_x = 0.0
        cursor_y = 0.0
        row_height = 0.0

        Array(items).map do |item|
          width = Float(item.fetch(:width))
          height = Float(item.fetch(:height))
          cursor_x, cursor_y, row_height = advance_until_clear(cursor_x, cursor_y, row_height, width, height)

          placed = item.merge(x: clean(cursor_x), y: clean(cursor_y), width: width, height: height)
          cursor_x += width + spacing
          row_height = [row_height, height].max
          placed
        end
      end

      private

      attr_reader :spacing, :max_row_width, :obstacles

      def advance_until_clear(cursor_x, cursor_y, row_height, width, height)
        loop do
          if cursor_x.positive? && cursor_x + width > max_row_width
            cursor_x = 0.0
            cursor_y += row_height + spacing
            row_height = 0.0
            next
          end

          overlap = obstacle_overlap(cursor_x, cursor_y, width, height)
          return [cursor_x, cursor_y, row_height] unless overlap

          shifted_x = overlap.fetch(:max_x) + spacing
          if shifted_x + width <= max_row_width
            cursor_x = clean(shifted_x)
          else
            cursor_x = 0.0
            cursor_y = clean([cursor_y + row_height + spacing, overlap.fetch(:max_y) + spacing].max)
            row_height = 0.0
          end
        end
      end

      def obstacle_overlap(x, y, width, height)
        candidate = { min_x: x, min_y: y, max_x: x + width, max_y: y + height }
        obstacles.find { |obstacle| rectangles_overlap?(candidate, expanded(obstacle)) }
      end

      def rectangles_overlap?(a, b)
        a.fetch(:min_x) < b.fetch(:max_x) &&
          a.fetch(:max_x) > b.fetch(:min_x) &&
          a.fetch(:min_y) < b.fetch(:max_y) &&
          a.fetch(:max_y) > b.fetch(:min_y)
      end

      def expanded(obstacle)
        {
          min_x: obstacle.fetch(:min_x) - spacing,
          min_y: obstacle.fetch(:min_y) - spacing,
          max_x: obstacle.fetch(:max_x) + spacing,
          max_y: obstacle.fetch(:max_y) + spacing
        }
      end

      def normalize_obstacle(obstacle)
        min_x = fetch_value(obstacle, :min_x)
        min_y = fetch_value(obstacle, :min_y)
        max_x = fetch_value(obstacle, :max_x)
        max_y = fetch_value(obstacle, :max_y)
        if [min_x, min_y, max_x, max_y].any?(&:nil?)
          x = fetch_value(obstacle, :x)
          y = fetch_value(obstacle, :y)
          width = fetch_value(obstacle, :width)
          height = fetch_value(obstacle, :height)
          return nil if [x, y, width, height].any?(&:nil?)

          min_x = x
          min_y = y
          max_x = x + width
          max_y = y + height
        end
        return nil unless max_x > min_x && max_y > min_y

        { min_x: Float(min_x), min_y: Float(min_y), max_x: Float(max_x), max_y: Float(max_y) }
      end

      def fetch_value(object, key)
        return object.fetch(key) if object.respond_to?(:key?) && object.key?(key)
        return object.fetch(key.to_s) if object.respond_to?(:key?) && object.key?(key.to_s)
        return object.public_send(key) if object.respond_to?(key)

        nil
      end

      def clean(value)
        value.abs < 1e-9 ? 0.0 : value
      end
    end
  end
end
