# Marine Plywood Nesting for SketchUp

SketchUp 2024 macOS extension for analyzing flat plywood parts, nesting them by thickness on configurable sheets, previewing the reviewed layout in SketchUp, and exporting one AutoCAD R12 ASCII DXF for CNC preparation.

## Install

1. Build the package with `ruby scripts/verify.rb`.
2. In SketchUp 2024, open Extension Manager and install `dist/marine_plywood_nesting-0.1.0.rbz`.
3. Restart SketchUp if the menu item does not appear.
4. Launch from `Extensions > 海洋板 CNC 排版`.

## Model Requirements

- Select the complete furniture assembly, not individual boards.
- Leaf-level groups or component instances are treated as physical parts.
- Parts must be flat, constant-thickness solids.
- Multiple thicknesses are allowed and are nested on separate sheets.
- First version blocks double-sided non-through machining, variable thickness, curved boards, sloped pocket bottoms, conical bottoms, and freeform pocket bottoms.

## Workflow

1. Select the top-level assembly.
2. Run analysis and review the table of parts, thicknesses, features, and blocking issues.
3. Adjust sheet size, edge margin, part spacing, thickness presets, tolerance, and cutter diameter as needed.
4. Run quick nesting for fast feedback or fine nesting for a longer deterministic search.
5. Build a locked preview group named `CNC 排版_YYYYMMDD_HHMMSS`.
6. Review the preview in SketchUp.
7. Export DXF. Export recomputes dogbones on a deep copy, revalidates spacing and sheet bounds, then writes through an atomic temporary file.

## Preview And Export Semantics

- The source furniture, component definitions, persistent IDs, and instance transforms are not modified.
- Re-nesting creates a new reviewed layout; cutter-only changes invalidate export readiness but keep the last preview visible.
- Dogbones are export-only and are not shown in the SketchUp preview.
- DXF output uses millimetres and AutoCAD R12 ASCII sections.
- Text is encoded for ANSI_936/GBK where possible. If a name cannot round-trip, stable part IDs remain in annotations and a warning is reported.

## DXF Layers

- `T18_SHEET`: sheet boundary for 18 mm stock.
- `T18_CUT`: part outside and through-cut geometry.
- `T18_POCKET_D6`: 6 mm deep non-through machining.
- `T18_ANNOTATION`: part IDs, names, depths, and sheet labels.

Thickness and pocket depth values vary with the analyzed job.

## Errors And Recovery

Blocking issues include empty selection, invalid solids, unmatched thickness, unsupported geometry, oversized parts, overlap, spacing failures, sheet-bound failures, unsafe dogbones, non-closed contours, and export validation failures.

Issue rows include severity, stable part ID, component name, instance path, reason, and suggested action. Normal UI errors do not display Ruby backtraces; detailed diagnostics are written to SketchUp's Ruby Console.

Cancellation during analysis, nesting, preview, or export should leave no half-built preview group or temporary DXF file.

## Development

- Ruby tests: `ruby -Itest -e "Dir['test/{unit,integration}/**/*_test.rb'].sort.each { |f| require File.expand_path(f) }"`
- JavaScript tests: `npm test`
- Build vendored JS: `npm run build`
- Build RBZ: `ruby scripts/build_rbz.rb`
- Full gate: `ruby scripts/verify.rb`

SketchUp-hosted acceptance scripts live in `test/sketchup/`. Run them from the SketchUp Ruby Console against copies of the samples described in `samples/README.md`.
