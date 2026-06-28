module MarinePlywoodNesting
  module Sketchup
    class SolidAdapter
      INCH_TO_MM = 25.4
      PanelProbe = Struct.new(:board, :width, :height, :thickness, :normal, keyword_init: true)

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
        entity_children(entity).select { |child| child.respond_to?(:entities) || child.respond_to?(:definition) }
      end

      def faces(entity)
        entity_children(entity).select { |child| face?(child) && visible?(child) }
      end

      def edges(entity)
        entity_children(entity).select { |child| edge?(child) && visible?(child) }
      end

      def bounds(entity)
        raw_bounds = entity.bounds
        return raw_bounds unless raw_bounds.respond_to?(:map)

        raw_bounds.map { |point| point.map { |coordinate| Float(coordinate) * INCH_TO_MM } }
      end

      def manifold?(entity)
        !entity.respond_to?(:manifold?) || entity.manifold?
      end

      def panel_probe(entity)
        return PanelProbe.new(board: false) unless manifold?(entity)

        width, depth, height = dimensions_mm(entity.bounds)
        sorted = [width, depth, height].sort
        thickness = sorted[0]
        panel_height = sorted[1]
        panel_width = sorted[2]
        return PanelProbe.new(board: false) unless thickness.positive? && panel_width.positive? && panel_height.positive?
        return PanelProbe.new(board: false) unless panel_width / thickness >= 3.0 && panel_height / thickness >= 2.0
        return PanelProbe.new(board: false) if faces(entity).empty?

        face = principal_loop_face(entity) || faces(entity).first
        PanelProbe.new(board: true, width: panel_width, height: panel_height, thickness: thickness, normal: face_normal(face))
      rescue StandardError
        PanelProbe.new(board: false)
      end

      def payload(entity)
        width, depth, height = dimensions_mm(entity.bounds)
        sorted = [width, depth, height].sort
        thickness = sorted.first
        panel_width, panel_height = sorted[1], sorted[2]
        loops = projected_face_loops(entity)

        {
          'id' => persistent_id(entity).to_s,
          'name' => name(entity),
          'thickness' => thickness,
          'a_face_loops' => loops || [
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

      LoopProjection = Struct.new(:loop, :points, :outer, keyword_init: true)

      def entity_children(entity)
        source =
          if entity.respond_to?(:definition) && entity.definition.respond_to?(:entities)
            entity.definition.entities
          elsif entity.respond_to?(:entities)
            entity.entities
          else
            []
          end
        Array(source)
      end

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

      def projected_face_loops(entity)
        face = principal_loop_face(entity)
        return nil unless face

        axes = projection_axes(face_normal(face))
        projections = face_loops(face).each_with_index.map do |loop, index|
          points = projected_points(loop, axes)
          next if points.length < 3

          LoopProjection.new(loop: loop, points: points, outer: outer_loop?(face, loop, index))
        end.compact
        return nil if projections.empty?

        outer = projections.find(&:outer) || projections.max_by { |projection| polygon_area_abs(projection.points) }
        origin_x = outer.points.map { |point| point[0] }.min
        origin_y = outer.points.map { |point| point[1] }.min
        ordered = [outer] + projections.reject { |projection| projection.equal?(outer) }
        ordered.map do |projection|
          {
            'kind' => projection.equal?(outer) ? 'outer' : 'inner',
            'points' => normalize_points(projection.points, origin_x, origin_y),
            'through' => !projection.equal?(outer)
          }
        end
      rescue StandardError
        nil
      end

      def principal_loop_face(entity)
        candidates = faces(entity).select { |face| !face_loops(face).empty? }
        candidates.max_by { |face| face_area(face) }
      end

      def face_loops(face)
        loops = face.respond_to?(:loops) ? Array(face.loops) : []
        if loops.empty? && face.respond_to?(:outer_loop)
          outer = face.outer_loop
          loops = [outer] if outer
        end
        loops
      end

      def face_area(face)
        return Float(face.area).abs if face.respond_to?(:area)

        axes = projection_axes(face_normal(face))
        outer = face_loops(face).first
        return 0.0 unless outer

        polygon_area_abs(projected_points(outer, axes))
      rescue StandardError
        0.0
      end

      def face_normal(face)
        normal = face.respond_to?(:normal) ? face.normal : [0, 0, 1]
        [coordinate(normal, 0, :x), coordinate(normal, 1, :y), coordinate(normal, 2, :z)]
      end

      def projection_axes(normal)
        dominant_axis = normal.map(&:abs).each_with_index.max[1]
        case dominant_axis
        when 0 then [1, 2]
        when 1 then [0, 2]
        else [0, 1]
        end
      end

      def projected_points(loop, axes)
        loop_vertices(loop).map do |vertex|
          point = vertex.respond_to?(:position) ? vertex.position : vertex
          coordinates = [
            Float(coordinate(point, 0, :x)) * INCH_TO_MM,
            Float(coordinate(point, 1, :y)) * INCH_TO_MM,
            Float(coordinate(point, 2, :z)) * INCH_TO_MM
          ]
          [coordinates.fetch(axes[0]), coordinates.fetch(axes[1])]
        end
      end

      def loop_vertices(loop)
        return Array(loop.vertices) if loop.respond_to?(:vertices)

        []
      end

      def outer_loop?(face, loop, index)
        return loop.outer? if loop.respond_to?(:outer?)
        return face.outer_loop == loop if face.respond_to?(:outer_loop)

        index.zero?
      end

      def coordinate(point, index, method_name)
        return point.public_send(method_name) if point.respond_to?(method_name)

        point[index]
      end

      def normalize_points(points, origin_x, origin_y)
        points.map do |point|
          [clean_number(point[0] - origin_x), clean_number(point[1] - origin_y)]
        end
      end

      def clean_number(value)
        cleaned = value.abs < 1e-9 ? 0.0 : value
        cleaned.round(6)
      end

      def polygon_area_abs(points)
        return 0.0 if points.length < 3

        points.each_with_index.sum do |current, index|
          following = points[(index + 1) % points.length]
          (current[0] * following[1]) - (following[0] * current[1])
        end.abs / 2.0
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
