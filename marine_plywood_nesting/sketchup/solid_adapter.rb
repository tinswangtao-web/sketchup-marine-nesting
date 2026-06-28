require_relative 'leaf_collector'

module MarinePlywoodNesting
  module Sketchup
    class SolidAdapter
      INCH_TO_MM = 25.4
      PanelProbe = Struct.new(:board, :width, :height, :thickness, :normal, :layout_min_x, :layout_min_y, :layout_max_z, keyword_init: true)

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

      def panel_probe(entity, config: nil, require_manifold: true)
        return PanelProbe.new(board: false) if require_manifold && !manifold?(entity)

        width, depth, height = dimensions_mm(entity.bounds)
        sorted = [width, depth, height].sort
        measured_thickness = sorted[0]
        thickness = matched_thickness(measured_thickness, config)
        return PanelProbe.new(board: false) if thickness.nil?

        panel_height = sorted[1]
        panel_width = sorted[2]
        return PanelProbe.new(board: false) unless measured_thickness.positive? && panel_width.positive? && panel_height.positive?
        return PanelProbe.new(board: false) unless panel_width / measured_thickness >= 3.0 && panel_height / measured_thickness >= 2.0
        return PanelProbe.new(board: false) if faces(entity).empty?

        face = principal_loop_face(entity) || faces(entity).first
        normal = face_normal(face)
        flattened_bounds = flattened_local_bounds(entity, normal)
        panel_width = flattened_bounds ? flattened_bounds.fetch(:width) : sorted[2]
        panel_height = flattened_bounds ? flattened_bounds.fetch(:height) : sorted[1]
        PanelProbe.new(
          board: true,
          width: panel_width,
          height: panel_height,
          thickness: thickness,
          normal: normal,
          layout_min_x: flattened_bounds ? flattened_bounds.fetch(:min_x) : 0.0,
          layout_min_y: flattened_bounds ? flattened_bounds.fetch(:min_y) : 0.0,
          layout_max_z: flattened_bounds ? flattened_bounds.fetch(:max_z) : thickness
        )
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
          'pockets' => projected_blind_pockets(entity)
        }
      end

      def bounds_xy_mm(entity, world_transform)
        bounds = local_geometry_bounds(entity) || entity.bounds
        points = bounds_points(bounds)
        return nil if points.empty?

        transform = native_transform(world_transform)
        transformed = points.map { |point| transform_point(point, transform, world_transform) }
        xs = transformed.map { |point| Float(coordinate(point, 0, :x)) * INCH_TO_MM }
        ys = transformed.map { |point| Float(coordinate(point, 1, :y)) * INCH_TO_MM }
        {
          min_x: clean_number(xs.min),
          min_y: clean_number(ys.min),
          max_x: clean_number(xs.max),
          max_y: clean_number(ys.max)
        }
      rescue StandardError
        nil
      end

      private

      LoopProjection = Struct.new(:loop, :points, :outer, keyword_init: true)

      def matched_thickness(measured, config)
        return measured if config.nil?

        candidates = config.thickness_presets.select { |preset| (Float(preset) - measured).abs <= config.thickness_tolerance }
        candidates.length == 1 ? candidates.first : nil
      end

      def flattened_local_bounds(entity, normal_values)
        return nil unless defined?(::Geom::Transformation)

        bounds = local_geometry_bounds(entity)
        return nil unless bounds && bounds.respond_to?(:corner)

        rotation = flatten_rotation(normal_values)
        points = 8.times.map { |index| bounds.corner(index).transform(rotation) }
        xs = points.map { |point| Float(coordinate(point, 0, :x)) * INCH_TO_MM }
        ys = points.map { |point| Float(coordinate(point, 1, :y)) * INCH_TO_MM }
        zs = points.map { |point| Float(coordinate(point, 2, :z)) * INCH_TO_MM }
        {
          min_x: clean_number(xs.min),
          min_y: clean_number(ys.min),
          max_z: clean_number(zs.max),
          width: clean_number(xs.max - xs.min),
          height: clean_number(ys.max - ys.min)
        }
      rescue StandardError
        nil
      end

      def local_geometry_bounds(entity)
        if entity.respond_to?(:definition) && entity.definition.respond_to?(:bounds)
          return entity.definition.bounds
        end
        return entity.local_bounds if entity.respond_to?(:local_bounds)
        return entity.entities.bounds if entity.respond_to?(:entities) && entity.entities.respond_to?(:bounds)

        nil
      end

      def bounds_points(bounds)
        if bounds.respond_to?(:corner)
          return 8.times.map { |index| bounds.corner(index) }
        end
        if bounds.respond_to?(:width) && bounds.respond_to?(:height) && bounds.respond_to?(:depth)
          return [
            [0.0, 0.0, 0.0],
            [bounds.width, 0.0, 0.0],
            [0.0, bounds.height, 0.0],
            [bounds.width, bounds.height, 0.0],
            [0.0, 0.0, bounds.depth],
            [bounds.width, 0.0, bounds.depth],
            [0.0, bounds.height, bounds.depth],
            [bounds.width, bounds.height, bounds.depth]
          ]
        end

        Array(bounds)
      end

      def native_transform(world_transform)
        return nil unless defined?(::Geom::Transformation)

        ::Geom::Transformation.new(world_transform)
      rescue StandardError
        nil
      end

      def transform_point(point, native_transform, matrix)
        return point.transform(native_transform) if native_transform && point.respond_to?(:transform)

        values = Array(matrix)
        return point unless values.length == 16

        x = Float(coordinate(point, 0, :x))
        y = Float(coordinate(point, 1, :y))
        z = Float(coordinate(point, 2, :z))
        [
          (values[0] * x) + (values[1] * y) + (values[2] * z) + values[3],
          (values[4] * x) + (values[5] * y) + (values[6] * z) + values[7],
          (values[8] * x) + (values[9] * y) + (values[10] * z) + values[11]
        ]
      end

      def flatten_rotation(normal_values)
        normal = ::Geom::Vector3d.new(*normal_values)
        z_axis = ::Geom::Vector3d.new(0, 0, 1)
        angle = normal.angle_between(z_axis)
        return ::Geom::Transformation.new if angle.abs < 1e-9

        axis = normal.respond_to?(:cross) ? normal.cross(z_axis) : nil
        axis = ::Geom::Vector3d.new(1, 0, 0) if axis.nil? || axis.length < 1e-9
        ::Geom::Transformation.rotation([0, 0, 0], axis, angle)
      end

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

      def projected_blind_pockets(entity)
        face = principal_loop_face(entity)
        return [] unless face

        normal = normalized_vector(face_normal(face))
        return [] unless normal

        axes = projection_axes(normal)
        principal_projection = outer_projection(face, axes)
        return [] unless principal_projection

        origin_x = principal_projection.points.map { |point| point[0] }.min
        origin_y = principal_projection.points.map { |point| point[1] }.min
        outer_area = polygon_area_abs(principal_projection.points)
        top_offset = plane_offset(face, normal)
        thickness = dimensions_mm(entity.bounds).min
        return [] if top_offset.nil? || !thickness.positive?

        faces(entity).each_with_object([]) do |candidate, result|
          next if candidate.equal?(face)
          next unless parallel_faces?(normal, face_normal(candidate))

          candidate_offset = plane_offset(candidate, normal)
          next if candidate_offset.nil?

          depth = clean_number((top_offset - candidate_offset).abs)
          next unless depth.positive? && depth < thickness - 0.05

          projection = outer_projection(candidate, axes)
          next unless projection

          points = normalize_points(projection.points, origin_x, origin_y)
          area = polygon_area_abs(points)
          next unless area.positive? && area < outer_area - 0.05

          result << {
            'depth' => depth,
            'bottom' => 'parallel_planar',
            'side' => 'a',
            'points' => points
          }
        end
      rescue StandardError
        []
      end

      def outer_projection(face, axes)
        projections = face_loops(face).each_with_index.map do |loop, index|
          points = projected_points(loop, axes)
          next if points.length < 3

          LoopProjection.new(loop: loop, points: points, outer: outer_loop?(face, loop, index))
        end.compact
        return nil if projections.empty?

        projections.find(&:outer) || projections.max_by { |projection| polygon_area_abs(projection.points) }
      end

      def parallel_faces?(principal_normal, candidate_normal)
        candidate = normalized_vector(candidate_normal)
        return false unless candidate

        dot(principal_normal, candidate).abs >= 0.999
      end

      def normalized_vector(values)
        vector = Array(values).map { |value| Float(value) }
        length = Math.sqrt(vector.sum { |value| value * value })
        return nil if length < 1e-9

        vector.map { |value| value / length }
      rescue StandardError
        nil
      end

      def plane_offset(face, unit_normal)
        point = face_reference_point(face)
        return nil unless point

        dot(point_mm(point), unit_normal)
      end

      def face_reference_point(face)
        loop = face_loops(face).first
        vertex = loop_vertices(loop).first if loop
        vertex.respond_to?(:position) ? vertex.position : vertex
      end

      def point_mm(point)
        [
          Float(coordinate(point, 0, :x)) * INCH_TO_MM,
          Float(coordinate(point, 1, :y)) * INCH_TO_MM,
          Float(coordinate(point, 2, :z)) * INCH_TO_MM
        ]
      end

      def dot(left, right)
        left.zip(right).sum { |a, b| a * b }
      end

      def principal_loop_face(entity)
        candidates = faces(entity).select { |face| !face_loops(face).empty? }
        scored = candidates.map { |face| [face, face_area(face)] }
        max_area = scored.map(&:last).max
        return nil unless max_area

        broad_faces = scored.select { |_face, area| area >= max_area * 0.8 }
        broad_faces.max_by { |face, area| [face_loops(face).length, area] }&.first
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

      public

      def visible?(entity)
        (!entity.respond_to?(:hidden?) || !entity.hidden?) && (!entity.respond_to?(:visible?) || entity.visible?)
      end
    end
  end
end
