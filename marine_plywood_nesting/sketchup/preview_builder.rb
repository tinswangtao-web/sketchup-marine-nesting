require_relative 'operation'

module MarinePlywoodNesting
  module Sketchup
    class PreviewBuilder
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
          origin_x: Float(job.fetch(:source_bounds).fetch(:max_x)) + Float(job.fetch(:sheet_width)),
          thicknesses: sheets.map { |sheet| sheet.fetch(:thickness) }.uniq.sort,
          sheets: sheets
        }
      end

      def build_sketchup_preview(preview)
        root = model.active_entities.add_group
        root.name = preview.fetch(:name) if root.respond_to?(:name=)
        root.locked = true if root.respond_to?(:locked=)
        preview.fetch(:sheets).each_with_index do |sheet, index|
          x_offset = index * (sheet.fetch(:width) + 50.0)
          add_sheet_face(root.entities, x_offset, 0.0, sheet.fetch(:width), sheet.fetch(:height))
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

      def mm_to_inches(value)
        Float(value) / 25.4
      end

      def build_sheet(sheet)
        {
          name: "T#{format_number(sheet.fetch(:thickness))}_S#{sheet.fetch(:index)}",
          thickness: Float(sheet.fetch(:thickness)),
          width: Float(sheet.fetch(:width)),
          height: Float(sheet.fetch(:height)),
          helpers: sheet_helpers(sheet)
        }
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
    end
  end
end
