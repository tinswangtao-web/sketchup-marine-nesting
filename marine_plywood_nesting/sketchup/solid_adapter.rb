module MarinePlywoodNesting
  module Sketchup
    class SolidAdapter
      INCH_TO_MM = 25.4

      attr_reader :model_guid

      def initialize(model_guid:)
        @model_guid = model_guid.to_s
      end

      def persistent_id(entity)
        entity.persistent_id
      end

      def name(entity)
        entity.respond_to?(:name) ? entity.name : ''
      end

      def transformation(entity)
        raw = entity.respond_to?(:transformation) ? entity.transformation : nil
        return LeafCollector::IDENTITY if raw.nil?
        return raw.to_a.map { |value| Float(value) } if raw.respond_to?(:to_a)

        Array(raw).map { |value| Float(value) }
      end

      def children(entity)
        source = entity.respond_to?(:definition) ? entity.definition.entities : entity.entities
        Array(source).select { |child| child.respond_to?(:entities) || child.respond_to?(:definition) }
      end

      def faces(entity)
        source = entity.respond_to?(:definition) ? entity.definition.entities : entity.entities
        Array(source).select { |child| face?(child) && visible?(child) }
      end

      def edges(entity)
        source = entity.respond_to?(:definition) ? entity.definition.entities : entity.entities
        Array(source).select { |child| edge?(child) && visible?(child) }
      end

      def bounds(entity)
        raw_bounds = entity.bounds
        return raw_bounds unless raw_bounds.respond_to?(:map)

        raw_bounds.map { |point| point.map { |coordinate| Float(coordinate) * INCH_TO_MM } }
      end

      def manifold?(entity)
        !entity.respond_to?(:manifold?) || entity.manifold?
      end

      def payload(entity)
        width, depth, height = dimensions_mm(entity.bounds)
        sorted = [width, depth, height].sort
        thickness = sorted.first
        panel_width, panel_height = sorted[1], sorted[2]

        {
          'id' => persistent_id(entity).to_s,
          'name' => name(entity),
          'thickness' => thickness,
          'a_face_loops' => [
            {
              'kind' => 'outer',
              'points' => [[0.0, 0.0], [panel_height, 0.0], [panel_height, panel_width], [0.0, panel_width]],
              'through' => false
            }
          ],
          'pockets' => []
        }
      end

      private

      def dimensions_mm(bounds)
        if bounds.respond_to?(:width) && bounds.respond_to?(:height) && bounds.respond_to?(:depth)
          return [bounds.width, bounds.depth, bounds.height].map { |value| Float(value) * INCH_TO_MM }
        end

        points = Array(bounds)
        xs = points.map { |point| Float(point[0]) * INCH_TO_MM }
        ys = points.map { |point| Float(point[1]) * INCH_TO_MM }
        zs = points.map { |point| Float(point[2]) * INCH_TO_MM }
        [xs.max - xs.min, ys.max - ys.min, zs.max - zs.min]
      end

      def face?(entity)
        entity.class.name.end_with?('Face') || entity.respond_to?(:normal)
      end

      def edge?(entity)
        entity.class.name.end_with?('Edge') || entity.respond_to?(:start)
      end

      def visible?(entity)
        (!entity.respond_to?(:hidden?) || !entity.hidden?) && (!entity.respond_to?(:visible?) || entity.visible?)
      end
    end
  end
end
