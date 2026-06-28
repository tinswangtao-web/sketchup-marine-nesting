require 'digest'

module MarinePlywoodNesting
  module Sketchup
    class LeafCollector
      IDENTITY = [1.0, 0.0, 0.0, 0.0,
                  0.0, 1.0, 0.0, 0.0,
                  0.0, 0.0, 1.0, 0.0,
                  0.0, 0.0, 0.0, 1.0].freeze

      PartInstance = Struct.new(:id, :name, :instance_path, :world_transform, :node, :source, keyword_init: true)

      def initialize(adapter)
        @adapter = adapter
      end

      def collect(selection)
        Array(selection).flat_map do |node|
          traverse(node, [], IDENTITY).parts
        end
      end

      private

      attr_reader :adapter

      Traversal = Struct.new(:parts, :has_leaf, keyword_init: true)

      def traverse(node, parent_path, parent_transform)
        path = parent_path + [adapter.persistent_id(node)]
        world_transform = multiply(parent_transform, adapter.transformation(node))

        child_parts = []
        child_has_leaf = false
        adapter.children(node).each do |child|
          result = traverse(child, path, world_transform)
          child_parts.concat(result.parts)
          child_has_leaf ||= result.has_leaf
        end

        if direct_faces?(node) && !child_has_leaf
          part = PartInstance.new(
            id: stable_id(path),
            name: adapter.name(node),
            instance_path: path.join('/'),
            world_transform: world_transform.freeze,
            node: payload_for(node),
            source: node
          )
          return Traversal.new(parts: [part], has_leaf: true)
        end

        Traversal.new(parts: child_parts, has_leaf: child_has_leaf)
      end

      def direct_faces?(node)
        adapter.manifold?(node) && !adapter.faces(node).empty?
      end

      def stable_id(path)
        digest = Digest::SHA256.hexdigest([adapter.model_guid, path.join('/')].join(':')).upcase
        "P-#{digest[0, 12]}"
      end

      def payload_for(node)
        return adapter.payload(node) if adapter.respond_to?(:payload)

        node
      end

      def multiply(left, right)
        a = normalize_matrix(left)
        b = normalize_matrix(right)
        result = Array.new(16, 0.0)

        4.times do |row|
          4.times do |column|
            result[(row * 4) + column] =
              (0..3).sum { |index| a[(row * 4) + index] * b[(index * 4) + column] }
          end
        end

        result.map { |value| value == -0.0 ? 0.0 : value }
      end

      def normalize_matrix(matrix)
        values = Array(matrix)
        raise ArgumentError, 'transformation must contain 16 values' unless values.length == 16

        values.map { |value| Float(value) }
      end
    end
  end
end
