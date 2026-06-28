require_relative '../flatten/layout'
require_relative 'operation'

module MarinePlywoodNesting
  module Sketchup
    class FlattenBuilder
      class NoPanelsError < StandardError; end

      LABEL_Z_MM = 20.0
      INCH_TO_MM = 25.4

      def initialize(model:, clock: Time.now)
        @model = model
        @clock = clock
        @build_counts = Hash.new(0)
      end

      def build(items:, ignored_count:, spacing:)
        items = Array(items)
        raise NoPanelsError, '没有识别到板件' if items.empty?

        Operation.run(model, 'Build CNC flatten preview') do
          group = model.active_entities.add_group
          group.name = next_group_name
          group.locked = true if group.respond_to?(:locked=)
          placements = Flatten::Layout.new(spacing: spacing).call(layout_items(items))
          placements.each { |placement| add_item(group.entities, placement) }
          { group_name: group.name, flattened_count: placements.length, ignored_count: ignored_count }
        end
      end

      private

      attr_reader :model, :clock

      def next_group_name
        base = "CNC 展开_#{clock.strftime('%Y%m%d_%H%M%S')}"
        @build_counts[base] += 1
        @build_counts[base] == 1 ? base : "#{base}_v#{@build_counts[base]}"
      end

      def layout_items(items)
        items.map { |item| { id: item.id, item: item, width: item.width, height: item.height } }
      end

      def add_item(entities, placement)
        item = placement.fetch(:item)
        transform = placement_transform(placement)
        if item.source.respond_to?(:definition)
          entities.add_instance(item.source.definition, transform)
        else
          entities.add_group(item.source)
        end
        entities.add_text(label_for(item), label_point(placement)) if entities.respond_to?(:add_text)
      end

      def placement_transform(placement)
        item = placement.fetch(:item)
        return fallback_transform(placement, item) unless defined?(::Geom::Transformation)

        translation = ::Geom::Transformation.translation([
          mm_to_inches(placement.fetch(:x)),
          mm_to_inches(placement.fetch(:y)),
          0
        ])
        translation * flatten_rotation(item.normal)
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
          x: placement.fetch(:x),
          y: placement.fetch(:y),
          z: 0.0,
          normal: item.normal
        }
      end

      def label_for(item)
        [item.id, item.name].compact.join(' ')
      end

      def label_point(placement)
        [
          mm_to_inches(placement.fetch(:x) + (placement.fetch(:width) / 2.0)),
          mm_to_inches(placement.fetch(:y) + (placement.fetch(:height) / 2.0)),
          mm_to_inches(LABEL_Z_MM)
        ]
      end

      def mm_to_inches(value)
        Float(value) / INCH_TO_MM
      end
    end
  end
end
