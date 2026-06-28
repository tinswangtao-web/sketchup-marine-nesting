module MarinePlywoodNesting
  module Flatten
    class Layout
      DEFAULT_MAX_ROW_WIDTH = 2400.0

      def initialize(spacing:, max_row_width: DEFAULT_MAX_ROW_WIDTH)
        @spacing = Float(spacing)
        @max_row_width = Float(max_row_width)
      end

      def call(items)
        cursor_x = 0.0
        cursor_y = 0.0
        row_height = 0.0

        Array(items).map do |item|
          width = Float(item.fetch(:width))
          height = Float(item.fetch(:height))
          if cursor_x.positive? && cursor_x + width > max_row_width
            cursor_x = 0.0
            cursor_y += row_height + spacing
            row_height = 0.0
          end

          placed = item.merge(x: clean(cursor_x), y: clean(cursor_y), width: width, height: height)
          cursor_x += width + spacing
          row_height = [row_height, height].max
          placed
        end
      end

      private

      attr_reader :spacing, :max_row_width

      def clean(value)
        value.abs < 1e-9 ? 0.0 : value
      end
    end
  end
end
