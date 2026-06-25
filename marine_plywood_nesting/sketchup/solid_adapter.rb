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

      private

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
