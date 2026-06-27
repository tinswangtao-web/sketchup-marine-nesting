require 'json'
require 'open3'
require 'tmpdir'

ROOT = ENV['MPN_WORKTREE'] || File.expand_path('..', __dir__)
RESULT_PATH = ENV['MPN_SKETCHUP_RESULT'] || '/tmp/marine_plywood_task13_result.json'
NODE = ENV['MPN_NODE'] || '/Users/tins-macmini/.local/bin/node'
File.write('/tmp/marine_plywood_task13_runner_loaded.txt', "#{Time.now}\n")

def finish(payload)
  File.write(RESULT_PATH, JSON.pretty_generate(payload))
  UI.start_timer(0.5, false) do
    if Sketchup.respond_to?(:quit)
      Sketchup.quit
    else
      Sketchup.send_action('terminate:')
    end
  end
end

def mm(value)
  value.to_f / 25.4
end

def regular_polygon(centre:, radius:, segments:)
  segments.times.map do |index|
    angle = (2 * Math::PI * index) / segments
    [centre[0] + (Math.cos(angle) * radius), centre[1] + (Math.sin(angle) * radius)]
  end
end

def run_node_nesting(request)
  Dir.mktmpdir do |dir|
    input = File.join(dir, 'request.json')
    script = File.join(dir, 'nest.mjs')
    File.write(input, JSON.generate(request))
    File.write(script, <<~JS)
      import fs from 'node:fs';
      import { nest } from #{JSON.generate(File.join(ROOT, 'marine_plywood_nesting/ui/nesting/engine.js'))};
      import { validateRequest, validateResult } from #{JSON.generate(File.join(ROOT, 'marine_plywood_nesting/ui/nesting/validator.js'))};
      const request = validateRequest(JSON.parse(fs.readFileSync(#{JSON.generate(input)}, 'utf8')));
      const result = nest(request);
      const issues = validateResult(request, result);
      if (issues.length) {
        console.error(JSON.stringify(issues));
        process.exit(2);
      }
      process.stdout.write(JSON.stringify(result));
    JS
    stdout, stderr, status = Open3.capture3(NODE, script)
    raise "node nesting failed: #{stderr}" unless status.success?

    JSON.parse(stdout)
  end
end

UI.start_timer(1.0, false) do
  begin
    $LOAD_PATH.unshift(ROOT) unless $LOAD_PATH.include?(ROOT)
    require File.join(ROOT, 'marine_plywood_nesting.rb')
    require File.join(ROOT, 'marine_plywood_nesting/config')
    require File.join(ROOT, 'marine_plywood_nesting/sketchup/preview_builder')
    require File.join(ROOT, 'marine_plywood_nesting/export/export_model')
    require File.join(ROOT, 'marine_plywood_nesting/export/safe_writer')

    Sketchup.file_new
    model = Sketchup.active_model
    entities = model.active_entities
    group = entities.add_group
    group.name = 'Task13 18mm panel'
    face = group.entities.add_face(
      [0, 0, 0],
      [mm(100), 0, 0],
      [mm(100), mm(50), 0],
      [0, mm(50), 0]
    )
    face.pushpull(mm(18))
    model.selection.clear
    model.selection.add(group)

    dialog = MarinePlywoodNesting::Command.open_dialog(model)
    controller = MarinePlywoodNesting::Command.controller_for(model)
    analysis = controller.analyze(model.selection.to_a, MarinePlywoodNesting::Config.default)
    raise "analysis issues: #{analysis.issues.map(&:code).inspect}" unless analysis.issues.empty?
    raise 'analysis produced no parts' if analysis.parts.empty?

    part = analysis.parts.first
    request = {
      schemaVersion: 1,
      jobId: 'task13-fast',
      mode: 'fast',
      seed: 42,
      cancellationToken: 'task13-fast-cancel',
      sheets: [{ thickness: part.thickness, width: 1220.0, height: 2440.0, margin: 2.0 }],
      spacing: 6.0,
      parts: [{ id: part.id, thickness: part.thickness, outer: part.outer.points, holes: [], dogboneEnvelope: 0.0 }]
    }
    nesting = run_node_nesting(request)

    part_by_id = { part.id => part }
    preview_job = {
      source_bounds: { max_x: 0.0 },
      sheet_width: 1220.0,
      sheets: nesting.fetch('sheets').map do |sheet|
        {
          thickness: sheet.fetch('thickness'),
          index: sheet.fetch('index') + 1,
          width: sheet.fetch('width'),
          height: sheet.fetch('height'),
          placements: nesting.fetch('placements').select { |placement| placement.fetch('sheetIndex') == sheet.fetch('index') }.map do |placement|
            source_part = part_by_id.fetch(placement.fetch('partId'))
            {
              part: {
                id: source_part.id,
                name: source_part.name,
                outer: source_part.outer.points,
                through_cuts: source_part.through_cuts.map(&:points),
                pockets: source_part.pockets.map { |pocket| { depth: pocket.depth, contour: pocket.contour.points } }
              },
              x: placement.fetch('x'),
              y: placement.fetch('y'),
              rotation: placement.fetch('rotation')
            }
          end
        }
      end
    }
    preview = MarinePlywoodNesting::Sketchup::PreviewBuilder.new(model: model).build(preview_job)

    export_job = {
      sheets: [
        {
          index: 0,
          width: 1220.0,
          height: 2440.0,
          margin: 2.0,
          parts: [
            {
              id: 'P-DOG',
              outer: [[10, 10], [80, 10], [80, 80], [10, 80]],
              inner: [[[20, 20], [50, 20], [50, 50], [20, 50]]],
              circles: [regular_polygon(centre: [100, 100], radius: 10, segments: 24)]
            }
          ]
        }
      ]
    }
    export_model = MarinePlywoodNesting::Export::ExportModel.build(export_job, cutter_diameter: 6.0, tolerance_mm: 0.05)
    export_part = export_model.sheets.first.parts.first
    circle = export_part.normalized_circles.first
    dxf_path = File.join(Dir.tmpdir, "marine_plywood_task13_#{Process.pid}.dxf")
    MarinePlywoodNesting::Export::SafeWriter.new.write(
      dxf_path,
      layers: ['T18_CUT'],
      polylines: [{ layer: 'T18_CUT', points: export_part.outer, closed: true }],
      circles: circle.type == :circle ? [{ layer: 'T18_CUT', centre: circle.centre, radius: circle.radius }] : [],
      labels: [{ layer: 'T18_ANNOTATION', x: 0, y: 0, text: 'P-DOG' }]
    )

    finish(
      ok: true,
      sketchup_version: Sketchup.version,
      command_install_count: MarinePlywoodNesting::Command.install_count,
      dialog_class: dialog.class.name,
      dialog_ready_method: dialog.respond_to?(:ready?),
      analysis_parts: analysis.parts.length,
      first_part_thickness: part.thickness,
      nesting_placements: nesting.fetch('placements').length,
      preview_name: preview.fetch(:name),
      preview_locked: preview.fetch(:locked),
      model_groups_after_preview: model.entities.grep(Sketchup::Group).length,
      dogbone_count: export_part.dogbones.length,
      normalized_circle_type: circle.type,
      dxf_path: dxf_path,
      dxf_has_circle: File.binread(dxf_path).include?('CIRCLE')
    )
  rescue Exception => e
    finish(ok: false, error_class: e.class.name, error: e.message, backtrace: e.backtrace&.first(12))
  end
end
