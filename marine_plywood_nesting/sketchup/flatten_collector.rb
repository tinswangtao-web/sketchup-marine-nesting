require_relative 'leaf_collector'
require_relative '../config'
require_relative '../geometry/feature_extractor'

module MarinePlywoodNesting
  module Sketchup
    class FlattenCollector
      Item = Struct.new(:id, :name, :instance_path, :source, :world_transform, :parent_world_transform, :width, :height, :thickness, :normal, :layout_min_x, :layout_min_y, :layout_max_z, :pockets, keyword_init: true)
      Obstacle = Struct.new(:id, :name, :min_x, :min_y, :max_x, :max_y, keyword_init: true)
      Result = Struct.new(:items, :ignored_count, :obstacles, keyword_init: true)

      def initialize(adapter, config: Config.default, extractor: nil)
        @adapter = adapter
        @config = config
        @extractor = extractor || Geometry::FeatureExtractor.new(tolerance: 0.05)
      end

      def collect(selection)
        Array(selection).each_with_object(Result.new(items: [], ignored_count: 0, obstacles: [])) do |node, result|
          traversal = traverse(node, [], LeafCollector::IDENTITY)
          result.items.concat(traversal.items)
          result.ignored_count += traversal.ignored_count
          result.obstacles.concat(traversal.obstacles)
        end
      end

      private

      Traversal = Struct.new(:items, :ignored_count, :obstacles, keyword_init: true)

      attr_reader :adapter, :config, :extractor

      def traverse(node, parent_path, parent_transform)
        return Traversal.new(items: [], ignored_count: 1, obstacles: []) unless visible?(node)

        path = parent_path + [adapter.persistent_id(node)]
        world_transform = multiply(parent_transform, adapter.transformation(node))
        probe = direct_faces?(node) ? panel_probe(node) : nil
        if probe&.board
          id = stable_id(path)
          return Traversal.new(
            items: [
              Item.new(
                id: id,
                name: adapter.name(node),
                instance_path: path.join('/'),
                source: node,
                world_transform: world_transform.freeze,
                parent_world_transform: parent_transform.freeze,
                width: Float(probe.width),
                height: Float(probe.height),
                thickness: Float(probe.thickness),
                normal: Array(probe.normal).map { |value| Float(value) },
                layout_min_x: probe_float(probe, :layout_min_x),
                layout_min_y: probe_float(probe, :layout_min_y),
                layout_max_z: probe_float(probe, :layout_max_z, Float(probe.thickness)),
                pockets: pockets_for(node, probe, id)
              )
            ],
            ignored_count: 0,
            obstacles: []
          )
        end

        children = adapter.children(node)
        child_traversal = children.each_with_object(Traversal.new(items: [], ignored_count: 0, obstacles: [])) do |child, result|
          child_result = traverse(child, path, world_transform)
          result.items.concat(child_result.items)
          result.ignored_count += child_result.ignored_count
          result.obstacles.concat(child_result.obstacles)
        end
        if direct_faces?(node) && child_traversal.items.empty?
          return ignored_traversal(node, path, world_transform)
        end

        Traversal.new(items: child_traversal.items, ignored_count: child_traversal.ignored_count, obstacles: child_traversal.obstacles)
      end

      def visible?(node)
        return adapter.visible?(node) if adapter.respond_to?(:visible?)

        true
      end

      def direct_faces?(node)
        !adapter.faces(node).empty?
      end

      def panel_probe(node)
        adapter.panel_probe(node, config: config, require_manifold: false)
      rescue ArgumentError
        adapter.panel_probe(node)
      end

      def probe_float(probe, field, default = 0.0)
        Float(probe.respond_to?(field) && probe.public_send(field) ? probe.public_send(field) : default)
      end

      def pockets_for(node, probe, id)
        return [] unless adapter.respond_to?(:payload)

        payload = adapter.payload(node)
        return [] unless payload.respond_to?(:merge)

        part = extractor.extract(
          payload.merge(
            'id' => id,
            'name' => adapter.name(node),
            'thickness' => Float(probe.thickness)
          )
        )
        part.pockets.map { |pocket| { depth: pocket.depth, contour: pocket.contour.points } }
      rescue StandardError
        []
      end

      def ignored_traversal(node, path, world_transform)
        Traversal.new(
          items: [],
          ignored_count: 1,
          obstacles: [obstacle_for(node, path, world_transform)].compact
        )
      end

      def obstacle_for(node, path, world_transform)
        return nil unless adapter.respond_to?(:bounds_xy_mm)

        bounds = normalize_bounds(adapter.bounds_xy_mm(node, world_transform))
        return nil unless bounds

        Obstacle.new(
          id: stable_id(path),
          name: adapter.name(node),
          min_x: bounds.fetch(:min_x),
          min_y: bounds.fetch(:min_y),
          max_x: bounds.fetch(:max_x),
          max_y: bounds.fetch(:max_y)
        )
      rescue StandardError
        nil
      end

      def normalize_bounds(bounds)
        min_x = fetch_bound(bounds, :min_x)
        min_y = fetch_bound(bounds, :min_y)
        max_x = fetch_bound(bounds, :max_x)
        max_y = fetch_bound(bounds, :max_y)
        return nil if [min_x, min_y, max_x, max_y].any?(&:nil?)

        min_x = Float(min_x)
        min_y = Float(min_y)
        max_x = Float(max_x)
        max_y = Float(max_y)
        return nil unless max_x > min_x && max_y > min_y

        { min_x: min_x, min_y: min_y, max_x: max_x, max_y: max_y }
      end

      def fetch_bound(bounds, key)
        return bounds.fetch(key) if bounds.respond_to?(:key?) && bounds.key?(key)
        return bounds.fetch(key.to_s) if bounds.respond_to?(:key?) && bounds.key?(key.to_s)
        return bounds.public_send(key) if bounds.respond_to?(key)

        nil
      end

      def stable_id(path)
        digest = Digest::SHA256.hexdigest([adapter.model_guid, path.join('/')].join(':')).upcase
        "P-#{digest[0, 12]}"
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
