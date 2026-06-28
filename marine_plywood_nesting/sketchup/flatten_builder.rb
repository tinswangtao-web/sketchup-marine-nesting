require_relative '../flatten/layout'
require_relative 'operation'

module MarinePlywoodNesting
  module Sketchup
    class FlattenBuilder
      class NoPanelsError < StandardError; end

      INCH_TO_MM = 25.4
      SLOT_LABEL_GAP_MM = 4.0
      SLOT_LABEL_EDGE_CLEARANCE_MM = 8.0
      SLOT_LABEL_ESTIMATED_WIDTH_MM = 36.0
      SLOT_LABEL_Z_OFFSET_MM = 2.0

      def initialize(model:, clock: Time.now)
        @model = model
        @clock = clock
      end

      def build(items:, ignored_count:, spacing:, obstacles: [])
        items = Array(items)
        raise NoPanelsError, '没有识别到板件' if items.empty?

        Operation.run(model, 'Build CNC flatten preview') do
          placements = Flatten::Layout.new(spacing: spacing, obstacles: obstacles).call(layout_items(items))
          placements.each { |placement| add_item(placement) }
          { group_name: nil, flattened_count: placements.length, ignored_count: ignored_count }
        end
      end

      private

      attr_reader :model, :clock

      def layout_items(items)
        items.map { |item| { id: item.id, item: item, width: item.width, height: item.height } }
      end

      def add_item(placement)
        item = placement.fetch(:item)
        transform = placement_transform(placement)
        move_source(item.source, transform)
        add_slot_depth_labels(item, placement)
      end

      def placement_transform(placement)
        item = placement.fetch(:item)
        return fallback_transform(placement, item) unless defined?(::Geom::Transformation)

        translation = ::Geom::Transformation.translation([
          mm_to_inches(placement.fetch(:x) - layout_min_x(item)),
          mm_to_inches(placement.fetch(:y) - layout_min_y(item)),
          0
        ])
        local_transform(item, translation * flatten_rotation(item.normal))
      end

      def flatten_rotation(normal_values)
        return ::Geom::Transformation.new unless defined?(::Geom::Vector3d)

        normal = ::Geom::Vector3d.new(*normal_values)
        z_axis = ::Geom::Vector3d.new(0, 0, 1)
        angle = normal.angle_between(z_axis)
        return ::Geom::Transformation.new if angle.abs < 1e-9

        axis =
          if normal.respond_to?(:cross)
            normal.cross(z_axis)
          else
            nil
          end
        axis = ::Geom::Vector3d.new(1, 0, 0) if axis.nil? || axis.length < 1e-9
        ::Geom::Transformation.rotation([0, 0, 0], axis, angle)
      rescue StandardError
        ::Geom::Transformation.new
      end

      def fallback_transform(placement, item)
        {
          x: placement.fetch(:x) - layout_min_x(item),
          y: placement.fetch(:y) - layout_min_y(item),
          z: 0.0,
          normal: item.normal
        }
      end

      def layout_min_x(item)
        Float(item.respond_to?(:layout_min_x) && item.layout_min_x ? item.layout_min_x : 0.0)
      end

      def layout_min_y(item)
        Float(item.respond_to?(:layout_min_y) && item.layout_min_y ? item.layout_min_y : 0.0)
      end

      def local_transform(item, world_transform)
        return world_transform unless defined?(::Geom::Transformation)
        return world_transform unless item.respond_to?(:parent_world_transform) && item.parent_world_transform

        parent_world = ::Geom::Transformation.new(item.parent_world_transform)
        parent_world.inverse * world_transform
      rescue StandardError
        world_transform
      end

      def move_source(source, transform)
        if source.respond_to?(:transformation=)
          source.transformation = transform
        elsif source.respond_to?(:transform!)
          source.transform!(transform)
        else
          raise ArgumentError, 'source entity cannot be transformed'
        end
      end

      def add_slot_depth_labels(item, placement)
        entities = model.respond_to?(:active_entities) ? model.active_entities : nil
        return unless entities&.respond_to?(:add_text)

        pockets(item).each do |pocket|
          depth = pocket_value(pocket, :depth)
          contour = pocket_value(pocket, :contour)
          next if depth.nil? || contour.nil?

          points = normalized_points(contour)
          next if points.empty?

          entities.add_text(slot_depth_text(depth), slot_label_point(item, placement, points))
        end
      end

      def pockets(item)
        return [] unless item.respond_to?(:pockets)

        Array(item.pockets)
      end

      def pocket_value(pocket, key)
        return pocket.fetch(key) if pocket.respond_to?(:key?) && pocket.key?(key)
        return pocket.fetch(key.to_s) if pocket.respond_to?(:key?) && pocket.key?(key.to_s)
        return pocket.public_send(key) if pocket.respond_to?(key)

        nil
      end

      def normalized_points(points)
        Array(points).map do |point|
          next unless point.respond_to?(:[]) && point.length >= 2

          [Float(point[0]), Float(point[1])]
        end.compact
      rescue TypeError
        []
      end

      def slot_depth_text(depth)
        "槽深 #{format_depth(depth)}mm"
      end

      def format_depth(value)
        number = Float(value)
        return number.to_i.to_s if number == number.to_i

        format('%.3f', number).sub(/0+\z/, '').sub(/\.\z/, '')
      end

      def slot_label_point(item, placement, points)
        min_x, max_x = points.map(&:first).minmax
        min_y, max_y = points.map(&:last).minmax
        local_x, local_y = slot_label_local_point(item, min_x, max_x, min_y, max_y)
        [
          mm_to_inches(Float(placement.fetch(:x)) + local_x),
          mm_to_inches(Float(placement.fetch(:y)) + local_y),
          mm_to_inches(slot_label_z(item))
        ]
      end

      def slot_label_z(item)
        max_z =
          if item.respond_to?(:layout_max_z) && item.layout_max_z
            Float(item.layout_max_z)
          else
            Float(item.thickness)
          end
        max_z + SLOT_LABEL_Z_OFFSET_MM
      end

      def slot_label_local_point(item, min_x, max_x, min_y, max_y)
        centre_x = (min_x + max_x) / 2.0
        centre_y = (min_y + max_y) / 2.0
        right_x = max_x + SLOT_LABEL_GAP_MM
        return [right_x, centre_y] if right_x + SLOT_LABEL_ESTIMATED_WIDTH_MM <= Float(item.width) - SLOT_LABEL_EDGE_CLEARANCE_MM

        above_y = max_y + SLOT_LABEL_GAP_MM
        return [centre_x, above_y] if above_y <= Float(item.height) - SLOT_LABEL_EDGE_CLEARANCE_MM

        [Float(item.width) + SLOT_LABEL_GAP_MM, centre_y]
      end

      def mm_to_inches(value)
        Float(value) / INCH_TO_MM
      end
    end
  end
end
