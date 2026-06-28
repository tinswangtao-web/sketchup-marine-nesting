require_relative 'operation'

module MarinePlywoodNesting
  module Sketchup
    class PreviewBuilder
      PART_Z_MM = 0.2
      FEATURE_Z_MM = 0.3
      LABEL_Z_MM = 0.4

      def initialize(model:, clock: Time.now)
        @model = model
        @clock = clock
        @build_counts = Hash.new(0)
      end

      def build(job)
        Operation.run(model, 'Build CNC nesting preview') do
          preview = build_preview_hash(job)
          build_sketchup_preview(preview) if model.respond_to?(:active_entities)
          model.groups << preview if model.respond_to?(:groups)
          preview
        end
      end

      private

      attr_reader :model, :clock

      def build_preview_hash(job)
        base_name = "CNC 排版_#{clock.strftime('%Y%m%d_%H%M%S')}"
        @build_counts[base_name] += 1
        name = @build_counts[base_name] == 1 ? base_name : "#{base_name}_v#{@build_counts[base_name]}"
        sheets = Array(job.fetch(:sheets)).map { |sheet| build_sheet(sheet) }
        {
          name: name,
          locked: true,
          origin_x: preview_origin_x(job),
          thicknesses: sheets.map { |sheet| sheet.fetch(:thickness) }.uniq.sort,
          sheets: sheets
        }
      end

      def preview_origin_x(job)
        source_bounds = job[:source_bounds] || job['source_bounds']
        sheet_width = job[:sheet_width] || job['sheet_width']
        return 0.0 unless source_bounds && sheet_width

        max_x = source_bounds[:max_x] || source_bounds['max_x']
        Float(max_x) + Float(sheet_width)
      end

      def build_sketchup_preview(preview)
        root = model.active_entities.add_group
        root.name = preview.fetch(:name) if root.respond_to?(:name=)
        root.locked = true if root.respond_to?(:locked=)
        preview.fetch(:sheets).each_with_index do |sheet, index|
          x_offset = preview.fetch(:origin_x, 0.0) + (index * (sheet.fetch(:width) + 50.0))
          add_sheet_face(root.entities, x_offset, 0.0, sheet.fetch(:width), sheet.fetch(:height))
          Array(sheet.fetch(:placements, [])).each do |placement|
            add_part_geometry(root.entities, placement, x_offset, 0.0)
          end
        end
        root
      end

      def add_sheet_face(entities, x, y, width, height)
        entities.add_face(
          [mm_to_inches(x), mm_to_inches(y), 0],
          [mm_to_inches(x + width), mm_to_inches(y), 0],
          [mm_to_inches(x + width), mm_to_inches(y + height), 0],
          [mm_to_inches(x), mm_to_inches(y + height), 0]
        )
      end

      def add_part_geometry(entities, placement, offset_x, offset_y)
        outer = offset_points(placement.fetch(:outer), offset_x, offset_y)
        entities.add_face(*outer.map { |point| point3d(point, PART_Z_MM) })
        Array(placement.fetch(:through_cuts, [])).each do |loop|
          add_loop_lines(entities, offset_points(loop, offset_x, offset_y), FEATURE_Z_MM)
        end
        Array(placement.fetch(:pockets, [])).each do |pocket|
          add_loop_lines(entities, offset_points(pocket.fetch(:contour), offset_x, offset_y), FEATURE_Z_MM)
        end
        entities.add_text(placement.fetch(:id), point3d(offset_point(placement.fetch(:label), offset_x, offset_y), LABEL_Z_MM)) if entities.respond_to?(:add_text)
      end

      def add_loop_lines(entities, points, z_mm)
        return unless entities.respond_to?(:add_line)

        points.each_with_index do |point, index|
          entities.add_line(point3d(point, z_mm), point3d(points[(index + 1) % points.length], z_mm))
        end
      end

      def mm_to_inches(value)
        Float(value) / 25.4
      end

      def build_sheet(sheet)
        {
          name: "T#{format_number(sheet.fetch(:thickness))}_S#{sheet.fetch(:index)}",
          thickness: Float(sheet.fetch(:thickness)),
          width: Float(sheet.fetch(:width)),
          height: Float(sheet.fetch(:height)),
          helpers: sheet_helpers(sheet),
          placements: Array(sheet.fetch(:placements)).map { |placement| build_placement(placement) }
        }
      end

      def build_placement(placement)
        part = placement.fetch(:part)
        outer = transform_points(part.fetch(:outer), placement)
        {
          id: part.fetch(:id),
          outer: outer,
          through_cuts: Array(part.fetch(:through_cuts, [])).map { |loop| transform_points(loop, placement) },
          pockets: Array(part.fetch(:pockets, [])).map do |pocket|
            { depth: pocket.fetch(:depth), contour: transform_points(pocket.fetch(:contour), placement) }
          end,
          label: bounds_centre(outer)
        }
      end

      def transform_points(points, placement)
        angle = Float(placement.fetch(:rotation, 0.0)) * Math::PI / 180.0
        cos = Math.cos(angle)
        sin = Math.sin(angle)
        x = Float(placement.fetch(:x, 0.0))
        y = Float(placement.fetch(:y, 0.0))
        points.map do |point|
          px = Float(point[0])
          py = Float(point[1])
          [clean_number((px * cos) - (py * sin) + x), clean_number((px * sin) + (py * cos) + y)]
        end
      end

      def bounds_centre(points)
        xs = points.map { |point| Float(point[0]) }
        ys = points.map { |point| Float(point[1]) }
        [((xs.min + xs.max) / 2.0), ((ys.min + ys.max) / 2.0)]
      end

      def offset_points(points, offset_x, offset_y)
        points.map { |point| offset_point(point, offset_x, offset_y) }
      end

      def offset_point(point, offset_x, offset_y)
        [Float(point[0]) + Float(offset_x), Float(point[1]) + Float(offset_y)]
      end

      def point3d(point, z_mm)
        [mm_to_inches(point[0]), mm_to_inches(point[1]), mm_to_inches(z_mm)]
      end

      def sheet_helpers(sheet)
        helpers = ['sheet_border']
        Array(sheet.fetch(:placements)).each do |placement|
          part = placement.fetch(:part)
          helpers << "part:#{part.fetch(:id)}"
          Array(part.fetch(:through_cuts, [])).each_with_index do |_cut, index|
            helpers << "through:#{part.fetch(:id)}:#{index + 1}"
          end
          Array(part.fetch(:pockets, [])).each do |pocket|
            helpers << "pocket:#{part.fetch(:id)}:#{format_depth(pocket.fetch(:depth))}"
          end
          helpers << "label:#{part.fetch(:id)}"
        end
        helpers << 'stats'
        helpers
      end

      def format_number(value)
        number = Float(value)
        number == number.to_i ? number.to_i.to_s : number.to_s
      end

      def format_depth(value)
        number = Float(value)
        number == number.to_i ? format('%.1f', number) : number.to_s
      end

      def clean_number(value)
        value.abs < 1e-9 ? 0.0 : value
      end
    end
  end
end
