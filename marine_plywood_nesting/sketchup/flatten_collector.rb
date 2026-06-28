require_relative 'leaf_collector'

module MarinePlywoodNesting
  module Sketchup
    class FlattenCollector
      Item = Struct.new(:id, :name, :instance_path, :source, :world_transform, :width, :height, :thickness, :normal, keyword_init: true)
      Result = Struct.new(:items, :ignored_count, keyword_init: true)

      def initialize(adapter)
        @adapter = adapter
        @leaf_collector = LeafCollector.new(adapter)
      end

      def collect(selection)
        ignored = 0
        items = leaf_collector.collect(selection).each_with_object([]) do |leaf, result|
          source = leaf.respond_to?(:source) && leaf.source ? leaf.source : leaf.node
          probe = adapter.panel_probe(source)
          unless probe&.board
            ignored += 1
            next
          end

          result << Item.new(
            id: leaf.id,
            name: leaf.name,
            instance_path: leaf.instance_path,
            source: source,
            world_transform: leaf.world_transform,
            width: Float(probe.width),
            height: Float(probe.height),
            thickness: Float(probe.thickness),
            normal: Array(probe.normal).map { |value| Float(value) }
          )
        end
        Result.new(items: items, ignored_count: ignored)
      end

      private

      attr_reader :adapter, :leaf_collector
    end
  end
end
